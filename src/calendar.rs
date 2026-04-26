use crate::config;
use anyhow::{Context, Result};
use chrono::{DateTime, Local};
use serde::{Deserialize, Serialize};
use std::process::Command;

#[derive(Debug, Deserialize, Serialize, Clone)]
pub struct Event {
    pub id: String,
    pub title: String,
    pub start: String,
    pub end: String,
    pub location: Option<String>,
    pub notes: Option<String>,
}

impl Event {
    pub fn start_dt(&self) -> Result<DateTime<Local>> {
        DateTime::parse_from_rfc3339(&self.start)
            .map(|d| d.with_timezone(&Local))
            .context("invalid start date")
    }
}

pub fn read_today_events() -> Result<Vec<Event>> {
    let bin = config::cal_reader_path();
    if !bin.exists() {
        anyhow::bail!("cal_reader binary not found at {}", bin.display());
    }

    let out = Command::new(&bin)
        .output()
        .context("failed to run cal_reader")?;
    if !out.status.success() {
        let stderr = String::from_utf8_lossy(&out.stderr);
        anyhow::bail!("cal_reader failed: {stderr}");
    }
    let json = String::from_utf8(out.stdout)?;
    let events: Vec<Event> = serde_json::from_str(json.trim())
        .with_context(|| format!("failed to parse cal_reader output: {json}"))?;
    Ok(events)
}
