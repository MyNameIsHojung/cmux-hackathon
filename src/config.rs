use anyhow::{Context, Result};
use std::env;
use std::path::PathBuf;

#[derive(Clone, Debug)]
pub struct Config {
    pub api_key: String,
    pub gemini_model: String,
    pub tts_model: String,
    pub tts_voice: String,
}

pub fn data_dir() -> PathBuf {
    if let Ok(p) = env::var("MOMNAG_DATA_DIR") {
        return PathBuf::from(p);
    }
    if let Some(home) = dirs::home_dir() {
        let p = home.join("Library/Application Support/MomNag");
        return p;
    }
    PathBuf::from("./data")
}

pub fn cal_reader_path() -> PathBuf {
    if let Ok(p) = env::var("MOMNAG_CAL_READER") {
        return PathBuf::from(p);
    }
    let candidates = [
        PathBuf::from("./bin/cal_reader"),
        std::env::current_exe()
            .ok()
            .and_then(|p| p.parent().map(|d| d.join("cal_reader")))
            .unwrap_or_default(),
    ];
    for c in candidates {
        if c.exists() {
            return c;
        }
    }
    PathBuf::from("cal_reader")
}

pub fn assets_dir() -> PathBuf {
    if let Ok(p) = env::var("MOMNAG_ASSETS_DIR") {
        return PathBuf::from(p);
    }
    PathBuf::from("./assets")
}

impl Config {
    pub fn from_env() -> Result<Self> {
        // Load .env from data dir if present
        let env_path = data_dir().join(".env");
        if env_path.exists() {
            dotenvy::from_path(&env_path).ok();
        }
        Ok(Self {
            api_key: env::var("GOOGLE_API_KEY").context("GOOGLE_API_KEY missing")?,
            gemini_model: env::var("GEMINI_MODEL")
                .unwrap_or_else(|_| "gemini-3-flash-preview".into()),
            tts_model: env::var("TTS_MODEL")
                .unwrap_or_else(|_| "gemini-3.1-flash-tts-preview".into()),
            tts_voice: env::var("TTS_VOICE").unwrap_or_else(|_| "Kore".into()),
        })
    }
}
