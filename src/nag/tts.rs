use crate::config::Config;
use anyhow::{Context, Result};
use base64::Engine;
use serde_json::json;
use std::path::{Path, PathBuf};

pub async fn synthesize(
    client: &reqwest::Client,
    cfg: &Config,
    text: &str,
    out_path: &Path,
) -> Result<()> {
    let s = crate::settings::load();
    let voice = crate::persona::persona_voice(&s.persona);
    synthesize_with_voice(client, cfg, text, voice, out_path).await
}

pub async fn synthesize_with_voice(
    client: &reqwest::Client,
    cfg: &Config,
    text: &str,
    voice: &str,
    out_path: &Path,
) -> Result<()> {
    let url = format!(
        "https://generativelanguage.googleapis.com/v1beta/models/{}:generateContent?key={}",
        cfg.tts_model, cfg.api_key
    );
    let body = json!({
        "contents": [{"parts": [{"text": text}]}],
        "generationConfig": {
            "responseModalities": ["AUDIO"],
            "speechConfig": {
                "voiceConfig": {
                    "prebuiltVoiceConfig": {"voiceName": voice}
                }
            }
        }
    });
    let resp = client.post(&url).json(&body).send().await?;
    let status = resp.status();
    let v: serde_json::Value = resp.json().await?;
    if !status.is_success() {
        anyhow::bail!("Gemini TTS error: {v}");
    }
    let inline = &v["candidates"][0]["content"]["parts"][0]["inlineData"];
    let mime = inline["mimeType"].as_str().context("no mimeType in TTS response")?;
    let b64 = inline["data"].as_str().context("no audio data in TTS response")?;
    let pcm = base64::engine::general_purpose::STANDARD.decode(b64)?;

    let sample_rate = parse_sample_rate(mime).unwrap_or(24000);
    let wav = pcm_to_wav(&pcm, sample_rate, 1, 16);

    if let Some(parent) = out_path.parent() {
        std::fs::create_dir_all(parent)?;
    }
    std::fs::write(out_path, wav)?;
    Ok(())
}

fn parse_sample_rate(mime: &str) -> Option<u32> {
    mime.split(';')
        .find_map(|p| p.trim().strip_prefix("rate="))
        .and_then(|s| s.parse().ok())
}

fn pcm_to_wav(pcm: &[u8], sample_rate: u32, channels: u16, bits_per_sample: u16) -> Vec<u8> {
    let byte_rate = sample_rate * channels as u32 * bits_per_sample as u32 / 8;
    let block_align = channels * bits_per_sample / 8;
    let data_size = pcm.len() as u32;
    let chunk_size = 36 + data_size;

    let mut out = Vec::with_capacity(44 + pcm.len());
    out.extend_from_slice(b"RIFF");
    out.extend_from_slice(&chunk_size.to_le_bytes());
    out.extend_from_slice(b"WAVE");
    out.extend_from_slice(b"fmt ");
    out.extend_from_slice(&16u32.to_le_bytes());
    out.extend_from_slice(&1u16.to_le_bytes()); // PCM
    out.extend_from_slice(&channels.to_le_bytes());
    out.extend_from_slice(&sample_rate.to_le_bytes());
    out.extend_from_slice(&byte_rate.to_le_bytes());
    out.extend_from_slice(&block_align.to_le_bytes());
    out.extend_from_slice(&bits_per_sample.to_le_bytes());
    out.extend_from_slice(b"data");
    out.extend_from_slice(&data_size.to_le_bytes());
    out.extend_from_slice(pcm);
    out
}

pub fn audio_dir() -> PathBuf {
    crate::config::data_dir().join("audio_cache")
}
