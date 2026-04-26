mod calendar;
mod config;
mod nag;
mod persona;
mod settings;
mod storage;

use anyhow::Result;
use tracing::info;

#[tokio::main]
async fn main() -> Result<()> {
    dotenvy::dotenv().ok();
    // Also try data_dir/.env (production install path)
    if let Some(home) = dirs::home_dir() {
        let p = home.join("Library/Application Support/MomNag/.env");
        if p.exists() {
            dotenvy::from_path(&p).ok();
        }
    }
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("mom_nag=info")),
        )
        .init();

    let args: Vec<String> = std::env::args().collect();
    let cmd = args.get(1).map(String::as_str).unwrap_or("run");
    let rest: Vec<String> = args.iter().skip(2).cloned().collect();

    match cmd {
        "run" => run_daemon().await,
        "list" => list_today().await,
        "done" => mark_done(&rest).await,
        "test" => test_tts(&rest).await,
        "test-nag" => test_nag(&rest).await,
        "test-gen" => test_gen(&rest).await,
        "test-cal" => test_cal().await,
        "hall" => hall_of_fame().await,
        "completed" => list_completed().await,
        "undone" => unmark_done(&rest).await,
        "ack-self" => ack_self(&rest).await,
        other => {
            eprintln!("unknown command: {other}");
            eprintln!("usage: mom-nag [run|list|done|test|test-nag|test-cal]");
            Ok(())
        }
    }
}

async fn run_daemon() -> Result<()> {
    let cfg = config::Config::from_env()?;
    let store = storage::Storage::open()?;
    info!("엄마의 잔소리 데몬 시작!");
    let scheduler = nag::scheduler::Scheduler::new(cfg, store);
    scheduler.run().await
}

async fn list_today() -> Result<()> {
    let events = calendar::read_today_events()?;
    println!("오늘 일정 {} 개:", events.len());
    for e in events {
        println!(
            "  [{}] {} @ {}",
            e.start,
            e.title,
            e.location.as_deref().unwrap_or("-")
        );
    }
    Ok(())
}

async fn mark_done(args: &[String]) -> Result<()> {
    let store = storage::Storage::open()?;
    let s = settings::load();
    let mut titles: Vec<String> = Vec::new();

    let all_flag = args.iter().any(|a| a == "--all");
    let positional: Vec<&String> = args.iter().filter(|a| !a.starts_with("--")).collect();

    if let Some(id) = positional.first() {
        let title = positional.get(1).map(|s| s.as_str());
        store.mark_completed(id, title)?;
        let display = title.unwrap_or(id);
        println!("✓ {display} 완료 처리");
        titles.push(title.unwrap_or(id).to_string());
    } else if all_flag {
        // --all: 모든 미완료 잔소리 일정 한번에
        let title_map = recent_titles_from_events_log();
        let mut stmt = store.conn.prepare(
            "SELECT DISTINCT event_id FROM nag_lines \
             WHERE created_at > strftime('%s','now','-12 hours') \
             AND event_id NOT LIKE 'self::%' \
             AND event_id NOT IN (SELECT event_id FROM event_status)",
        )?;
        let rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
        let ids: Vec<String> = rows.filter_map(Result::ok).collect();
        for id in &ids {
            let title = title_map.get(id).cloned();
            store.mark_completed(id, title.as_deref())?;
            let display = title.as_deref().unwrap_or(id);
            println!("✓ {display} 완료 처리");
            titles.push(title.unwrap_or_else(|| id.clone()));
        }
        if ids.is_empty() {
            println!("(미완료 잔소리 일정 없음)");
        }
    } else {
        // 기본: 가장 최근에 잔소리 받은 미완료 일정 1개만 마킹
        let title_map = recent_titles_from_events_log();
        let mut stmt = store.conn.prepare(
            "SELECT n.event_id FROM nag_lines n \
             LEFT JOIN event_status s ON n.event_id = s.event_id \
             WHERE n.event_id NOT LIKE 'self::%' \
             AND s.event_id IS NULL \
             ORDER BY n.created_at DESC LIMIT 1",
        )?;
        let mut rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
        if let Some(Ok(id)) = rows.next() {
            let title = title_map.get(&id).cloned();
            store.mark_completed(&id, title.as_deref())?;
            let display = title.as_deref().unwrap_or(&id);
            println!("✓ {display} 완료 처리");
            titles.push(title.unwrap_or_else(|| id.clone()));
        } else {
            println!("(미완료 잔소리 일정 없음)");
        }
    }

    if s.praise_enabled && !titles.is_empty() {
        let cfg = config::Config::from_env()?;
        let title = titles.first().cloned().unwrap_or_default();
        let volume = (s.stage_volume.gentle + s.stage_volume.nagging) / 2.0;
        match nag::praise::fire_praise(&cfg, &s.persona, &title, &s.custom_tone, volume).await {
            Ok(line) => println!("🎉 칭찬: {line}"),
            Err(e) => eprintln!("칭찬 생성 실패: {e:#}"),
        }
    }
    Ok(())
}

