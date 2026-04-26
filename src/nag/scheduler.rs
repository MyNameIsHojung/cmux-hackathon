use crate::calendar::{self, Event};
use crate::config::Config;
use crate::nag::{generator, player, tts};
use crate::persona::Stage;
use crate::settings::SettingsHandle;
use crate::storage::Storage;
use anyhow::Result;
use chrono::{DateTime, Duration, Local, Utc};
use notify_rust::Notification;
use rand::Rng;
use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::Arc;
use tokio::sync::Mutex;
use tracing::{error, info, warn};

fn cleanup_stale_audio() {
    // no-op (캐시 모드라 자동 삭제하지 않음)
}

fn short_hash(s: &str) -> String {
    use std::collections::hash_map::DefaultHasher;
    use std::hash::{Hash, Hasher};
    let mut h = DefaultHasher::new();
    s.hash(&mut h);
    format!("{:x}", h.finish())
}

fn notify(title: &str, body: &str) {
    let _ = Notification::new()
        .summary(title)
        .body(body)
        .appname("엄마의 잔소리")
        .sound_name("Funk")
        .show();
}

fn fire_webhook(url: &str, title: &str, text: &str, stage: &str) {
    if url.trim().is_empty() {
        return;
    }
    let url = url.to_string();
    let payload = serde_json::json!({
        "text": format!("📣 *엄마의 잔소리* — `{stage}`\n*{title}*\n{text}")
    });
    tokio::spawn(async move {
        let client = reqwest::Client::new();
        let _ = client.post(&url).json(&payload).send().await;
    });
}

fn log_event(event_id: &str, stage: Stage, title: &str, text: &str, kind: &str) {
    use std::fs::OpenOptions;
    use std::io::Write;
    let entry = serde_json::json!({
        "ts": chrono::Local::now().to_rfc3339(),
        "event_id": event_id,
        "stage": stage.as_str(),
        "title": title,
        "text": text,
        "kind": kind,
    });
    let dir = crate::config::data_dir();
    let _ = std::fs::create_dir_all(&dir);
    if let Ok(mut f) = OpenOptions::new()
        .create(true)
        .append(true)
        .open(dir.join("events.jsonl"))
    {
        let _ = writeln!(f, "{}", entry);
    }
}

pub struct Scheduler {
    cfg: Config,
    storage: Arc<Mutex<Storage>>,
    next_fire: Arc<Mutex<HashMap<String, DateTime<Local>>>>,
    self_nag_next: Arc<Mutex<HashMap<String, DateTime<Local>>>>,
    settings: SettingsHandle,
    http: reqwest::Client,
}

#[derive(Debug, Clone)]
struct Pick {
    id: i64,
    text: String,
    audio_path: PathBuf,
}

impl Scheduler {
    pub fn new(cfg: Config, storage: Storage) -> Self {
        Self {
            cfg,
            storage: Arc::new(Mutex::new(storage)),
            next_fire: Arc::new(Mutex::new(HashMap::new())),
            self_nag_next: Arc::new(Mutex::new(HashMap::new())),
            settings: SettingsHandle::new(),
            http: reqwest::Client::new(),
        }
    }

    pub async fn run(&self) -> Result<()> {
        loop {
            // Reload settings each tick (UI may have changed them)
            self.settings.refresh();
            // 캐시 미사용 모드 — 1시간 지난 mp3 자동 삭제 (디스크 누적 방지)
            cleanup_stale_audio();

            if let Err(e) = self.tick().await {
                error!("tick error: {e:#}");
            }
            if let Err(e) = self.tick_self_nag().await {
                error!("self_nag error: {e:#}");
            }
            tokio::time::sleep(std::time::Duration::from_secs(30)).await;
        }
    }

    fn is_silenced(&self) -> bool {
        let s = self.settings.get();
        if s.muted {
            return true;
        }
        if let Some(until) = s.snooze_until {
            if Utc::now() < until {
                return true;
            }
        }
        false
    }

    async fn tick(&self) -> Result<()> {
        let events = match calendar::read_today_events() {
            Ok(v) => v,
            Err(e) => {
                warn!("calendar read failed: {e}");
                return Ok(());
            }
        };
        let now = Local::now();
        // Dedupe: 동일한 (title, start) 조합은 한 번만 처리 — 캘린더 동기화로 중복되는 일정 토큰 낭비 방지
        let mut seen = std::collections::HashSet::new();
        for e in events {
            let key = format!("{}|{}", e.title, e.start);
            if !seen.insert(key) {
                continue;
            }
            if let Err(err) = self.process_event(&e, now).await {
                error!("event '{}' error: {err:#}", e.title);
            }
        }
        Ok(())
    }

