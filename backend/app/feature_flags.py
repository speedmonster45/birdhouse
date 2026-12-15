from __future__ import annotations

import os
from dataclasses import dataclass
from typing import Dict

from app.experiments import APP_ENV


@dataclass(frozen=True)
class FeatureFlagDef:
    key: str
    label: str
    description: str
    prod_default: bool
    dev_default: bool
    app_prod_default: bool
    app_dev_default: bool
    env_var: str


FLAG_DEFINITIONS: Dict[str, FeatureFlagDef] = {
    "usb_snap_bench": FeatureFlagDef(
        key="usb_snap_bench",
        label="USB-C Bench Snap (ESP32 Direct)",
        description="Pull a frame directly from a USB-connected ESP32-S3 while developing. Strictly disabled in Production.",
        prod_default=False,
        dev_default=True,
        app_prod_default=False,
        app_dev_default=True,
        env_var="FLAG_USB_SNAP_BENCH",
    ),
    "phone_camera_capture": FeatureFlagDef(
        key="phone_camera_capture",
        label="Phone Camera Bird Photo Capture",
        description="Allow capturing or uploading bird photos directly from the phone camera to identify and add to the Life List.",
        prod_default=True,
        dev_default=True,
        app_prod_default=True,
        app_dev_default=True,
        env_var="FLAG_PHONE_CAMERA_CAPTURE",
    ),
    "bird_song_catcher": FeatureFlagDef(
        key="bird_song_catcher",
        label="On-the-Go Bird Song Catcher",
        description="Record and identify wild bird songs while away from home Wi-Fi and add them to the Life List.",
        prod_default=True,
        dev_default=True,
        app_prod_default=True,
        app_dev_default=True,
        env_var="FLAG_BIRD_SONG_CATCHER",
    ),
    "google_sso_auth": FeatureFlagDef(
        key="google_sso_auth",
        label="Account Sign-In & Google SSO",
        description="Enable unified user accounts with Email/Password and Google OAuth 2.0 SSO across Web Prod and iOS App.",
        prod_default=True,
        dev_default=True,
        app_prod_default=True,
        app_dev_default=True,
        env_var="FLAG_GOOGLE_SSO_AUTH",
    ),
    "lan_only_feeder_control": FeatureFlagDef(
        key="lan_only_feeder_control",
        label="Strict LAN-Only Feeder Remote Control",
        description="Restrict physical birdhouse remote commands strictly to paired devices on the current local Wi-Fi network.",
        prod_default=True,
        dev_default=True,
        app_prod_default=True,
        app_dev_default=True,
        env_var="FLAG_LAN_ONLY_FEEDER_CONTROL",
    ),
    "showcase_3d_model": FeatureFlagDef(
        key="showcase_3d_model",
        label="Interactive 3D Birdhouse & Bird Model",
        description="Enable the interactive 3D exploded assembly & perched bird viewer.",
        prod_default=True,
        dev_default=True,
        app_prod_default=True,
        app_dev_default=True,
        env_var="FLAG_SHOWCASE_3D_MODEL",
    ),
    "dev_ab_switcher": FeatureFlagDef(
        key="dev_ab_switcher",
        label="Live Dev A/B & Flag Switcher Bar",
        description="Show interactive A/B experiment and feature flag controls (Dev/Staging only).",
        prod_default=False,
        dev_default=True,
        app_prod_default=False,
        app_dev_default=True,
        env_var="FLAG_DEV_AB_SWITCHER",
    ),
    "sample_showcase_mode": FeatureFlagDef(
        key="sample_showcase_mode",
        label="Sample Birds Showcase & Guided Tour",
        description="Show sample birds and spotlight guided tour until the first real capture.",
        prod_default=True,
        dev_default=True,
        app_prod_default=True,
        app_dev_default=True,
        env_var="FLAG_SAMPLE_SHOWCASE_MODE",
    ),
    "dev_activity_forecast": FeatureFlagDef(
        key="dev_activity_forecast",
        label="Prime Birding Activity Forecast (Dev A/B)",
        description="Predicts peak backyard visiting windows & seed refill timing with A/B layout testing (Dev only).",
        prod_default=False,
        dev_default=True,
        app_prod_default=False,
        app_dev_default=True,
        env_var="FLAG_DEV_ACTIVITY_FORECAST",
    ),
    "dev_rarity_badges": FeatureFlagDef(
        key="dev_rarity_badges",
        label="Species Rarity & Discovery XP Badges (Dev A/B)",
        description="Shows regional rarity tiers and Discovery XP points on sightings & Life List (Dev only).",
        prod_default=False,
        dev_default=True,
        app_prod_default=False,
        app_dev_default=True,
        env_var="FLAG_DEV_RARITY_BADGES",
    ),
    "dev_species_compare": FeatureFlagDef(
        key="dev_species_compare",
        label="Look-Alike Species Comparison Helper (Dev A/B)",
        description="Side-by-side look-alike comparison & field-mark checklist inside sighting details (Dev only).",
        prod_default=False,
        dev_default=True,
        app_prod_default=False,
        app_dev_default=True,
        env_var="FLAG_DEV_SPECIES_COMPARE",
    ),
    "dev_cad_blueprint": FeatureFlagDef(
        key="dev_cad_blueprint",
        label="3D Assembly Blueprint & Cutaway Mode (Dev A/B)",
        description="Adds CAD Engineering Blueprint drafting style, dimension callouts, and cutaway inspection to the 3D viewer.",
        prod_default=False,
        dev_default=True,
        app_prod_default=False,
        app_dev_default=True,
        env_var="FLAG_DEV_CAD_BLUEPRINT",
    ),
    "control_center_scanner": FeatureFlagDef(
        key="control_center_scanner",
        label="Control Center & Siri Audio Scanner Shortcut",
        description="Always-on iOS Control Center widget, Lock Screen shortcut, and Siri App Intent launching the Bird Song Scanner.",
        prod_default=True,
        dev_default=True,
        app_prod_default=True,
        app_dev_default=True,
        env_var="FLAG_CONTROL_CENTER_SCANNER",
    ),
    "dev_biome_themes": FeatureFlagDef(
        key="dev_biome_themes",
        label="Seasonal & NC/MN/Biome Location Themes (Dev A/B)",
        description="Adapts Day/Night palettes by Season and Location (NC Blue Ridge, MN Northwoods, ≤10 mi Ocean/Superior, Swamps/Sax-Zim Bog, AZ Desert, National Parks).",
        prod_default=False,
        dev_default=True,
        app_prod_default=False,
        app_dev_default=True,
        env_var="FLAG_DEV_BIOME_THEMES",
    ),
    "dev_watch_styles": FeatureFlagDef(
        key="dev_watch_styles",
        label="Apple Watch Upgradeable Styles & Biome Sync (Dev A/B)",
        description="Enables modular Watch Style switcher (Sanctuary / Field Compass / Trail Instrument) and A/B default testing.",
        prod_default=False,
        dev_default=True,
        app_prod_default=False,
        app_dev_default=True,
        env_var="FLAG_DEV_WATCH_STYLES",
    ),
    "dev_bird_schedules": FeatureFlagDef(
        key="dev_bird_schedules",
        label="Regional Bird Schedules & 3% Wake/Sleep Alerts (Dev A/B)",
        description="Shows birds expected in the active biome right now and schedules optional alerts 3% into each bird's wake & sleep windows.",
        prod_default=False,
        dev_default=True,
        app_prod_default=False,
        app_dev_default=True,
        env_var="FLAG_DEV_BIRD_SCHEDULES",
    ),
}