async fn test_tts(args: &[String]) -> Result<()> {
    let text = args
        .first()
        .map(String::as_str)
        .unwrap_or("야 임마, 테스트 중이야");
    let cfg = config::Config::from_env()?;
    let http = reqwest::Client::new();
    let path = std::path::PathBuf::from("./audio_cache/test.mp3");
    nag::tts::synthesize(&http, &cfg, text, &path).await?;
    println!("재생 중: {text}");
    nag::player::play_blocking(&path)?;
    Ok(())
}

async fn test_nag(args: &[String]) -> Result<()> {
    use crate::calendar::Event;
    use crate::persona::Stage;
    let s = settings::load();
    let title = args.first().cloned().unwrap_or_else(|| "테스트 일정".into());
    let stage = match args.get(1).map(String::as_str) {
        Some("nagging") => Stage::Nagging,
        Some("angry") => Stage::Angry,
        Some("explosive") => Stage::Explosive,
        _ => Stage::Gentle,
    };
    let cfg = config::Config::from_env()?;
    let http = reqwest::Client::new();
    let event = Event {
        id: "test".into(),
        title: title.clone(),
        start: chrono::Local::now().to_rfc3339(),
        end: chrono::Local::now().to_rfc3339(),
        location: Some("테스트 장소".into()),
        notes: None,
    };
    let overdue = match stage {
        Stage::Gentle => 5,
        Stage::Nagging => 15,
        Stage::Angry => 45,
        Stage::Explosive => 90,
    };
    let lines = nag::generator::generate(&http, &cfg, &event, stage, overdue, 5).await?;
    println!("생성된 잔소리 ({}):", stage.as_str());
    for l in &lines {
        println!("  - {l}");
    }
    let pick = lines.first().expect("no lines").clone();
    let dir = config::data_dir().join("audio_cache");
    std::fs::create_dir_all(&dir)?;
    let path = dir.join(format!("test_{}.mp3", stage.as_str()));
    nag::tts::synthesize(&http, &cfg, &pick, &path).await?;

    // Write to events.jsonl so UI displays popup
    use std::fs::OpenOptions;
    use std::io::Write;
    let entry = serde_json::json!({
        "ts": chrono::Local::now().to_rfc3339(),
        "event_id": "test",
        "stage": stage.as_str(),
        "title": title,
        "text": pick,
        "kind": "test",
    });
    if let Ok(mut f) = OpenOptions::new()
        .create(true)
        .append(true)
        .open(config::data_dir().join("events.jsonl"))
    {
        let _ = writeln!(f, "{}", entry);
    }

    println!("재생: {pick}");
    let volume = stage.volume(&s.stage_volume);
    nag::player::play_blocking_with_volume(&path, volume)?;
    Ok(())
}

async fn test_gen(args: &[String]) -> Result<()> {
    use crate::calendar::Event;
    use crate::persona::Stage;
    let title = args.first().cloned().unwrap_or_else(|| "치과 예약".into());
    let stage = match args.get(1).map(String::as_str) {
        Some("nagging") => Stage::Nagging,
        Some("angry") => Stage::Angry,
        Some("explosive") => Stage::Explosive,
        _ => Stage::Gentle,
    };
    let cfg = config::Config::from_env()?;
    let http = reqwest::Client::new();
    let event = Event {
        id: "test".into(),
        title,
        start: chrono::Local::now().to_rfc3339(),
        end: chrono::Local::now().to_rfc3339(),
        location: Some("강남역".into()),
        notes: None,
    };
    let overdue = match stage {
        Stage::Gentle => 5,
        Stage::Nagging => 15,
        Stage::Angry => 45,
        Stage::Explosive => 90,
    };
    let lines = nag::generator::generate(&http, &cfg, &event, stage, overdue, 5).await?;
    println!("[{}] 잔소리 5종:", stage.as_str());
    for (i, l) in lines.iter().enumerate() {
        println!("  {}. {}", i + 1, l);
    }
    Ok(())
}

