use crate::config;
use anyhow::Result;
use rusqlite::{params, Connection};

pub struct Storage {
    pub conn: Connection,
}

#[derive(Debug, Clone)]
pub struct CachedRow {
    pub id: i64,
    pub text: String,
    pub audio_path: Option<String>,
    pub used_count: i64,
}

impl Storage {
    pub fn open() -> Result<Self> {
        let dir = config::data_dir();
        std::fs::create_dir_all(&dir)?;
        let conn = Connection::open(dir.join("nag.db"))?;
        conn.execute_batch(
            r#"
            CREATE TABLE IF NOT EXISTS nag_lines (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                event_id TEXT NOT NULL,
                stage TEXT NOT NULL,
                text TEXT NOT NULL,
                audio_path TEXT,
                used_count INTEGER DEFAULT 0,
                created_at INTEGER DEFAULT (strftime('%s','now'))
            );
            CREATE INDEX IF NOT EXISTS idx_event_stage ON nag_lines(event_id, stage);

            CREATE TABLE IF NOT EXISTS event_status (
                event_id TEXT PRIMARY KEY,
                completed_at INTEGER,
                title TEXT
            );
            "#,
        )?;
        // Migrate older schema: add title column if missing
        let _ = conn.execute("ALTER TABLE event_status ADD COLUMN title TEXT", []);
        // 페르소나/톤별 캐시 키
        let _ = conn.execute("ALTER TABLE nag_lines ADD COLUMN persona TEXT", []);
        let _ = conn.execute("ALTER TABLE nag_lines ADD COLUMN tone_hash TEXT", []);
        // self-nag 다음 발사 시점 (ack를 위한 영속 상태)
        conn.execute_batch(
            r#"
            CREATE TABLE IF NOT EXISTS self_nag_state (
                kind TEXT PRIMARY KEY,
                next_fire_at INTEGER
            );
            "#,
        )?;
        Ok(Self { conn })
    }

    pub fn get_self_nag_next(&self, kind: &str) -> Result<Option<i64>> {
        let mut stmt = self
            .conn
            .prepare("SELECT next_fire_at FROM self_nag_state WHERE kind=?1")?;
        let mut rows = stmt.query(params![kind])?;
        if let Some(r) = rows.next()? {
            Ok(Some(r.get(0)?))
        } else {
            Ok(None)
        }
    }

    pub fn set_self_nag_next(&self, kind: &str, next_at: i64) -> Result<()> {
        self.conn.execute(
            "INSERT OR REPLACE INTO self_nag_state(kind, next_fire_at) VALUES(?1, ?2)",
            params![kind, next_at],
        )?;
        Ok(())
    }

    pub fn cached_lines(
        &self,
        event_id: &str,
        stage: &str,
        persona: &str,
        tone_hash: &str,
    ) -> Result<Vec<CachedRow>> {
        let mut stmt = self.conn.prepare(
            "SELECT id, text, audio_path, used_count FROM nag_lines \
             WHERE event_id=?1 AND stage=?2 AND persona=?3 AND tone_hash=?4",
        )?;
        let rows = stmt.query_map(params![event_id, stage, persona, tone_hash], |r| {
            Ok(CachedRow {
                id: r.get(0)?,
                text: r.get(1)?,
                audio_path: r.get(2)?,
                used_count: r.get(3)?,
            })
        })?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    pub fn insert_line(
        &self,
        event_id: &str,
        stage: &str,
        text: &str,
        audio_path: Option<&str>,
        persona: &str,
        tone_hash: &str,
    ) -> Result<i64> {
        self.conn.execute(
            "INSERT INTO nag_lines(event_id, stage, text, audio_path, persona, tone_hash) \
             VALUES(?1,?2,?3,?4,?5,?6)",
            params![event_id, stage, text, audio_path, persona, tone_hash],
        )?;
        Ok(self.conn.last_insert_rowid())
    }

    pub fn bump_used(&self, id: i64) -> Result<()> {
        self.conn.execute(
            "UPDATE nag_lines SET used_count = used_count + 1 WHERE id = ?1",
            params![id],
        )?;
        Ok(())
    }

    pub fn mark_completed(&self, event_id: &str, title: Option<&str>) -> Result<()> {
        self.conn.execute(
            "INSERT OR REPLACE INTO event_status(event_id, completed_at, title) \
             VALUES(?1, strftime('%s','now'), COALESCE(?2, (SELECT title FROM event_status WHERE event_id=?1)))",
            params![event_id, title],
        )?;
        Ok(())
    }

    pub fn unmark_completed(&self, event_id: &str) -> Result<()> {
        self.conn.execute(
            "DELETE FROM event_status WHERE event_id=?1",
            params![event_id],
        )?;
        Ok(())
    }

    pub fn is_completed(&self, event_id: &str) -> Result<bool> {
        let mut stmt = self
            .conn
            .prepare("SELECT 1 FROM event_status WHERE event_id=?1")?;
        Ok(stmt.exists(params![event_id])?)
    }

    pub fn list_completed(&self) -> Result<Vec<(String, Option<String>, i64)>> {
        let mut stmt = self.conn.prepare(
            "SELECT event_id, title, completed_at FROM event_status ORDER BY completed_at DESC",
        )?;
        let rows = stmt.query_map([], |r| {
            Ok((
                r.get::<_, String>(0)?,
                r.get::<_, Option<String>>(1)?,
                r.get::<_, i64>(2)?,
            ))
        })?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }
}