# In-memory dev runtime overrides (only active when APP_ENV == "dev")
_DEV_RUNTIME_OVERRIDES: Dict[str, bool] = {}


def _parse_bool(raw: str) -> bool:
    return raw.strip().lower() in ("1", "true", "yes", "on")


def get_flag(key: str, surface: str = "web") -> bool:
    defn = FLAG_DEFINITIONS.get(key)
    if not defn:
        return False
    is_dev = APP_ENV == "dev"
    if is_dev and key in _DEV_RUNTIME_OVERRIDES:
        return _DEV_RUNTIME_OVERRIDES[key]
    env_val = os.getenv(defn.env_var, "").strip()
    if env_val != "":
        return _parse_bool(env_val)
    if surface == "app":
        return defn.app_dev_default if is_dev else defn.app_prod_default
    return defn.dev_default if is_dev else defn.prod_default


def set_dev_override(key: str, enabled: bool) -> bool:
    if APP_ENV != "dev" or key not in FLAG_DEFINITIONS:
        return False
    _DEV_RUNTIME_OVERRIDES[key] = bool(enabled)
    return True


def get_all_flags_payload(surface: str = "web") -> dict:
    flags = {k: get_flag(k, surface=surface) for k in FLAG_DEFINITIONS}
    definitions = {
        k: {
            "label": d.label,
            "description": d.description,
            "prod_default": d.prod_default,
            "dev_default": d.dev_default,
            "app_prod_default": d.app_prod_default,
            "app_dev_default": d.app_dev_default,
            "env_var": d.env_var,
            "enabled": flags[k],
        }
        for k, d in FLAG_DEFINITIONS.items()
    }
    return {
        "env": APP_ENV,
        "is_prod": APP_ENV != "dev",
        "is_dev": APP_ENV == "dev",
        "surface": surface,
        "flags": flags,
        "definitions": definitions,
    }
