from __future__ import annotations

import hashlib
import os
import time
from typing import Dict

from app.db import get_conn

APP_ENV = os.getenv("APP_ENV", "prod").lower()  # "prod" | "dev"
AB_ENABLED = os.getenv("AB_ENABLED", "true").lower() in ("1", "true", "yes")

# Active A/B Experiments (deterministic 50/50 hash split per visitor_id)
EXPERIMENTS: Dict[str, dict] = {
    "confidence_display": {
        "description": "Percentage pill vs. trust-tier badge on sighting cards",
        "variants": ["A", "B"],  # A = "94% match", B = "High Match · 94%"
        "default": "A",
    },
    "feed_layout": {
        "description": "Standard 3-col editorial cards vs. spacious 2-col photo showcase",
        "variants": ["A", "B"],  # A = standard grid, B = wide showcase cards
        "default": "A",
    },
    "tour_cta": {
        "description": "Subtle demo banner vs. prominent quick-tour CTA",
        "variants": ["A", "B"],
        "default": "A",
    },
}


def init_ab_tables() -> None:
    with get_conn() as conn:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS ab_events (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                timestamp INTEGER NOT NULL,
                env TEXT NOT NULL,
                visitor_id TEXT NOT NULL,
                experiment TEXT NOT NULL,
                variant TEXT NOT NULL,
                event_name TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_ab_exp ON ab_events(experiment, variant, event_name);
            """
        )


def assign_variants(visitor_id: str) -> Dict[str, str]:
    """Deterministically assigns each visitor to A/B buckets across active experiments."""
    out: Dict[str, str] = {}
    for exp_key, cfg in EXPERIMENTS.items():
        if not AB_ENABLED:
            out[exp_key] = cfg["default"]
            continue
        digest = hashlib.sha256(f"{visitor_id}:{exp_key}".encode("utf-8")).hexdigest()
        bucket_idx = int(digest[:8], 16) % len(cfg["variants"])
        out[exp_key] = cfg["variants"][bucket_idx]
    return out


def record_ab_event(visitor_id: str, experiment: str, variant: str, event_name: str) -> None:
    with get_conn() as conn:
        conn.execute(
            "INSERT INTO ab_events(timestamp, env, visitor_id, experiment, variant, event_name) VALUES (?, ?, ?, ?, ?, ?)",
            (int(time.time()), APP_ENV, visitor_id[:64], experiment[:64], variant[:16], event_name[:64]),
        )


def get_ab_summary() -> list[dict]:
    with get_conn() as conn:
        rows = conn.execute(
            """
            SELECT env, experiment, variant, event_name, COUNT(*) AS count, COUNT(DISTINCT visitor_id) AS unique_users
            FROM ab_events
            GROUP BY env, experiment, variant, event_name
            ORDER BY experiment, variant, event_name
            """
        ).fetchall()
    return [dict(r) for r in rows]
