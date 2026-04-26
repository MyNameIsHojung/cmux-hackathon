use crate::calendar::Event;
use crate::config::Config;
use crate::persona::{build_prompt, Stage};
use anyhow::{Context, Result};
use serde_json::json;

pub async fn generate(
    client: &reqwest::Client,
    cfg: &Config,
    event: &Event,
    stage: Stage,
    overdue_min: i64,
    n: usize,
) -> Result<Vec<String>> {
    let s = crate::settings::load();
    generate_with(
        client,
        cfg,
        event,
        stage,
        overdue_min,
        n,
        &s.persona,
        &s.custom_tone,
    )
    .await
}

pub async fn generate_with(
    client: &reqwest::Client,
    cfg: &Config,
    event: &Event,
    stage: Stage,
    overdue_min: i64,
    n: usize,
    persona: &str,
    custom_tone: &str,
) -> Result<Vec<String>> {
    let prompt = build_prompt(event, stage, overdue_min, n, persona, custom_tone);
    let url = format!(
        "https://generativelanguage.googleapis.com/v1beta/models/{}:generateContent?key={}",
        cfg.gemini_model, cfg.api_key
    );
    let body = json!({
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {
            "temperature": 1.1,
            "responseMimeType": "application/json"
        }
    });
    let resp = client.post(&url).json(&body).send().await?;
    let status = resp.status();
    let v: serde_json::Value = resp.json().await?;
    if !status.is_success() {
        anyhow::bail!("Gemini error: {v}");
    }
    let text = v["candidates"][0]["content"]["parts"][0]["text"]
        .as_str()
        .context("Gemini response missing text")?;
    let lines: Vec<String> = serde_json::from_str(text.trim())
        .with_context(|| format!("Gemini did not return JSON array. Got: {text}"))?;
    Ok(lines)
}