fn recent_titles_from_events_log() -> std::collections::HashMap<String, String> {
    use std::collections::HashMap;
    use std::io::{BufRead, BufReader};
    let mut out = HashMap::new();
    let path = config::data_dir().join("events.jsonl");
    if let Ok(f) = std::fs::File::open(&path) {
        for line in BufReader::new(f).lines().map_while(Result::ok) {
            if let Ok(v) = serde_json::from_str::<serde_json::Value>(&line) {
                if let (Some(id), Some(title)) = (
                    v.get("event_id").and_then(|x| x.as_str()),
                    v.get("title").and_then(|x| x.as_str()),
                ) {
                    out.insert(id.to_string(), title.to_string());
                }
            }
        }
    }
    out
}

async fn ack_self(args: &[String]) -> Result<()> {
    let kind = args
        .first()
        .ok_or_else(|| anyhow::anyhow!("usage: ack-self <pomodoro|water|posture|sleep>"))?;
    let s = settings::load();
    let interval_min = match kind.as_str() {
        "pomodoro" => s.self_nag.pomodoro.work_min,
        "water" => s.self_nag.water.interval_min,
        "posture" => s.self_nag.posture.interval_min,
        "sleep" => 24 * 60,
        _ => anyhow::bail!("unknown self-nag kind: {kind}"),
    };
    let next = chrono::Local::now() + chrono::Duration::minutes(interval_min);
    let store = storage::Storage::open()?;
    store.set_self_nag_next(kind, next.timestamp())?;
    println!("✓ {kind} 다음 알림: {} 후 ({})", interval_min, next.format("%H:%M"));
    Ok(())
}

async fn unmark_done(args: &[String]) -> Result<()> {
    let id = args
        .first()
        .ok_or_else(|| anyhow::anyhow!("usage: undone <event_id>"))?;
    let store = storage::Storage::open()?;
    store.unmark_completed(id)?;
    println!("↺ {id} 완료 해제 — 다시 잔소리 발사됩니다");
    Ok(())
}

async fn list_completed() -> Result<()> {
    let store = storage::Storage::open()?;
    let rows = store.list_completed()?;
    let entries: Vec<serde_json::Value> = rows
        .into_iter()
        .map(|(id, title, ts)| {
            serde_json::json!({
                "event_id": id,
                "title": title,
                "completed_at": ts,
            })
        })
        .collect();
    println!("{}", serde_json::to_string(&entries)?);
    Ok(())
}

async fn hall_of_fame() -> Result<()> {
    let store = storage::Storage::open()?;
    // 캐시 미사용 모드 — 최근 생성된 잔소리 10개 (시각순)
    let mut stmt = store.conn.prepare(
        "SELECT text, stage, datetime(created_at,'unixepoch','localtime') \
         FROM nag_lines ORDER BY created_at DESC LIMIT 10",
    )?;
    let rows = stmt.query_map([], |r| {
        let t: String = r.get(0)?;
        let s: String = r.get(1)?;
        let ts: String = r.get(2)?;
        Ok((t, s, ts))
    })?;
    println!("🏆 최근 잔소리 명예의 전당 TOP 10");
    println!();
    let mut i = 0;
    for row in rows {
        let (text, stage, ts) = row?;
        i += 1;
        println!("{i:>2}. [{stage}] {ts}");
        println!("    {text}");
        println!();
    }
    if i == 0 {
        println!("(기록 없음 — 잔소리 좀 들어봐야 한다 이놈아)");
    }
    Ok(())
}

async fn test_cal() -> Result<()> {
    let events = calendar::read_today_events()?;
    println!("{}", serde_json::to_string_pretty(&events)?);
    Ok(())
}
