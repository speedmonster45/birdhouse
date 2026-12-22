from __future__ import annotations

import os
import re
import sqlite3
from pathlib import Path
from typing import Any, Optional, Sequence

DATA_DIR = Path(os.getenv("DATA_DIR", "./data"))
IMG_DIR = DATA_DIR / "images"
THUMB_DIR = DATA_DIR / "thumbs"
AUDIO_DIR = DATA_DIR / "audio"
OTA_DIR = DATA_DIR / "ota"
DB_PATH = DATA_DIR / "feeder.db"

for _d in (IMG_DIR, THUMB_DIR, AUDIO_DIR, OTA_DIR):
    _d.mkdir(parents=True, exist_ok=True)


def configure_data_dir(new_dir: Path) -> None:
    """Re-binds DATA_DIR, media directories, and DB_PATH (used by isolated tests)."""
    global DATA_DIR, IMG_DIR, THUMB_DIR, AUDIO_DIR, OTA_DIR, DB_PATH
    DATA_DIR = Path(new_dir)
    IMG_DIR = DATA_DIR / "images"
    THUMB_DIR = DATA_DIR / "thumbs"
    AUDIO_DIR = DATA_DIR / "audio"
    OTA_DIR = DATA_DIR / "ota"
    DB_PATH = DATA_DIR / "feeder.db"
    for d in (IMG_DIR, THUMB_DIR, AUDIO_DIR, OTA_DIR):
        d.mkdir(parents=True, exist_ok=True)


def get_database_url() -> str:
    url = os.getenv("DATABASE_URL", "").strip()
    if url.startswith("postgres://"):
        url = "postgresql://" + url[len("postgres://"):]
    return url


def is_postgres_enabled() -> bool:
    return get_database_url().startswith("postgresql://")


class _PgRow(dict):
    """Row wrapper supporting both dict['col'] and integer row[0] indexing (matching sqlite3.Row)."""

    def __init__(self, columns: Sequence[str], values: Sequence[Any]) -> None:
        super().__init__(zip(columns, values))
        self._values = tuple(values)

    def __getitem__(self, key: Any) -> Any:
        if isinstance(key, int):
            return self._values[key]
        return super().__getitem__(key)


class _PgCursorWrapper:
    def __init__(self, raw_cursor: Any) -> None:
        self._cur = raw_cursor

    @property
    def rowcount(self) -> int:
        return self._cur.rowcount

    def _wrap(self, row: Any) -> Any:
        if row is None:
            return None
        cols = [d[0] for d in (self._cur.description or [])]
        return _PgRow(cols, row)

    def fetchone(self) -> Any:
        return self._wrap(self._cur.fetchone())

    def fetchall(self) -> list[Any]:
        cols = [d[0] for d in (self._cur.description or [])]
        return [_PgRow(cols, r) for r in self._cur.fetchall()]


def _translate_sql_for_postgres(sql: str) -> str:
    """Translates SQLite-flavored DDL/DML (? placeholders, AUTOINCREMENT) cleanly to PostgreSQL."""
    s = sql.replace("INTEGER PRIMARY KEY AUTOINCREMENT", "SERIAL PRIMARY KEY")
    # Convert ? placeholders to %s outside single-quoted literals
    out: list[str] = []
    in_single = False
    for ch in s:
        if ch == "'":
            in_single = not in_single
            out.append(ch)
        elif ch == "?" and not in_single:
            out.append("%s")
        else:
            out.append(ch)
    return "".join(out)


class DBConnection:
    """Unified SQLite / PostgreSQL connection context manager."""

    def __init__(self, raw_conn: Any, is_pg: bool) -> None:
        self._conn = raw_conn
        self.is_pg = is_pg

    def execute(self, sql: str, params: Sequence[Any] = ()) -> Any:
        if self.is_pg:
            pg_sql = _translate_sql_for_postgres(sql)
            cur = self._conn.execute(pg_sql, tuple(params) if params else None)
            return _PgCursorWrapper(cur)
        return self._conn.execute(sql, tuple(params))

    def executescript(self, script: str) -> None:
        if self.is_pg:
            pg_script = _translate_sql_for_postgres(script)
            for stmt in [s.strip() for s in pg_script.split(";") if s.strip()]:
                self._conn.execute(stmt)
        else:
            self._conn.executescript(script)

    def commit(self) -> None:
        self._conn.commit()

    def rollback(self) -> None:
        self._conn.rollback()

    def close(self) -> None:
        self._conn.close()

    def __enter__(self) -> "DBConnection":
        return self

    def __exit__(self, exc_type: Any, exc: Any, tb: Any) -> None:
        try:
            if exc_type is None:
                self._conn.commit()
            else:
                self._conn.rollback()
        finally:
            self._conn.close()


