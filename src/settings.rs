use crate::config;
use anyhow::Result;
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use std::path::PathBuf;
use std::sync::{Arc, RwLock};

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct Settings {
    pub muted: bool,
    pub snooze_until: Option<DateTime<Utc>>,
    pub persona: String,
    pub stage_thresholds: StageThresholds,
    pub stage_volume: StageVolume,
    pub popup_position: String,
    pub praise_enabled: bool,
    pub self_nag: SelfNagConfig,
    pub reminders_enabled: bool,
    pub webhooks: Webhooks,
    pub global_hotkey: String,
    pub custom_tone: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct StageThresholds {
    pub gentle_to_nagging: i64,
    pub nagging_to_angry: i64,
    pub angry_to_explosive: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct StageVolume {
    pub gentle: f32,
    pub nagging: f32,
    pub angry: f32,
    pub explosive: f32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct SelfNagConfig {
    pub pomodoro: PomodoroCfg,
    pub water: IntervalCfg,
    pub posture: IntervalCfg,
    pub sleep: SleepCfg,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct PomodoroCfg {
    pub enabled: bool,
    pub work_min: i64,
    pub break_min: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct IntervalCfg {
    pub enabled: bool,
    pub interval_min: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct SleepCfg {
    pub enabled: bool,
    pub at_hour: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct Webhooks {
    pub slack: String,
}

impl Default for Settings {
    fn default() -> Self {
        Self {
            muted: false,
            snooze_until: None,
            persona: "mom".into(),
            stage_thresholds: StageThresholds::default(),
            stage_volume: StageVolume::default(),
            popup_position: "topRight".into(),
            praise_enabled: true,
            self_nag: SelfNagConfig::default(),
            reminders_enabled: false,
            webhooks: Webhooks::default(),
            global_hotkey: "cmd+option+d".into(),
            custom_tone: String::new(),
        }
    }
}

impl Default for StageThresholds {
    fn default() -> Self {
        Self {
            gentle_to_nagging: 10,
            nagging_to_angry: 30,
            angry_to_explosive: 60,
        }
    }
}

impl Default for StageVolume {
    fn default() -> Self {
        Self {
            gentle: 0.55,
            nagging: 0.75,
            angry: 0.9,
            explosive: 1.0,
        }
    }
}

impl Default for SelfNagConfig {
    fn default() -> Self {
        Self {
            pomodoro: PomodoroCfg::default(),
            water: IntervalCfg {
                enabled: false,
                interval_min: 60,
            },
            posture: IntervalCfg {
                enabled: false,
                interval_min: 30,
            },
            sleep: SleepCfg::default(),
        }
    }
}

impl Default for PomodoroCfg {
    fn default() -> Self {
        Self { enabled: false, work_min: 25, break_min: 5 }
    }
}

impl Default for IntervalCfg {
    fn default() -> Self {
        Self { enabled: false, interval_min: 60 }
    }
}

impl Default for SleepCfg {
    fn default() -> Self {
        Self { enabled: false, at_hour: 23 }
    }
}

impl Default for Webhooks {
    fn default() -> Self {
        Self { slack: String::new() }
    }
}

pub fn settings_path() -> PathBuf {
    config::data_dir().join("settings.json")
}

pub fn load() -> Settings {
    let path = settings_path();
    if let Ok(s) = std::fs::read_to_string(&path) {
        if let Ok(parsed) = serde_json::from_str::<Settings>(&s) {
            return parsed;
        }
    }
    let s = Settings::default();
    let _ = save(&s);
    s
}

pub fn save(s: &Settings) -> Result<()> {
    let path = settings_path();
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent)?;
    }
    let json = serde_json::to_string_pretty(s)?;
    std::fs::write(path, json)?;
    Ok(())
}

#[derive(Clone)]
pub struct SettingsHandle(Arc<RwLock<Settings>>);

impl SettingsHandle {
    pub fn new() -> Self {
        Self(Arc::new(RwLock::new(load())))
    }
    pub fn get(&self) -> Settings {
        self.0.read().unwrap().clone()
    }
    /// Reload from disk (UI may have edited it).
    pub fn refresh(&self) {
        let fresh = load();
        let mut w = self.0.write().unwrap();
        *w = fresh;
    }
}
