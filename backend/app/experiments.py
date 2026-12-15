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
        "variants": ["A", "B"],  # A = "94% match", B = "Verified High · 94%"
        "default": "A",
        "env_scope": "all",
    },
    "feed_layout": {
        "description": "Standard 3-col editorial cards vs. spacious 2-col photo showcase",
        "variants": ["A", "B"],  # A = standard grid, B = wide showcase cards
        "default": "A",
        "env_scope": "all",
    },
    "tour_cta": {
        "description": "Subtle demo banner vs. prominent quick-tour CTA",
        "variants": ["A", "B"],
        "default": "A",
        "env_scope": "all",
    },
    "forecast_card_style": {
        "description": "Prime Birding Window forecast: Compact Dawn/Dusk banner (A) vs. 6-Hour Probability Strip (B)",
        "variants": ["A", "B"],
        "default": "A",
        "env_scope": "dev",
        "flag": "dev_activity_forecast",
    },
    "rarity_badge_style": {
        "description": "Species Rarity & Discovery XP: Subtle rarity pill (A) vs. Gold XP badge + Discovery Points (B)",
        "variants": ["A", "B"],
        "default": "A",
        "env_scope": "dev",
        "flag": "dev_rarity_badges",
    },
    "compare_layout": {
        "description": "Look-Alike Species Helper: Field-guide hint drawer (A) vs. Interactive field-mark checklist (B)",
        "variants": ["A", "B"],
        "default": "A",
        "env_scope": "dev",
        "flag": "dev_species_compare",
    },
    "cad_default_view": {
        "description": "3D Model Viewer Default Style: Bambu P2S 3D-Printed Studio (A) vs. CAD Assembly Blueprint (B)",
        "variants": ["A", "B"],
        "default": "A",
        "env_scope": "dev",
        "flag": "dev_cad_blueprint",
    },
    "biome_theme_badge": {
        "description": "Seasonal & Location Biome indicator: Compact header pill (A) vs. Atmospheric location/distance ribbon (B)",
        "variants": ["A", "B"],
        "default": "A",
        "env_scope": "dev",
        "flag": "dev_biome_themes",
    },
    "watch_default_style": {
        "description": "Apple Watch Companion default style: Field Compass radar ring (A) vs. Trail Instrument telemetry HUD (B)",
        "variants": ["A", "B"],
        "default": "A",
        "env_scope": "dev",
        "flag": "dev_watch_styles",
    },
    "schedule_card_style": {
        "description": "Local Bird Schedule card: Compact Active-Now Carousel (A) vs. Inline 3% Wake/Sleep Alert Rows (B)",
        "variants": ["A", "B"],
        "default": "A",
        "env_scope": "dev",
        "flag": "dev_bird_schedules",
    },
}


def init_ab_tables() -> None:
    with get_conn() as conn:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS visitors (
                visitor_id TEXT PRIMARY KEY,
                env TEXT NOT NULL,
                first_seen INTEGER NOT NULL,
                last_seen INTEGER NOT NULL,
                visit_count INTEGER NOT NULL DEFAULT 1,
                device_type TEXT NOT NULL DEFAULT 'desktop'
            );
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


def track_visitor(visitor_id: str, user_agent: str = "") -> dict:
    """First-party cookie-backed new vs. returning visitor tracker (works on Render & local Wi-Fi!)."""
    now = int(time.time())
    ua = (user_agent or "").lower()
    dev_type = "mobile" if any(k in ua for k in ("iphone", "android", "mobile", "ipad")) else "desktop"

    with get_conn() as conn:
        row = conn.execute(
            "SELECT first_seen, last_seen, visit_count FROM visitors WHERE visitor_id=?",
            (visitor_id,),
        ).fetchone()
        if not row:
            conn.execute(
                "INSERT INTO visitors(visitor_id, env, first_seen, last_seen, visit_count, device_type) VALUES (?, ?, ?, ?, 1, ?)",
                (visitor_id, APP_ENV, now, now, dev_type),
            )
            return {"is_new_visitor": True, "visit_count": 1, "device_type": dev_type}

        # Increment visit_count only if > 30 min since last seen (new session)
        new_count = row["visit_count"] + (1 if (now - row["last_seen"]) > 1800 else 0)
        conn.execute(
            "UPDATE visitors SET last_seen=?, visit_count=?, device_type=? WHERE visitor_id=?",
            (now, new_count, dev_type, visitor_id),
        )
        return {"is_new_visitor": False, "visit_count": new_count, "device_type": dev_type}


def get_visitor_stats() -> dict:
    now = int(time.time())
    day_ago = now - 86400
    with get_conn() as conn:
        total = conn.execute("SELECT COUNT(*) FROM visitors").fetchone()[0]
        returning = conn.execute("SELECT COUNT(*) FROM visitors WHERE visit_count > 1").fetchone()[0]
        new_24h = conn.execute("SELECT COUNT(*) FROM visitors WHERE first_seen >= ?", (day_ago,)).fetchone()[0]
        mobile = conn.execute("SELECT COUNT(*) FROM visitors WHERE device_type = 'mobile'").fetchone()[0]
    return {
        "total_unique_visitors": total,
        "returning_visitors": returning,
        "new_last_24h": new_24h,
        "mobile_visitors": mobile,
    }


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