def get_conn(db_path: Optional[Path] = None) -> DBConnection:
    pg_url = get_database_url()
    if db_path is None and pg_url.startswith("postgresql://"):
        import psycopg

        raw = psycopg.connect(pg_url)
        return DBConnection(raw, is_pg=True)

    raw = sqlite3.connect(str(db_path or DB_PATH), timeout=5.0)
    raw.row_factory = sqlite3.Row
    raw.execute("PRAGMA journal_mode=WAL")
    raw.execute("PRAGMA synchronous=NORMAL")
    raw.execute("PRAGMA foreign_keys=ON")
    raw.execute("PRAGMA busy_timeout=5000")
    return DBConnection(raw, is_pg=False)


def ensure_column(conn: DBConnection, table: str, column: str, col_def: str) -> None:
    if conn.is_pg:
        row = conn.execute(
            "SELECT column_name FROM information_schema.columns WHERE table_name = ? AND column_name = ?",
            (table, column),
        ).fetchone()
        if not row:
            conn.execute(f"ALTER TABLE {table} ADD COLUMN {column} {col_def}")
        return

    cols = {row["name"] for row in conn.execute(f"PRAGMA table_info({table})").fetchall()}
    if column not in cols:
        conn.execute(f"ALTER TABLE {table} ADD COLUMN {column} {col_def}")


