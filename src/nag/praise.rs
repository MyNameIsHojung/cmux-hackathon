use crate::config::Config;
use crate::nag::{player, tts};
use anyhow::{Context, Result};
use serde_json::json;
use std::path::PathBuf;

const PRAISE_DIR: &str = "praise_cache";

pub fn praise_dir() -> PathBuf {
    crate::config::data_dir().join(PRAISE_DIR)
}

pub fn build_prompt(persona: &str, event_title: &str, custom_tone: &str) -> String {
    let role = match persona {
        "dad" => "다정한 한국 아빠",
        "grandma" => "포근한 한국 할머니",
        "sister" => "쿨한 한국 누나/언니",
        _ => "잔소리 많지만 자식 사랑하는 한국 엄마",
    };
    let extra = if custom_tone.trim().is_empty() {
        String::new()
    } else {
        format!("\n[추가 톤 가이드] {custom_tone}")
    };
    format!(
        r#"역할: 너는 {role}. 자식이 미루던 일정을 막 끝냈다.

[방금 끝낸 일정] {event_title}

[작성 규칙]
1. 짧고 따뜻한 칭찬 한 마디 (1문장).
2. "우리 강아지", "우리 새끼", "이쁜 놈", "우리 자랑" 같은 다정한 표현 사용.
3. 호들갑 떨지 말고 진심 어린 톤.
4. 5개의 서로 다른 변형 만들 것.{extra}

[출력 형식]
JSON 배열만 출력. 예: ["우리 강아지 잘했네","역시 우리 새끼"]"#,
    )
}

pub async fn generate(
    client: &reqwest::Client,
    cfg: &Config,
    persona: &str,
    event_title: &str,
    custom_tone: &str,
    n: usize,
) -> Result<Vec<String>> {
    let prompt = build_prompt(persona, event_title, custom_tone);
    let url = format!(
        "https://generativelanguage.googleapis.com/v1beta/models/{}:generateContent?key={}",
        cfg.gemini_model, cfg.api_key
    );
    let _ = n;
    let body = json!({
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {
            "temperature": 1.0,
            "responseMimeType": "application/json"
        }
    });
    let resp = client.post(&url).json(&body).send().await?;
    let v: serde_json::Value = resp.json().await?;
    let text = v["candidates"][0]["content"]["parts"][0]["text"]
        .as_str()
        .context("Gemini response missing text")?;
    let lines: Vec<String> = serde_json::from_str(text.trim()).context("not JSON array")?;
    Ok(lines)
}

pub async fn fire_praise(
    cfg: &Config,
    persona: &str,
    event_title: &str,
    custom_tone: &str,
    volume: f32,
) -> Result<String> {
    let http = reqwest::Client::new();
    let lines = generate(&http, cfg, persona, event_title, custom_tone, 5).await?;
    let pick = lines
        .into_iter()
        .next()
        .ok_or_else(|| anyhow::anyhow!("no praise lines"))?;

    let dir = praise_dir();
    std::fs::create_dir_all(&dir)?;
    let safe: String = event_title
        .chars()
        .filter(|c| c.is_alphanumeric())
        .take(20)
        .collect();
    let ts = chrono::Utc::now().timestamp_millis();
    let path = dir.join(format!("praise_{persona}_{safe}_{ts}.mp3"));
    tts::synthesize(&http, cfg, &pick, &path).await?;

    let _ = notify_rust::Notification::new()
        .summary("🎉 잘했어!")
        .body(&pick)
        .appname("엄마의 잔소리")
        .show();

    let log_dir = crate::config::data_dir();
    let _ = std::fs::create_dir_all(&log_dir);
    use std::fs::OpenOptions;
    use std::io::Write;
    let entry = serde_json::json!({
        "ts": chrono::Local::now().to_rfc3339(),
        "stage": "praise",
        "title": event_title,
        "text": &pick,
        "kind": "praise",
    });
    if let Ok(mut f) = OpenOptions::new()
        .create(true)
        .append(true)
        .open(log_dir.join("events.jsonl"))
    {
        let _ = writeln!(f, "{}", entry);
    }

    let p = path.clone();
    tokio::task::spawn_blocking(move || {
        let _ = player::play_blocking_with_volume(&p, volume);
    })
    .await?;

    Ok(pick)
}
