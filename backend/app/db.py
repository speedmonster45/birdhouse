from __future__ import annotations

import os
import sqlite3
from pathlib import Path
from typing import Optional

DATA_DIR = Path(os.getenv("DATA_DIR", "./data"))
IMG_DIR = DATA_DIR / "images"
THUMB_DIR = DATA_DIR / "thumbs"
AUDIO_DIR = DATA_DIR / "audio"
OTA_DIR = DATA_DIR / "ota"
DB_PATH = DATA_DIR / "feeder.db"

for _d in (IMG_DIR, THUMB_DIR, AUDIO_DIR, OTA_DIR):
    _d.mkdir(parents=True, exist_ok=True)


def get_conn(db_path: Optional[Path] = None) -> sqlite3.Connection:
    conn = sqlite3.connect(str(db_path or DB_PATH))
    conn.row_factory = sqlite3.Row
    return conn


def _ensure_column(conn: sqlite3.Connection, table: str, column: str, col_def: str) -> None:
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
                rejected_count INTEGER DEFAULT 0
            );

            CREATE TABLE IF NOT EXISTS push_tokens (
                token TEXT PRIMARY KEY,
                platform TEXT DEFAULT 'unknown',
                quiet_start_hour INTEGER DEFAULT 22,
                quiet_end_hour INTEGER DEFAULT 6
            );
            """
        )
        # Safe forward migrations for existing local databases
        _ensure_column(conn, "sightings", "favorite", "INTEGER DEFAULT 0")
        _ensure_column(conn, "sightings", "user_notes", "TEXT DEFAULT ''")
        _ensure_column(conn, "sightings", "media_type", "TEXT DEFAULT 'photo'")
        _ensure_column(conn, "sightings", "audio_path", "TEXT DEFAULT ''")
        _ensure_column(conn, "sightings", "audio_duration_sec", "REAL DEFAULT 0.0")
        _ensure_column(conn, "sightings", "location_label", "TEXT DEFAULT ''")
        _ensure_column(conn, "sightings", "owner_user_id", "TEXT DEFAULT ''")
        _ensure_column(conn, "feeder_status", "min_confidence", "REAL DEFAULT 0.85")
        _ensure_column(conn, "feeder_status", "rejected_count", "INTEGER DEFAULT 0")