def init_db(db_path: Optional[Path] = None) -> None:
    with get_conn(db_path) as conn:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS sightings (
                id TEXT PRIMARY KEY,
                device_id TEXT NOT NULL,
                timestamp INTEGER NOT NULL,
                image_path TEXT NOT NULL,
                thumb_path TEXT,
                trigger_reason TEXT NOT NULL,
                distance_mm INTEGER DEFAULT 0,
                dhash_hex TEXT,
                taxon_class TEXT DEFAULT 'unknown',
                classifier_species TEXT,
                classifier_confidence REAL DEFAULT 0.0,
                top3_json TEXT,
                verified_species TEXT,
                is_bird INTEGER DEFAULT 0,
                plumage_notes TEXT,
                behavior TEXT,
                field_note TEXT,
                seed_low INTEGER DEFAULT 0,
                user_corrected_species TEXT,
                notified INTEGER DEFAULT 0,
                favorite INTEGER DEFAULT 0,
                user_notes TEXT DEFAULT '',
                media_type TEXT DEFAULT 'photo',
                audio_path TEXT DEFAULT '',
                audio_duration_sec REAL DEFAULT 0.0,
                location_label TEXT DEFAULT '',
                owner_user_id TEXT DEFAULT ''
            );
            CREATE INDEX IF NOT EXISTS idx_sightings_time ON sightings(timestamp DESC);
            CREATE INDEX IF NOT EXISTS idx_sightings_species ON sightings(is_bird, verified_species);

            CREATE TABLE IF NOT EXISTS feeder_status (
                device_id TEXT PRIMARY KEY,
                last_seen INTEGER DEFAULT 0,
                battery_mv INTEGER DEFAULT 0,
                rssi INTEGER DEFAULT 0,
                fw_version TEXT DEFAULT 'unknown',
                boot_count INTEGER DEFAULT 0,
                snapshot_requested INTEGER DEFAULT 0,
                cooldown_sec INTEGER DEFAULT 30,
                country_iso3 TEXT DEFAULT 'USA',
                admin1_region TEXT DEFAULT 'NC',
                notify_squirrels INTEGER DEFAULT 0,
                min_confidence REAL DEFAULT 0.85,
                rejected_count INTEGER DEFAULT 0,
                solar_charging INTEGER DEFAULT 0,
                battery_valid INTEGER DEFAULT 0,
                raw_d3_mv INTEGER DEFAULT 0
            );

            CREATE TABLE IF NOT EXISTS push_tokens (
                token TEXT PRIMARY KEY,
                platform TEXT DEFAULT 'unknown',
                quiet_start_hour INTEGER DEFAULT 22,
                quiet_end_hour INTEGER DEFAULT 6,
                user_id TEXT DEFAULT '',
                token_type TEXT DEFAULT 'expo',
                apns_env TEXT DEFAULT 'production',
                updated_at INTEGER DEFAULT 0
            );

            CREATE TABLE IF NOT EXISTS user_preferences (
                user_id TEXT PRIMARY KEY,
                theme_mode TEXT DEFAULT 'auto',
                tour_done INTEGER DEFAULT 0,
                showcase_enabled INTEGER DEFAULT 1,
                min_confidence REAL DEFAULT 0.85,
                country_iso3 TEXT DEFAULT 'USA',
                admin1_region TEXT DEFAULT 'NC',
                push_enabled INTEGER DEFAULT 1,
                quiet_start_hour INTEGER DEFAULT 22,
                quiet_end_hour INTEGER DEFAULT 6,
                paired_feeders_json TEXT DEFAULT '[]',
                updated_at INTEGER DEFAULT 0
            );

            CREATE TABLE IF NOT EXISTS user_life_list (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                species TEXT NOT NULL,
                media_type TEXT DEFAULT 'photo',
                confidence REAL DEFAULT 0.90,
                timestamp INTEGER NOT NULL,
                location_label TEXT DEFAULT '',
                field_note TEXT DEFAULT '',
                user_notes TEXT DEFAULT '',
                image_url TEXT DEFAULT '',
                audio_url TEXT DEFAULT '',
                audio_duration_sec REAL DEFAULT 0.0,
                favorite INTEGER DEFAULT 0,
                source_device TEXT DEFAULT '',
                updated_at INTEGER DEFAULT 0
            );
            CREATE INDEX IF NOT EXISTS idx_user_ll_user ON user_life_list(user_id, timestamp DESC);
            CREATE INDEX IF NOT EXISTS idx_sightings_owner ON sightings(owner_user_id, timestamp DESC);
            CREATE INDEX IF NOT EXISTS idx_sightings_device ON sightings(device_id, timestamp DESC);
            CREATE INDEX IF NOT EXISTS idx_sightings_dhash ON sightings(dhash_hex);
            CREATE INDEX IF NOT EXISTS idx_push_user ON push_tokens(user_id);

            CREATE TABLE IF NOT EXISTS instagram_feed_species (
                species_key TEXT PRIMARY KEY,
                display_species TEXT NOT NULL,
                sighting_id TEXT NOT NULL,
                image_url TEXT NOT NULL,
                confidence REAL DEFAULT 0.0,
                status TEXT DEFAULT 'queued',
                ig_media_id TEXT DEFAULT '',
                created_at INTEGER NOT NULL,
                published_at INTEGER DEFAULT 0
            );
            CREATE INDEX IF NOT EXISTS idx_ig_feed_status ON instagram_feed_species(status, created_at DESC);

            CREATE TABLE IF NOT EXISTS shard_registry (
                shard_id TEXT PRIMARY KEY,
                region_key TEXT DEFAULT 'us-central1',
                dsn_env_var TEXT NOT NULL,
                status TEXT DEFAULT 'active',
                tenant_count INTEGER DEFAULT 0,
                created_at INTEGER NOT NULL
            );
            """
        )
        # Safe forward migrations for existing databases (SQLite & PostgreSQL)
        ensure_column(conn, "sightings", "favorite", "INTEGER DEFAULT 0")
        ensure_column(conn, "sightings", "user_notes", "TEXT DEFAULT ''")
        ensure_column(conn, "sightings", "media_type", "TEXT DEFAULT 'photo'")
        ensure_column(conn, "sightings", "audio_path", "TEXT DEFAULT ''")
        ensure_column(conn, "sightings", "audio_duration_sec", "REAL DEFAULT 0.0")
        ensure_column(conn, "sightings", "location_label", "TEXT DEFAULT ''")
        ensure_column(conn, "sightings", "owner_user_id", "TEXT DEFAULT ''")
        ensure_column(conn, "feeder_status", "min_confidence", "REAL DEFAULT 0.85")
        ensure_column(conn, "feeder_status", "rejected_count", "INTEGER DEFAULT 0")
        ensure_column(conn, "feeder_status", "solar_charging", "INTEGER DEFAULT 0")
        ensure_column(conn, "feeder_status", "battery_valid", "INTEGER DEFAULT 0")
        ensure_column(conn, "feeder_status", "raw_d3_mv", "INTEGER DEFAULT 0")
        ensure_column(conn, "push_tokens", "user_id", "TEXT DEFAULT ''")
        ensure_column(conn, "push_tokens", "token_type", "TEXT DEFAULT 'expo'")
        ensure_column(conn, "push_tokens", "apns_env", "TEXT DEFAULT 'production'")
        ensure_column(conn, "push_tokens", "updated_at", "INTEGER DEFAULT 0")
