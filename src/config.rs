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

/// Parse simple KEY=VALUE lines from a .env file into a HashMap.
/// More robust than dotenvy for paths with spaces / launchd context.
fn parse_env_file(path: &std::path::Path) -> std::collections::HashMap<String, String> {
    let mut map = std::collections::HashMap::new();
    let Ok(content) = std::fs::read_to_string(path) else {
        return map;
    };
    for line in content.lines() {
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if let Some((k, v)) = line.split_once('=') {
            let k = k.trim().to_string();
            let v = v.trim().trim_matches('"').trim_matches('\'').to_string();
            map.insert(k, v);
        }
    }
    map
}

impl Config {
    pub fn from_env() -> Result<Self> {
        // Try multiple .env locations, manually parse to avoid dotenvy edge cases
        let candidates = [
            data_dir().join(".env"),
            dirs::home_dir()
                .map(|h| h.join("Library/Application Support/MomNag/.env"))
                .unwrap_or_default(),
            std::path::PathBuf::from(".env"),
        ];
        let mut file_vars: std::collections::HashMap<String, String> =
            std::collections::HashMap::new();
        for p in &candidates {
            if p.exists() {
                let parsed = parse_env_file(p);
                for (k, v) in parsed {
                    file_vars.entry(k).or_insert(v);
                }
            }
        }

        // env::var first, then fall back to file
        let get = |key: &str| -> Option<String> {
            env::var(key).ok().or_else(|| file_vars.get(key).cloned())
        };

        Ok(Self {
            api_key: get("GOOGLE_API_KEY")
                .filter(|v| !v.is_empty())
                .context(
                    "GOOGLE_API_KEY missing — ~/Library/Application Support/MomNag/.env 확인",
                )?,
            gemini_model: get("GEMINI_MODEL")
                .filter(|v| !v.is_empty())
                .unwrap_or_else(|| "gemini-3-flash-preview".into()),
            tts_model: get("TTS_MODEL")
                .filter(|v| !v.is_empty())
                .unwrap_or_else(|| "gemini-3.1-flash-tts-preview".into()),
            tts_voice: get("TTS_VOICE")
                .filter(|v| !v.is_empty())
                .unwrap_or_else(|| "Pulcherrima".into()),
        })
    }
}