    async fn process_event(&self, event: &Event, now: DateTime<Local>) -> Result<()> {
        {
            let store = self.storage.lock().await;
            if store.is_completed(&event.id)? {
                return Ok(());
            }
        }

        let start = event.start_dt()?;
        let overdue_min = (now - start).num_minutes();
        if overdue_min < 0 {
            return Ok(());
        }

        {
            let map = self.next_fire.lock().await;
            if let Some(t) = map.get(&event.id) {
                if now < *t {
                    return Ok(());
                }
            }
        }

        let s = self.settings.get();
        let stage = Stage::from_overdue_minutes(overdue_min, &s.stage_thresholds);
        let pick = self.pick_or_generate(event, stage, overdue_min).await?;

        info!("[{}] {} -> {}", stage.as_str(), event.title, pick.text);

        let stage_emoji = match stage {
            Stage::Gentle => "😐",
            Stage::Nagging => "😒",
            Stage::Angry => "😡",
            Stage::Explosive => "🤬",
        };
        notify(
            &format!("{stage_emoji} 엄마의 잔소리 — {}", event.title),
            &pick.text,
        );

        log_event(&event.id, stage, &event.title, &pick.text, "calendar");
        fire_webhook(&s.webhooks.slack, &event.title, &pick.text, stage.as_str());

        if !self.is_silenced() {
            let audio = pick.audio_path.clone();
            let volume = stage.volume(&s.stage_volume);
            tokio::task::spawn_blocking(move || {
                if let Err(e) = player::play_blocking_with_volume(&audio, volume) {
                    error!("playback error: {e}");
                }
            })
            .await?;
        } else {
            info!("음소거/스누즈 상태 — 텍스트만 표시");
        }

        {
            let store = self.storage.lock().await;
            store.bump_used(pick.id)?;
        }

        let jitter_secs: u64 = rand::thread_rng().gen_range(300..=600);
        let next = now + Duration::seconds(jitter_secs as i64);
        {
            let mut map = self.next_fire.lock().await;
            map.insert(event.id.clone(), next);
        }
        info!(
            "다음 잔소리: '{}' @ {} ({}초 후)",
            event.title,
            next.format("%H:%M:%S"),
            jitter_secs
        );
        Ok(())
    }

    /// 페르소나/톤별 캐시 — 같은 조합 재발사 시 즉시, 페르소나 변경 시 자동 재생성
    async fn pick_or_generate(
        &self,
        event: &Event,
        stage: Stage,
        overdue_min: i64,
    ) -> Result<Pick> {
        let stage_str = stage.as_str().to_string();
        let s = self.settings.get();
        let tone_hash = short_hash(&s.custom_tone);

        // 캐시 조회
        let cached = {
            let store = self.storage.lock().await;
            store.cached_lines(&event.id, &stage_str, &s.persona, &tone_hash)?
        };
        let usable: Vec<_> = cached
            .into_iter()
            .filter(|r| {
                r.audio_path
                    .as_ref()
                    .map(|p| std::path::Path::new(p).exists())
                    .unwrap_or(false)
            })
            .collect();
        if let Some(pick) = usable.into_iter().min_by_key(|r| r.used_count) {
            info!("캐시 히트: '{}' [{}] persona={}", event.title, stage_str, s.persona);
            return Ok(Pick {
                id: pick.id,
                text: pick.text,
                audio_path: PathBuf::from(pick.audio_path.unwrap()),
            });
        }

        info!(
            "잔소리 새로 생성: '{}' [{}] persona={} (overdue {}분)",
            event.title, stage_str, s.persona, overdue_min
        );
        let lines =
            generator::generate(&self.http, &self.cfg, event, stage, overdue_min, 1).await?;
        let text = lines
            .into_iter()
            .next()
            .ok_or_else(|| anyhow::anyhow!("no text generated"))?;

        let style = crate::persona::stage_style_prefix(&stage_str);
        let styled_text = format!("{style}{text}");

        let safe: String = event
            .id
            .chars()
            .filter(|c| c.is_alphanumeric())
            .take(16)
            .collect();
        let ts = chrono::Utc::now().timestamp_millis();
        let path = tts::audio_dir().join(format!(
            "{safe}_{stage_str}_{}_{ts}.mp3",
            s.persona
        ));
        tts::synthesize(&self.http, &self.cfg, &styled_text, &path).await?;

        let id = {
            let store = self.storage.lock().await;
            store.insert_line(
                &event.id,
                &stage_str,
                &text,
                path.to_str(),
                &s.persona,
                &tone_hash,
            )?
        };
        Ok(Pick {
            id,
            text,
            audio_path: path,
        })
    }

    // ============ Self-nag (calendar 무관 정기 잔소리) ============

    async fn tick_self_nag(&self) -> Result<()> {
        let s = self.settings.get();
        if self.is_silenced() {
            return Ok(());
        }
        let now = Local::now();

        if s.self_nag.water.enabled {
            self.maybe_fire_self_nag(
                "water",
                "물 마셔라!",
                "물 한 잔 마실 시간이야",
                s.self_nag.water.interval_min,
                now,
            )
            .await?;
        }
        if s.self_nag.posture.enabled {
            self.maybe_fire_self_nag(
                "posture",
                "허리 펴!",
                "자세 똑바로 앉아라",
                s.self_nag.posture.interval_min,
                now,
            )
            .await?;
        }
        if s.self_nag.pomodoro.enabled {
            // Treat pomodoro work cycle: fire every workMin to remind a break
            self.maybe_fire_self_nag(
                "pomodoro",
                "쉬어!",
                "포모도로 사이클 끝, 잠깐 쉬어라",
                s.self_nag.pomodoro.work_min,
                now,
            )
            .await?;
        }
        if s.self_nag.sleep.enabled {
            // Fire once per day at the configured hour
            if now.time().hour() == s.self_nag.sleep.at_hour
                && now.time().minute() == 0
                && self.should_fire_self_nag("sleep", 24 * 60, now).await
            {
                self.fire_self_nag_now("sleep", "안 자고 뭐 해!", "지금 안 자면 내일 또 피곤하다")
                    .await?;
            }
        }
        Ok(())
    }

    async fn maybe_fire_self_nag(
        &self,
        kind: &str,
        title: &str,
        intent: &str,
        interval_min: i64,
        now: DateTime<Local>,
    ) -> Result<()> {
        if self.should_fire_self_nag(kind, interval_min, now).await {
            self.fire_self_nag_now(kind, title, intent).await?;
        }
        Ok(())
    }

    async fn should_fire_self_nag(
        &self,
        kind: &str,
        interval_min: i64,
        now: DateTime<Local>,
    ) -> bool {
        // 1) DB에 ack로 설정된 next_fire가 있으면 그것을 우선
        let store = self.storage.lock().await;
        if let Ok(Some(next_ts)) = store.get_self_nag_next(kind) {
            return now.timestamp() >= next_ts;
        }
        drop(store);
        // 2) DB 값 없으면 in-memory map 사용
        let map = self.self_nag_next.lock().await;
        match map.get(kind) {
            Some(t) => now >= *t,
            None => {
                drop(map);
                let mut m = self.self_nag_next.lock().await;
                m.insert(kind.into(), now + Duration::minutes(interval_min));
                false
            }
        }
    }

    async fn fire_self_nag_now(&self, kind: &str, title: &str, intent: &str) -> Result<()> {
        let s = self.settings.get();
        let stage = Stage::Nagging;
        let synthetic = Event {
            id: format!("self::{kind}"),
            title: title.into(),
            start: chrono::Local::now().to_rfc3339(),
            end: chrono::Local::now().to_rfc3339(),
            location: None,
            notes: Some(intent.into()),
        };
        let pick = self.pick_or_generate(&synthetic, stage, 0).await?;
        info!("[self-nag/{kind}] {}", pick.text);
        notify(&format!("📢 {title}"), &pick.text);
        log_event(&format!("self::{kind}"), stage, title, &pick.text, &format!("self::{kind}"));
        let audio = pick.audio_path.clone();
        let volume = stage.volume(&s.stage_volume);
        tokio::task::spawn_blocking(move || {
            let _ = player::play_blocking_with_volume(&audio, volume);
        })
        .await?;

        // Schedule next — DB와 in-memory 둘 다 업데이트
        let interval_min = match kind {
            "water" => s.self_nag.water.interval_min,
            "posture" => s.self_nag.posture.interval_min,
            "pomodoro" => s.self_nag.pomodoro.work_min,
            "sleep" => 24 * 60,
            _ => 60,
        };
        let next = Local::now() + Duration::minutes(interval_min);
        {
            let store = self.storage.lock().await;
            let _ = store.set_self_nag_next(kind, next.timestamp());
        }
        let mut m = self.self_nag_next.lock().await;
        m.insert(kind.into(), next);
        Ok(())
    }
}

trait HourTimeExt {
    fn hour(&self) -> u32;
    fn minute(&self) -> u32;
}
impl HourTimeExt for chrono::NaiveTime {
    fn hour(&self) -> u32 {
        chrono::Timelike::hour(self)
    }
    fn minute(&self) -> u32 {
        chrono::Timelike::minute(self)
    }
}
