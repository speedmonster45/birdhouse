from __future__ import annotations

import hmac
import ipaddress
import json
import os
import time
import uuid
from datetime import datetime
from pathlib import Path
from typing import Optional

import httpx
from dotenv import load_dotenv
from fastapi import Cookie, FastAPI, Header, HTTPException, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, HTMLResponse, PlainTextResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

# Load .env BEFORE importing internal app modules that read env vars at import time
load_dotenv()

from app.auth import (
    ALLOWED_REDIRECT_SCHEMES,
    SESSION_COOKIE_NAME,
    SESSION_TTL_SEC,
    build_apple_web_authorize_url,
    build_google_authorize_url,
    complete_google_oauth_callback,
    consume_apple_oauth_state,
    extract_session_token,
    get_current_user,
    get_google_client_id,
    init_auth_tables,
    is_apple_web_sso_configured,
    is_google_sso_configured,
    login_with_email,
    revoke_session,
    signup_with_email,
    verify_apple_identity_token,
    verify_google_id_token,
)
from app.classifier import (
    AUTO_PASS_CONFIDENCE,
    GoogleBirdClassifier,
    analyze_bird_audio_with_llm,
    analyze_with_llm,
    evaluate_bird_decision,
    hamming_distance_hex,
)
from app.db import AUDIO_DIR, IMG_DIR, OTA_DIR, THUMB_DIR, get_conn, init_db, is_postgres_enabled
from app.experiments import (
    APP_ENV,
    EXPERIMENTS,
    assign_variants,
    get_ab_summary,
    get_visitor_stats,
    init_ab_tables,
    record_ab_event,
    track_visitor,
)
from app.feature_flags import get_all_flags_payload, get_flag, set_dev_override
from app.push import is_apns_configured, send_apns_push

API_KEY = os.getenv("FEEDER_API_KEY", "dev-feeder-key")
PUBLIC_BASE_URL = os.getenv("PUBLIC_BASE_URL", "").rstrip("/")
DEFAULT_MIN_CONFIDENCE = float(os.getenv("MIN_BIRD_CONFIDENCE", "0.85"))
COOLDOWN_SEC = int(os.getenv("NOTIFY_COOLDOWN_SEC", "180"))
DHASH_MAX_HAMMING = int(os.getenv("DHASH_MAX_HAMMING", "8"))
OTA_TARGET_VERSION = os.getenv("OTA_TARGET_VERSION", "").strip()
MAX_UPLOAD_BYTES = 10 * 1024 * 1024  # 10 MB hard cap on photo/audio uploads
TRUSTED_PROXY_IPS = {
    ip.strip() for ip in os.getenv("TRUSTED_PROXY_IPS", "").split(",") if ip.strip()
}

STATIC_DIR = Path(__file__).parent / "static"
STATIC_DIR.mkdir(parents=True, exist_ok=True)
(STATIC_DIR / "samples").mkdir(parents=True, exist_ok=True)

init_db()
init_ab_tables()
init_auth_tables()
classifier = GoogleBirdClassifier()

app = FastAPI(title="AvianLens S3 Smart Bird Feeder API", version="1.1.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)
app.mount("/images", StaticFiles(directory=str(IMG_DIR)), name="images")
app.mount("/thumbs", StaticFiles(directory=str(THUMB_DIR)), name="thumbs")
app.mount("/audio", StaticFiles(directory=str(AUDIO_DIR)), name="audio")
app.mount("/static", StaticFiles(directory=str(STATIC_DIR)), name="static")

ALLOW_WAN_REMOTE_CONTROL = os.getenv("ALLOW_WAN_REMOTE_CONTROL", "false").lower() == "true"


def _check_api_key(x_api_key: str) -> None:
    if not x_api_key or not hmac.compare_digest(x_api_key, API_KEY):
        raise HTTPException(status_code=401, detail="Invalid API key")


def _require_auth_or_api_key(request: Request, x_api_key: str = "") -> Optional[dict]:
    """Requires either an authenticated user session (Bearer/cookie) OR a valid X-Api-Key."""
    user = get_current_user(request)
    if user:
        return user
    if x_api_key and hmac.compare_digest(x_api_key, API_KEY):
        return None
    raise HTTPException(
        status_code=401,
        detail="Authentication (Bearer token/session) or valid X-Api-Key required.",
    )


async def _read_bounded_body(request: Request, max_bytes: int = MAX_UPLOAD_BYTES) -> bytes:
    content_length = request.headers.get("content-length")
    if content_length:
        try:
            if int(content_length) > max_bytes:
                raise HTTPException(
                    status_code=413,
                    detail=f"Payload exceeds {max_bytes // (1024 * 1024)} MB maximum upload size.",
                )
        except ValueError:
            pass
    body = await request.body()
    if len(body) > max_bytes:
        raise HTTPException(
            status_code=413,
            detail=f"Payload exceeds {max_bytes // (1024 * 1024)} MB maximum upload size.",
        )
    return body


def _is_valid_image_bytes(data: bytes, require_jpeg: bool = False) -> bool:
    if len(data) < 12:
        return False
    if data.startswith(b"\xff\xd8\xff"):
        return True
    if require_jpeg:
        return False
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return True
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return True
    return False


def _is_valid_audio_bytes(data: bytes) -> bool:
    if len(data) < 12:
        return False
    if data[4:8] == b"ftyp":  # M4A / MP4 / AAC ISO BMFF
        return True
    if data[:4] == b"RIFF" and data[8:12] == b"WAVE":  # WAV
        return True
    if data[:3] == b"ID3" or (data[0] == 0xFF and (data[1] & 0xE0) == 0xE0):  # MP3 / ADTS AAC
        return True
    if data[:4] in (b"OggS", b"fLaC", b"caff"):  # OGG / FLAC / Apple CAF
        return True
    return False


_LOCAL_IPV4_NETS = (
    ipaddress.ip_network("10.0.0.0/8"),
    ipaddress.ip_network("172.16.0.0/12"),
    ipaddress.ip_network("192.168.0.0/16"),
    ipaddress.ip_network("127.0.0.0/8"),
    ipaddress.ip_network("169.254.0.0/16"),
)
_LOCAL_IPV6_NETS = (
    ipaddress.ip_network("::1/128"),
    ipaddress.ip_network("fc00::/7"),
    ipaddress.ip_network("fe80::/10"),
)


def _is_local_ip(host: str) -> bool:
    if not host:
        return False
    if host in ("testclient", "localhost"):
        return True
    try:
        ip = ipaddress.ip_address(host)
        if isinstance(ip, ipaddress.IPv6Address) and ip.ipv4_mapped is not None:
            ip = ip.ipv4_mapped
        if isinstance(ip, ipaddress.IPv4Address):
            return any(ip in net for net in _LOCAL_IPV4_NETS)
        return any(ip in net for net in _LOCAL_IPV6_NETS)
    except ValueError:
        return host.endswith(".local")


def _assert_local_network_client(
    request: Request,
    x_api_key: str = "",
    require_api_key: bool = True,
) -> None:
    """Restricts feeder remote-control operations strictly to authorized clients on this local Wi-Fi/LAN.
    Requires valid X-Api-Key (when require_api_key=True) and never blindly trusts spoofable leftmost X-Forwarded-For."""
    if require_api_key or x_api_key:
        _check_api_key(x_api_key)
    if ALLOW_WAN_REMOTE_CONTROL:
        return

    direct_host = request.client.host if request.client else ""
    xff_raw = request.headers.get("x-forwarded-for") or ""
    xff_hops = [h.strip() for h in xff_raw.split(",") if h.strip()]

    if direct_host in TRUSTED_PROXY_IPS and xff_hops:
        effective_host = xff_hops[-1]
    elif xff_hops:
        # Reject if the direct peer is not local OR if the rightmost proxy-appended IP is WAN.
        if not _is_local_ip(direct_host):
            raise HTTPException(
                status_code=403,
                detail="Remote feeder control is restricted strictly to devices on the same local Wi-Fi network.",
            )
        effective_host = xff_hops[-1]
    else:
        effective_host = direct_host

    if _is_local_ip(effective_host):
        return
    raise HTTPException(
        status_code=403,
        detail="Remote feeder control is restricted strictly to devices on the same local Wi-Fi network.",
    )


def _get_device_min_confidence(device_id: str) -> float:
    with get_conn() as conn:
        row = conn.execute(
            "SELECT min_confidence FROM feeder_status WHERE device_id=?", (device_id,)
        ).fetchone()
    if row and row["min_confidence"] is not None:
        return float(row["min_confidence"])
    return DEFAULT_MIN_CONFIDENCE


def _latest_frame_path(device_id: str) -> Path:
    import re

    safe = re.sub(r"[^A-Za-z0-9._-]", "_", (device_id or "feeder-01").strip())[:64] or "feeder-01"
    return IMG_DIR / f"latest_{safe}.jpg"


def _save_latest_feeder_frame(device_id: str, img_bytes: bytes) -> None:
    try:
        _latest_frame_path(device_id).write_bytes(img_bytes)
        (IMG_DIR / "latest_any.jpg").write_bytes(img_bytes)
    except Exception:
        pass


def _increment_rejected(device_id: str) -> None:
    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO feeder_status(device_id, rejected_count)
            VALUES (?, 1)
            ON CONFLICT(device_id) DO UPDATE SET rejected_count = COALESCE(rejected_count, 0) + 1
            """,
            (device_id,),
        )


def _resolve_ota_url(current_fw: str, base_url: str, battery_mv: int = 4100) -> Optional[str]:
    # Safety Guard #1: Never flash OTA when battery is low (< 3800 mV) unless USB/unpopulated divider (<= 1000 mV)
    if battery_mv > 1000 and battery_mv < 3800:
        return None
    target_ver = OTA_TARGET_VERSION
    manifest_file = OTA_DIR / "manifest.json"
    if not target_ver and manifest_file.exists():
        try:
            m = json.loads(manifest_file.read_text(encoding="utf-8"))
            target_ver = str(m.get("version", "")).strip()
        except Exception:
            target_ver = ""
    if not target_ver:
        return None
    cur_norm = (current_fw or "").strip()
    variant = "prod"
    cur_ver = cur_norm
    for suffix, mapped in (
        ("-xmas", "xmas"),
        ("-dev", "dev"),
        ("-vl53l0x", "vl53l0x"),
        ("-vl53l1x", "prod"),
        ("-prod", "prod"),
    ):
        if cur_norm.endswith(suffix):
            variant = mapped
            cur_ver = cur_norm[: -len(suffix)]
            break
    if cur_ver == target_ver:
        return None

    # Strict variant isolation: Dev feeders ONLY pull -dev binaries; Prod feeders ONLY pull -prod/-vl53l1x!
    if variant == "xmas":
        candidates = [OTA_DIR / f"avianlens-{target_ver}-xmas.bin"]
    elif variant == "dev":
        candidates = [OTA_DIR / f"avianlens-{target_ver}-dev.bin"]
    elif variant == "vl53l0x":
        candidates = [OTA_DIR / f"avianlens-{target_ver}-vl53l0x.bin"]
    else:
        candidates = [
            OTA_DIR / f"avianlens-{target_ver}-prod.bin",
            OTA_DIR / f"avianlens-{target_ver}-vl53l1x.bin",
            OTA_DIR / f"{target_ver}.bin",
        ]
    for f in candidates:
        if f.exists():
            return f"{base_url}/api/v1/ota/{f.name}"
    return None


async def send_bird_push(
    species: str,
    confidence: float,
    field_note: str,
    sighting_id: str,
    base_url: str,
    user_id: Optional[str] = None,
    thumb_url: Optional[str] = None,
    include_anonymous: bool = True,
) -> bool:
    now_hour = time.localtime().tm_hour
    with get_conn() as conn:
        if user_id:
            if include_anonymous:
                tokens = conn.execute(
                    "SELECT token, platform, quiet_start_hour, quiet_end_hour, token_type, apns_env FROM push_tokens WHERE user_id=? OR user_id=''",
                    (user_id,),
                ).fetchall()
            else:
                tokens = conn.execute(
                    "SELECT token, platform, quiet_start_hour, quiet_end_hour, token_type, apns_env FROM push_tokens WHERE user_id=?",
                    (user_id,),
                ).fetchall()
        else:
            tokens = conn.execute(
                "SELECT token, platform, quiet_start_hour, quiet_end_hour, token_type, apns_env FROM push_tokens"
            ).fetchall()

    resolved_thumb_url = thumb_url or f"{base_url}/thumbs/{sighting_id}.jpg"
    title = f"Bird Spotted: {species}"
    body = f"{int(confidence * 100)}% match • {field_note}"
    expo_messages = []
    any_sent = False

    for row in tokens:
        q_start, q_end = row["quiet_start_hour"], row["quiet_end_hour"]
        in_quiet = (
            (now_hour >= q_start or now_hour < q_end)
            if q_start > q_end
            else (q_start <= now_hour < q_end)
        )
        if in_quiet:
            continue

        token_type = (row["token_type"] or "expo").lower()
        if token_type == "apns":
            ok, _ = await send_apns_push(
                device_token=row["token"],
                title=title,
                body=body,
                apns_env=row["apns_env"] or "production",
                custom_data={
                    "type": "bird_sighting",
                    "sighting_id": sighting_id,
                    "species": species,
                    "image_url": resolved_thumb_url,
                },
            )
            if ok:
                any_sent = True
        else:
            expo_messages.append(
                {
                    "to": row["token"],
                    "sound": "default",
                    "priority": "high",
                    "mutableContent": True,
                    "title": title,
                    "body": body,
                    "richContent": {"image": resolved_thumb_url},
                    "data": {
                        "type": "bird_sighting",
                        "sighting_id": sighting_id,
                        "species": species,
                        "image_url": resolved_thumb_url,
                    },
                }
            )

    if expo_messages:
        try:
            async with httpx.AsyncClient(timeout=8.0) as client:
                resp = await client.post("https://exp.host/--/api/v2/push/send", json=expo_messages)
                if resp.status_code == 200:
                    any_sent = True
        except Exception:
            pass

    return any_sent


# ============================================================================
# WEB APP FRONTEND & HEALTH
# ============================================================================
@app.get("/", response_class=HTMLResponse)
def web_app_dashboard():
    index_file = STATIC_DIR / "index.html"
    if not index_file.exists():
        return HTMLResponse("<h1>AvianLens S3 UI building...</h1>")
    return HTMLResponse(index_file.read_text(encoding="utf-8"))


@app.get("/privacy", response_class=HTMLResponse)
def privacy_policy_page():
    return HTMLResponse(
        """<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>Privacy Policy &amp; GDPR — AvianLens S3</title>
  <meta name="description" content="AvianLens S3 Privacy Policy covering GDPR, CCPA/CPRA, SEM/cookie transparency, security architecture, and your data rights.">
  <style>
    body{font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;max-width:780px;margin:0 auto;padding:32px 20px;line-height:1.68;color:#16302B;background:#F6F4EE}
    h1,h2{font-family:Georgia,serif;color:#102A25}
    .card{background:#fff;border:1px solid #E4DFD3;border-radius:16px;padding:24px;margin-top:16px}
    a{color:#D14D2F;font-weight:600}
    .pill{display:inline-block;background:#E4F3EC;color:#166045;padding:3px 10px;border-radius:999px;font-size:12px;font-weight:700;margin-right:6px}
  </style>
</head>
<body>
  <h1>AvianLens S3 — Privacy Policy &amp; GDPR Notice</h1>
  <p><span class="pill">GDPR Compliant</span><span class="pill">CCPA / CPRA</span><span class="pill">Zero Ad Tracking</span></p>
  <p><strong>Effective Date:</strong> December 16, 2026 · <strong>Data Controller:</strong> Nathan Gillespie (AvianLens S3)</p>
  <div class="card">
    <h2>1. Data We Collect &amp; Lawful Basis (GDPR Art. 6)</h2>
    <ul>
      <li><strong>Optional Account Info (Contract / Consent):</strong> If you sign in with Apple, Google, or Email, we store your email address, display name, and provider ID solely to sync your Bird Life List and preferences across devices. You can also explore the app locally without creating an account.</li>
      <li><strong>Bird Photos &amp; Audio Recordings (Contract / Consent):</strong> Bird photos and wild song recordings captured on iPhone or Apple Watch are processed strictly to identify species and maintain your personal Life List. Photos are <em>never</em> published to our marketing gallery or social channels without your explicit opt-in consent.</li>
      <li><strong>Coarse Location (Consent — Optional):</strong> Used on-device to tag sightings and optionally select regional/seasonal biome themes (e.g., woods, coast, wetlands, desert). Location coordinates are never sold or shared with third-party data brokers.</li>
      <li><strong>Local Network &amp; Bluetooth LE (Legitimate Interest / User Action):</strong> Used exclusively to pair and control <em>your own</em> authorized AvianLens bird feeder on your local Wi-Fi network. Remote hardware controls are cryptographically and network-restricted to private LAN addresses.</li>
      <li><strong>Push Notifications (Consent — Optional):</strong> If enabled, your Apple Push Notification service (APNs) token is stored solely to deliver bird arrival and optional bird schedule alerts.</li>
    </ul>
    <h2>2. Cookies, Analytics &amp; Search Engine Marketing (SEM)</h2>
    <p>AvianLens S3 does <strong>not</strong> sell personal data, does <strong>not</strong> serve third-party behavioral advertising, and does <strong>not</strong> use cross-app tracking (no IDFA). Our web app uses strictly necessary session cookies for sign-in and optional first-party preference storage (theme and consent choice). On our <a href="/marketing">Marketing Page</a>, any optional SEM/analytics cookies require explicit opt-in consent via the cookie banner.</p>
    <h2>3. Security Architecture</h2>
    <p>All cloud traffic is encrypted via HTTPS/TLS. Authentication tokens are stored in iOS Keychain / HttpOnly cookies. Passwords are salted and hashed using PBKDF2-SHA256. Physical smart bird feeder controls are isolated strictly to your local Wi-Fi network.</p>
    <h2>4. Your Rights Under GDPR (EU/UK) &amp; CCPA/CPRA</h2>
    <ul>
      <li><strong>Access &amp; Portability (GDPR Art. 15 &amp; 20):</strong> Export your synced account data and Life List as JSON directly inside the iOS app (<em>Feeder &amp; Settings → Privacy, Security &amp; Legal → Export My Data</em>) or via <code>GET /api/v1/user/export</code>.</li>
      <li><strong>Rectification (GDPR Art. 16):</strong> Edit species identifications, notes, and preferences at any time.</li>
      <li><strong>Erasure / Right to Be Forgotten (GDPR Art. 17):</strong> Permanently delete your account, push tokens, preferences, and synced Life List in one tap inside the iOS app (<em>Privacy, Security &amp; Legal → Delete Account</em>) or via <code>DELETE /api/v1/user/account</code>.</li>
      <li><strong>Withdraw Consent &amp; Opt-Out:</strong> Revoke Camera, Microphone, Location, or Notification permissions at any time in iOS Settings.</li>
    </ul>
    <h2>5. Children's Privacy</h2>
    <p>AvianLens S3 is rated 4+ and designed for nature enthusiasts of all ages. We do not knowingly collect personal account data from children under 13 (or 16 in the EEA) without verifiable parental consent.</p>
  </div>
  <p style="margin-top:20px"><a href="/marketing">Marketing Home</a> · <a href="/terms">Terms &amp; Disclaimers</a> · <a href="/support">Support</a> · <a href="/">Web Dashboard</a></p>
</body>
</html>"""
    )


@app.get("/terms", response_class=HTMLResponse)
def terms_page():
    return HTMLResponse(
        """<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>Terms of Use &amp; Legal Disclaimers — AvianLens S3</title>
  <style>
    body{font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;max-width:780px;margin:0 auto;padding:32px 20px;line-height:1.68;color:#16302B;background:#F6F4EE}
    h1,h2{font-family:Georgia,serif;color:#102A25}
    .card{background:#fff;border:1px solid #E4DFD3;border-radius:16px;padding:24px;margin-top:16px}
    a{color:#D14D2F;font-weight:600}
  </style>
</head>
<body>
  <h1>AvianLens S3 — Terms of Use &amp; Legal Disclaimers</h1>
  <p><strong>Effective Date:</strong> December 16, 2026 · <strong>Developer:</strong> Nathan Gillespie</p>
  <div class="card">
    <h2>1. AI Identification Disclaimer</h2>
    <p>Species identifications generated from photos or audio recordings use automated machine-learning and acoustic matching models for educational and recreational birdwatching. Results are probabilistic estimates and may occasionally misidentify species; always verify rare sightings with regional field guides.</p>
    <h2>2. Wildlife &amp; Environmental Safety</h2>
    <p>Please observe wild birds respectfully from a safe distance, keep feeders clean to prevent avian disease, and comply with local park and wildlife regulations. Do not use audio playback to harass nesting or endangered birds.</p>
    <h2>3. Optional DIY / 3D-Printed Hardware Disclaimer</h2>
    <p>If you build or operate an optional solar ESP32-S3 bird feeder using our open-source hardware designs, you are responsible for safe lithium-ion battery handling, weatherproof assembly, and compliance with local Wi-Fi/radio regulations. AvianLens S3 is provided "as is" without warranty of any kind.</p>
    <h2>4. User Content &amp; Community Showcase License</h2>
    <p>You retain 100% ownership of your bird photos and audio recordings. Only if you explicitly opt in to share a photo with the AvianLens Community Showcase or social channels do you grant us a non-exclusive, revocable license to display that photo.</p>
  </div>
  <p style="margin-top:20px"><a href="/marketing">Marketing Home</a> · <a href="/privacy">Privacy &amp; GDPR</a> · <a href="/support">Support</a></p>
</body>
</html>"""
    )


@app.get("/marketing", response_class=HTMLResponse)
def marketing_landing_page():
    return HTMLResponse(
        """<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>AvianLens S3 — Smart Bird Feeder, Photo &amp; Bird Song ID for iPhone &amp; Apple Watch</title>
  <meta name="description" content="Identify backyard and trail birds by photo or song on iPhone &amp; Apple Watch. Instant Control Center audio scanner, seasonal biomes, 3D smart solar feeder, and privacy-first local Wi-Fi control.">
  <meta name="robots" content="index,follow">
  <link rel="canonical" href="https://avianlens-prod.onrender.com/marketing">
  <meta property="og:type" content="website">
  <meta property="og:title" content="AvianLens S3 — Smart Backyard Bird Sanctuary">
  <meta property="og:description" content="Identify birds by photo or song anywhere, launch live audio scanning from Control Center or Apple Watch, and connect your solar smart feeder privately on home Wi-Fi.">
  <meta property="og:url" content="https://avianlens-prod.onrender.com/marketing">
  <meta property="og:image" content="https://avianlens-prod.onrender.com/static/samples/cardinal.jpg">
  <meta name="twitter:card" content="summary_large_image">
  <script type="application/ld+json">
  {
    "@context": "https://schema.org",
    "@type": "SoftwareApplication",
    "name": "AvianLens S3",
    "operatingSystem": "iOS, watchOS",
    "applicationCategory": "ReferenceApplication",
    "description": "Smart backyard bird sanctuary app with photo & bird song ID, Control Center audio scanner, Apple Watch companion, and local Wi-Fi solar feeder integration.",
    "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"}
  }
  </script>
  <style>
    :root{--bg:#F6F4EE;--ink:#16302B;--soft:#4F6660;--brand:#1A433B;--deep:#102A25;--accent:#D14D2F;--border:#E4DFD3}
    *{box-sizing:border-box}
    body{margin:0;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;background:var(--bg);color:var(--ink);line-height:1.6}
    .hero{background:linear-gradient(135deg,var(--deep),var(--brand));color:#F7F5F0;padding:56px 20px 64px;text-align:center}
    .hero h1{font-family:Georgia,serif;font-size:clamp(32px,5vw,52px);margin:12px auto 14px;max-width:760px;line-height:1.12}
    .hero p{max-width:620px;margin:0 auto 26px;color:#CFE2DC;font-size:17px}
    .badge{display:inline-block;background:rgba(255,255,255,.14);color:#9BE8C5;padding:5px 13px;border-radius:999px;font-size:12px;font-weight:800;letter-spacing:.04em;text-transform:uppercase}
    .cta-row{display:flex;gap:12px;justify-content:center;flex-wrap:wrap}
    .btn{display:inline-block;padding:13px 22px;border-radius:12px;font-weight:800;text-decoration:none;font-size:15px}
    .btn-primary{background:var(--accent);color:#fff}
    .btn-ghost{background:rgba(255,255,255,.14);color:#fff;border:1px solid rgba(255,255,255,.24)}
    .wrap{max-width:1040px;margin:0 auto;padding:42px 20px}
    .grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:16px}
    .card{background:#fff;border:1px solid var(--border);border-radius:16px;padding:20px}
    .card h3{font-family:Georgia,serif;margin:0 0 6px;font-size:19px}
    .card p{margin:0;color:var(--soft);font-size:14px}
    .gallery{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:14px;margin-top:16px}
    .shot{background:#fff;border:1px solid var(--border);border-radius:14px;overflow:hidden}
    .shot img{width:100%;height:180px;object-fit:cover;display:block}
    .shot-meta{padding:11px 13px}
    .shot-meta strong{display:block;font-family:Georgia,serif;font-size:15px}
    .shot-meta span{font-size:12px;color:var(--soft)}
    footer{border-top:1px solid var(--border);padding:26px 20px;text-align:center;color:var(--soft);font-size:13px}
    footer a{color:var(--accent);font-weight:600;text-decoration:none;margin:0 8px}
    .consent{position:fixed;bottom:14px;left:14px;right:14px;max-width:680px;margin:0 auto;background:#102A25;color:#F2EFE9;padding:14px 16px;border-radius:14px;display:flex;gap:12px;align-items:center;justify-content:space-between;flex-wrap:wrap;box-shadow:0 12px 32px rgba(0,0,0,.35);z-index:50;font-size:12.5px}
    .consent button{border:0;border-radius:9px;padding:7px 12px;font-weight:800;cursor:pointer;font-size:12px}
  </style>
</head>
<body>
  <section class="hero">
    <span class="badge">iPhone · Apple Watch · Control Center · Privacy-First</span>
    <h1>Meet Every Bird in Your Backyard &amp; on the Trail</h1>
    <p>AvianLens S3 pairs instant photo &amp; bird-song identification with a 1-tap Control Center audio scanner, Apple Watch wrist catcher, seasonal biome themes, and an optional solar 3D-printed smart feeder.</p>
    <div class="cta-row">
      <a class="btn btn-primary" href="/support">Join TestFlight Beta</a>
      <a class="btn btn-ghost" href="/">Open Web Sanctuary</a>
    </div>
  </section>

  <main class="wrap">
    <h2 style="font-family:Georgia,serif;font-size:28px;margin:0 0 16px">Built for Birders, Designed for Privacy</h2>
    <div class="grid">
      <div class="card"><h3>📷 Photo &amp; Song ID</h3><p>Snap birds with your iPhone camera or record songs offline with a 32-band acoustic spectrogram and 964-species catalog.</p></div>
      <div class="card"><h3>⌚️ Apple Watch + Control Center</h3><p>Launch audio scanning straight from Control Center or your Watch face and sync clips automatically to your Life List.</p></div>
      <div class="card"><h3>🗓️ Bird Schedules &amp; 3% Alerts</h3><p>See which regional birds are active right now and opt into alerts fired 3% into each species' wake and roost windows.</p></div>
      <div class="card"><h3>🔒 Local-Only Smart Feeder</h3><p>Optional solar ESP32-S3 feeder stays strictly isolated to your home Wi-Fi — zero third-party ad tracking, full GDPR export &amp; deletion.</p></div>
    </div>

    <h2 style="font-family:Georgia,serif;font-size:28px;margin:40px 0 6px">Featured Sanctuary Sightings</h2>
    <p style="color:var(--soft);margin:0 0 12px">Edge-cached, opt-in community &amp; showcase highlights (auto-throttled so the server stays fast at any scale).</p>
    <div id="mkt-gallery" class="gallery"></div>
  </main>

  <footer>
    © 2026 Nathan Gillespie · AvianLens S3
    <div style="margin-top:8px">
      <a href="/privacy">Privacy Policy &amp; GDPR</a>
      <a href="/terms">Terms &amp; Legal</a>
      <a href="/support">Support</a>
      <a href="/">Dashboard</a>
    </div>
  </footer>

  <div id="gdpr-consent" class="consent" style="display:none">
    <span>🍪 We use strictly necessary cookies and zero ad tracking. Allow optional first-party analytics to help improve AvianLens S3?</span>
    <div style="display:flex;gap:8px">
      <button onclick="setConsent('essential')" style="background:#253D38;color:#fff">Essential Only</button>
      <button onclick="setConsent('all')" style="background:#D14D2F;color:#fff">Accept Optional</button>
    </div>
  </div>

  <script>
    if (!localStorage.getItem('avianlens_cookie_consent_v1')) {
      document.getElementById('gdpr-consent').style.display = 'flex';
    }
    function setConsent(val) {
      localStorage.setItem('avianlens_cookie_consent_v1', val);
      document.getElementById('gdpr-consent').style.display = 'none';
    }
    fetch('/api/v1/showcase/gallery').then(r => r.json()).then(data => {
      const el = document.getElementById('mkt-gallery');
      el.innerHTML = (data.items || []).map(item => `
        <article class="shot">
          <img src="${item.image_url}" alt="${item.species}" loading="lazy">
          <div class="shot-meta">
            <strong>${item.species}</strong>
            <span>${item.caption}</span>
          </div>
        </article>`).join('');
    }).catch(() => {});
  </script>
</body>
</html>"""
    )


@app.get("/api/v1/showcase/gallery")
def showcase_gallery(response: Response):
    """Cached, low-load public showcase feed for /marketing (and future Instagram webhook).
    Never exposes private user photos unless explicitly curated/opted in; capped & CDN-cacheable."""
    response.headers["Cache-Control"] = "public, max-age=300, stale-while-revalidate=600"
    items = [
        {
            "id": "showcase-cardinal",
            "species": "Northern Cardinal",
            "image_url": "/static/samples/cardinal.jpg",
            "caption": "Morning sunrise visit · 94% match · 220 mm sharp focus",
        },
        {
            "id": "showcase-chickadee",
            "species": "Black-capped Chickadee",
            "image_url": "/static/samples/chickadee.jpg",
            "caption": "Sunflower seed caching · 91% match · Backyard Sanctuary",
        },
        {
            "id": "showcase-goldfinch",
            "species": "American Goldfinch",
            "image_url": "/static/samples/goldfinch.jpg",
            "caption": "Warm golden-hour perch · 89% match · Nyjer & sunflower",
        },
    ]
    return {"count": len(items), "cache_ttl_sec": 300, "items": items}


class InstagramCandidateRequest(BaseModel):
    sighting_id: str
    species: str
    image_url: str
    confidence: float = 0.0
    media_type: str = "photo"
    opt_in_consent: bool = False


def _normalize_species_key(species: str) -> str:
    return " ".join(species.strip().lower().split())


@app.get("/api/v1/showcase/instagram/species")
def list_instagram_featured_species():
    """Returns all bird species already queued or published on the Instagram feed."""
    with get_conn() as conn:
        rows = conn.execute(
            """
            SELECT species_key, display_species, sighting_id, image_url, confidence, status, ig_media_id, created_at, published_at
            FROM instagram_feed_species
            ORDER BY created_at DESC
            """
        ).fetchall()
    return {"count": len(rows), "species": [dict(r) for r in rows]}


@app.post("/api/v1/showcase/instagram/evaluate")
def evaluate_instagram_candidate(
    payload: InstagramCandidateRequest,
    request: Request,
    x_api_key: str = Header(default=""),
):
    """Discerns whether an uploaded sighting should be queued for the Instagram feed.
    Strictly enforces: (1) explicit user opt-in consent, (2) photo-only, (3) >=85% confidence,
    and (4) first-time species gate so no bird species is duplicated on the Instagram feed."""
    _require_auth_or_api_key(request, x_api_key)
    if not payload.opt_in_consent:
        return {"eligible": False, "status": "rejected_no_consent", "reason": "User opt-in consent is required."}
    if payload.media_type.lower() != "photo":
        return {"eligible": False, "status": "rejected_media_type", "reason": "Only photo sightings are eligible for Instagram."}
    if payload.confidence < 0.85:
        return {"eligible": False, "status": "rejected_low_confidence", "reason": "Confidence below 85% showcase gate."}

    species_key = _normalize_species_key(payload.species)
    if not species_key or species_key in {"unknown", "unknown bird", "squirrel", "not a bird"}:
        return {"eligible": False, "status": "rejected_species", "reason": "Invalid or non-bird species."}

    now_ts = int(time.time())
    with get_conn() as conn:
        existing = conn.execute(
            "SELECT display_species, sighting_id, status, created_at FROM instagram_feed_species WHERE species_key = ?",
            (species_key,),
        ).fetchone()
        if existing:
            return {
                "eligible": False,
                "status": "already_featured",
                "species": existing["display_species"],
                "first_sighting_id": existing["sighting_id"],
                "reason": f"'{existing['display_species']}' has already been featured on the Instagram feed.",
            }
        conn.execute(
            """
            INSERT INTO instagram_feed_species
                (species_key, display_species, sighting_id, image_url, confidence, status, created_at)
            VALUES (?, ?, ?, ?, ?, 'queued', ?)
            """,
            (species_key, payload.species.strip(), payload.sighting_id, payload.image_url, float(payload.confidence), now_ts),
        )
    return {
        "eligible": True,
        "status": "queued",
        "species": payload.species.strip(),
        "reason": f"First-ever '{payload.species.strip()}' sighting — queued for Instagram feed!",
    }


@app.get("/api/v1/system/shards")
def get_database_shard_status():
    """Reports active SQL engine & on-demand shard topology."""
    from .sharding import shard_router

    shard_router.reload_from_env()
    return shard_router.status_report()


@app.get("/support", response_class=HTMLResponse)
def support_page():
    return HTMLResponse(
        """<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>Support — AvianLens S3</title>
  <style>
    body{font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;max-width:760px;margin:0 auto;padding:32px 20px;line-height:1.65;color:#16302B;background:#F6F4EE}
    h1,h2{font-family:Georgia,serif;color:#102A25}
    .card{background:#fff;border:1px solid #E4DFD3;border-radius:16px;padding:24px;margin-top:16px}
    a{color:#D14D2F;font-weight:600}
  </style>
</head>
<body>
  <h1>AvianLens S3 — Support &amp; Help</h1>
  <div class="card">
    <h2>Getting Started</h2>
    <ul>
      <li><strong>No Hardware Required to Explore:</strong> Use your iPhone camera, photo library, or microphone (Bird Song Catcher) to identify birds anywhere and grow your Life List.</li>
      <li><strong>Control Center Shortcut:</strong> Swipe down to Control Center → tap <strong>+</strong> → Add <strong>Catch Bird Song</strong> for 1-tap audio scanning.</li>
      <li><strong>Apple Watch Companion:</strong> Record bird songs directly from your wrist and view your Life List complication on your Watch face.</li>
      <li><strong>Smart Bird Feeder Pairing:</strong> Connect your optional solar ESP32-S3 bird feeder over Bluetooth LE / local 2.4 GHz Wi-Fi in <em>Feeder &amp; Settings</em>.</li>
    </ul>
    <h2>Contact &amp; GDPR Data / Account Deletion</h2>
    <p>You can export or permanently delete your account directly inside the iOS app under <em>Feeder &amp; Settings → Privacy, Security &amp; Legal</em>, or reach us via <a href="https://github.com/speedmonster45/birdhouse/issues">GitHub Support</a>.</p>
  </div>
  <p style="margin-top:20px"><a href="/marketing">Marketing Home</a> · <a href="/privacy">Privacy Policy &amp; GDPR</a> · <a href="/terms">Terms &amp; Legal</a></p>
</body>
</html>"""
    )


@app.get("/health")
def health():
    return {
        "status": "ok",
        "version": "1.5.0",
        "env": APP_ENV,
        "database_engine": "postgresql" if is_postgres_enabled() else "sqlite",
        "min_confidence": DEFAULT_MIN_CONFIDENCE,
        "google_sso_configured": is_google_sso_configured(),
        "apple_sso_enabled": True,
        "apns_configured": is_apns_configured(),
        "flags": get_all_flags_payload("web")["flags"],
    }


# ============================================================================
# FEATURE FLAGS (PROD / DEV / APP SEGREGATED)
# ============================================================================
@app.get("/api/v1/flags")
def list_feature_flags(surface: str = "web"):
    safe_surface = "app" if surface.lower() == "app" else "web"
    return get_all_flags_payload(surface=safe_surface)


class FlagTogglePayload(BaseModel):
    key: str
    enabled: bool


@app.patch("/api/v1/flags")
def toggle_dev_feature_flag(body: FlagTogglePayload):
    if APP_ENV != "dev":
        raise HTTPException(
            status_code=403,
            detail="Runtime feature flag toggles are restricted to Dev/Staging environments.",
        )
    if not set_dev_override(body.key, body.enabled):
        raise HTTPException(status_code=404, detail=f"Unknown feature flag '{body.key}'.")
    return get_all_flags_payload(surface="web")


# ============================================================================
# CROSS-PLATFORM USER ACCOUNTS & GOOGLE SSO (WEB PROD + NATIVE IPHONE APP)
# ============================================================================
def _is_secure_cookie(request: Optional[Request] = None) -> bool:
    env = os.getenv("APP_ENV", APP_ENV).strip().lower()
    if env == "production":
        return True
    if request is not None:
        proto = (request.headers.get("x-forwarded-proto") or request.url.scheme or "").split(",")[0].strip().lower()
        if proto == "https":
            return True
        host = (request.url.hostname or "").lower()
        if env == "prod" and host and host not in ("localhost", "127.0.0.1", "testserver") and not host.endswith(".local"):
            return True
    return env == "prod" and request is None


def _set_session_cookie(response: Response, token: str, request: Optional[Request] = None) -> None:
    response.set_cookie(
        key=SESSION_COOKIE_NAME,
        value=token,
        max_age=SESSION_TTL_SEC,
        httponly=True,
        samesite="lax",
        secure=_is_secure_cookie(request),
    )


@app.get("/api/v1/auth/config")
def auth_config():
    providers = ["email", "apple"]
    if is_google_sso_configured():
        providers.append("google")
    return {
        "enabled": get_flag("google_sso_auth"),
        "google_enabled": is_google_sso_configured(),
        "google_client_id": get_google_client_id() if is_google_sso_configured() else "",
        "apple_enabled": True,
        "apple_web_enabled": is_apple_web_sso_configured(),
        "apns_enabled": is_apns_configured(),
        "database_engine": "postgresql" if is_postgres_enabled() else "sqlite",
        "providers": providers,
        "env": APP_ENV,
    }


class EmailSignupPayload(BaseModel):
    email: str
    password: str
    display_name: str = ""
    device_label: str = "web"


@app.post("/api/v1/auth/signup")
def auth_signup(body: EmailSignupPayload, request: Request, response: Response):
    user, token = signup_with_email(
        email=body.email,
        password=body.password,
        display_name=body.display_name,
        device_label=body.device_label,
    )
    _set_session_cookie(response, token, request)
    return {"status": "ok", "user": user, "token": token}


class EmailLoginPayload(BaseModel):
    email: str
    password: str
    device_label: str = "web"


@app.post("/api/v1/auth/login")
def auth_login(body: EmailLoginPayload, request: Request, response: Response):
    user, token = login_with_email(
        email=body.email,
        password=body.password,
        device_label=body.device_label,
    )
    _set_session_cookie(response, token, request)
    return {"status": "ok", "user": user, "token": token}


@app.post("/api/v1/auth/logout")
def auth_logout(request: Request, response: Response):
    revoke_session(extract_session_token(request))
    response.delete_cookie(
        SESSION_COOKIE_NAME,
        httponly=True,
        samesite="lax",
        secure=_is_secure_cookie(request),
    )
    return {"status": "logged_out"}


@app.get("/api/v1/auth/me")
def auth_me(request: Request):
    user = get_current_user(request)
    if not user:
        return {"authenticated": False, "user": None}
    return {"authenticated": True, "user": user}


@app.get("/api/v1/auth/google/start")
def auth_google_start(request: Request, platform: str = "web", redirect_scheme: str = "avianlens"):
    url = build_google_authorize_url(request, platform=platform, redirect_scheme=redirect_scheme)
    return RedirectResponse(url=url, status_code=302)


@app.get("/api/v1/auth/google/callback")
async def auth_google_callback(request: Request, code: str = "", state: str = "", error: str = ""):
    if error:
        raise HTTPException(status_code=400, detail=f"Google sign-in cancelled: {error}")
    if not code or not state:
        raise HTTPException(status_code=400, detail="Missing OAuth code or state.")

    user, token, meta = await complete_google_oauth_callback(code=code, state=state)
    if meta.get("platform") == "ios":
        scheme = (meta.get("redirect_scheme") or "avianlens").strip().lower()
        if scheme not in ALLOWED_REDIRECT_SCHEMES:
            raise HTTPException(status_code=400, detail="Invalid redirect_scheme.")
        return RedirectResponse(url=f"{scheme}://auth/callback?token={token}", status_code=302)

    resp = RedirectResponse(url="/?auth=google_ok", status_code=302)
    _set_session_cookie(resp, token, request)
    return resp


class GoogleIdTokenPayload(BaseModel):
    id_token: str
    device_label: str = "ios_google_sso"


@app.post("/api/v1/auth/google/id-token")
async def auth_google_id_token(body: GoogleIdTokenPayload, request: Request, response: Response):
    user, token = await verify_google_id_token(body.id_token, device_label=body.device_label)
    _set_session_cookie(response, token, request)
    return {"status": "ok", "user": user, "token": token}


class AppleSignInPayload(BaseModel):
    identity_token: str
    full_name: str = ""
    email: str = ""
    device_label: str = "ios_apple_sso"


@app.post("/api/v1/auth/apple")
async def auth_apple_native(body: AppleSignInPayload, request: Request, response: Response):
    """Native Sign in with Apple (ASAuthorizationAppleIDCredential identityToken -> verified session)."""
    user, token = await verify_apple_identity_token(
        identity_token=body.identity_token,
        full_name=body.full_name,
        email_hint=body.email,
        device_label=body.device_label,
    )
    _set_session_cookie(response, token, request)
    return {"status": "ok", "user": user, "token": token}


@app.get("/api/v1/auth/apple/start")
def auth_apple_web_start(request: Request):
    url = build_apple_web_authorize_url(request)
    return RedirectResponse(url=url, status_code=302)


@app.post("/api/v1/auth/apple/callback")
async def auth_apple_web_callback(request: Request):
    form = await request.form()
    state = str(form.get("state") or "").strip()
    consume_apple_oauth_state(state)
    id_token = str(form.get("id_token") or "").strip()
    if not id_token:
        raise HTTPException(status_code=400, detail="Missing Apple identity token in callback.")
    user, token = await verify_apple_identity_token(identity_token=id_token, device_label="web_apple_sso")
    resp = RedirectResponse(url="/?auth=apple_ok", status_code=302)
    _set_session_cookie(resp, token, request)
    return resp


# ============================================================================
# CROSS-DEVICE USER PREFERENCES & USER LIFE LIST SYNC (WEB PROD <-> IPHONE)
# ============================================================================
def _require_user(request: Request) -> dict:
    user = get_current_user(request)
    if not user:
        raise HTTPException(status_code=401, detail="Sign in required to sync preferences and Life List.")
    return user


def _default_user_preferences(user_id: str) -> dict:
    return {
        "user_id": user_id,
        "theme_mode": "auto",
        "tour_done": False,
        "showcase_enabled": True,
        "min_confidence": DEFAULT_MIN_CONFIDENCE,
        "country_iso3": "USA",
        "admin1_region": "NC",
        "push_enabled": True,
        "quiet_start_hour": 22,
        "quiet_end_hour": 6,
        "paired_feeders": [],
        "updated_at": 0,
    }


def _row_to_prefs(row) -> dict:
    try:
        paired = json.loads(row["paired_feeders_json"] or "[]")
    except Exception:
        paired = []
    return {
        "user_id": row["user_id"],
        "theme_mode": row["theme_mode"] or "auto",
        "tour_done": bool(row["tour_done"]),
        "showcase_enabled": bool(row["showcase_enabled"]),
        "min_confidence": float(row["min_confidence"] if row["min_confidence"] is not None else DEFAULT_MIN_CONFIDENCE),
        "country_iso3": row["country_iso3"] or "USA",
        "admin1_region": row["admin1_region"] or "NC",
        "push_enabled": bool(row["push_enabled"]),
        "quiet_start_hour": int(row["quiet_start_hour"] if row["quiet_start_hour"] is not None else 22),
        "quiet_end_hour": int(row["quiet_end_hour"] if row["quiet_end_hour"] is not None else 6),
        "paired_feeders": paired if isinstance(paired, list) else [],
        "updated_at": int(row["updated_at"] or 0),
    }


@app.get("/api/v1/user/preferences")
def get_user_preferences(request: Request):
    user = _require_user(request)
    with get_conn() as conn:
        row = conn.execute("SELECT * FROM user_preferences WHERE user_id=?", (user["id"],)).fetchone()
    return _row_to_prefs(row) if row else _default_user_preferences(user["id"])


@app.get("/api/v1/user/export")
def export_user_data_gdpr(request: Request):
    """GDPR Art. 20 Data Portability: exports all synced account data, preferences, and Life List."""
    user = _require_user(request)
    uid = user["id"]
    with get_conn() as conn:
        prefs_row = conn.execute("SELECT * FROM user_preferences WHERE user_id=?", (uid,)).fetchone()
        ll_rows = conn.execute(
            "SELECT * FROM user_life_list WHERE user_id=? ORDER BY timestamp DESC",
            (uid,),
        ).fetchall()
    return {
        "exported_at": int(time.time()),
        "user": {
            "id": user["id"],
            "email": user["email"],
            "display_name": user["display_name"],
            "auth_provider": user["auth_provider"],
        },
        "preferences": _row_to_prefs(prefs_row) if prefs_row else _default_user_preferences(uid),
        "life_list_entries": [dict(r) for r in ll_rows],
    }


@app.delete("/api/v1/user/account")
def delete_user_account_gdpr(request: Request, response: Response):
    """GDPR Art. 17 Right to Erasure & Apple App Store Guideline 5.1.1(v) in-app account deletion."""
    user = _require_user(request)
    uid = user["id"]
    owned_ids: list[str] = []
    with get_conn() as conn:
        rows = conn.execute("SELECT id FROM sightings WHERE owner_user_id=?", (uid,)).fetchall()
        owned_ids = [r["id"] for r in rows]
        conn.execute("DELETE FROM sightings WHERE owner_user_id=?", (uid,))
        conn.execute("DELETE FROM user_life_list WHERE user_id=?", (uid,))
        conn.execute("DELETE FROM user_preferences WHERE user_id=?", (uid,))
        conn.execute("DELETE FROM push_tokens WHERE user_id=?", (uid,))
        conn.execute("DELETE FROM user_sessions WHERE user_id=?", (uid,))
        conn.execute("DELETE FROM users WHERE id=?", (uid,))
    for sid in owned_ids:
        safe_id = Path(sid).name
        (IMG_DIR / f"{safe_id}.jpg").unlink(missing_ok=True)
        (THUMB_DIR / f"{safe_id}.jpg").unlink(missing_ok=True)
        for ext in ("m4a", "wav", "mp3", "aac"):
            (AUDIO_DIR / f"{safe_id}.{ext}").unlink(missing_ok=True)
    response.delete_cookie(
        SESSION_COOKIE_NAME,
        httponly=True,
        samesite="lax",
        secure=_is_secure_cookie(request),
    )
    return {"ok": True, "deleted_user_id": uid}


class UserPreferencesUpdate(BaseModel):
    theme_mode: Optional[str] = None
    tour_done: Optional[bool] = None
    showcase_enabled: Optional[bool] = None
    min_confidence: Optional[float] = None
    country_iso3: Optional[str] = None
    admin1_region: Optional[str] = None
    push_enabled: Optional[bool] = None
    quiet_start_hour: Optional[int] = None
    quiet_end_hour: Optional[int] = None
    paired_feeders: Optional[list[dict]] = None


@app.patch("/api/v1/user/preferences")
def patch_user_preferences(request: Request, body: UserPreferencesUpdate):
    user = _require_user(request)
    uid = user["id"]
    now = int(time.time())
    with get_conn() as conn:
        row = conn.execute("SELECT * FROM user_preferences WHERE user_id=?", (uid,)).fetchone()
        cur = _row_to_prefs(row) if row else _default_user_preferences(uid)

        theme_mode = body.theme_mode if body.theme_mode in ("auto", "light", "dark") else cur["theme_mode"]
        tour_done = int(body.tour_done) if body.tour_done is not None else int(cur["tour_done"])
        showcase_enabled = int(body.showcase_enabled) if body.showcase_enabled is not None else int(cur["showcase_enabled"])
        min_conf = max(0.50, min(0.99, float(body.min_confidence))) if body.min_confidence is not None else cur["min_confidence"]
        country = body.country_iso3.upper()[:3] if body.country_iso3 else cur["country_iso3"]
        region = body.admin1_region.upper()[:8] if body.admin1_region else cur["admin1_region"]
        push_enabled = int(body.push_enabled) if body.push_enabled is not None else int(cur["push_enabled"])
        q_start = max(0, min(23, int(body.quiet_start_hour))) if body.quiet_start_hour is not None else cur["quiet_start_hour"]
        q_end = max(0, min(23, int(body.quiet_end_hour))) if body.quiet_end_hour is not None else cur["quiet_end_hour"]
        paired_json = json.dumps(body.paired_feeders) if body.paired_feeders is not None else json.dumps(cur["paired_feeders"])

        conn.execute(
            """
            INSERT INTO user_preferences(
                user_id, theme_mode, tour_done, showcase_enabled, min_confidence,
                country_iso3, admin1_region, push_enabled, quiet_start_hour, quiet_end_hour,
                paired_feeders_json, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(user_id) DO UPDATE SET
                theme_mode=excluded.theme_mode,
                tour_done=excluded.tour_done,
                showcase_enabled=excluded.showcase_enabled,
                min_confidence=excluded.min_confidence,
                country_iso3=excluded.country_iso3,
                admin1_region=excluded.admin1_region,
                push_enabled=excluded.push_enabled,
                quiet_start_hour=excluded.quiet_start_hour,
                quiet_end_hour=excluded.quiet_end_hour,
                paired_feeders_json=excluded.paired_feeders_json,
                updated_at=excluded.updated_at
            """,
            (uid, theme_mode, tour_done, showcase_enabled, min_conf, country, region, push_enabled, q_start, q_end, paired_json, now),
        )
        # Keep this user's push token quiet hours synchronized too
        conn.execute(
            "UPDATE push_tokens SET quiet_start_hour=?, quiet_end_hour=?, updated_at=? WHERE user_id=?",
            (q_start, q_end, now, uid),
        )
        updated = conn.execute("SELECT * FROM user_preferences WHERE user_id=?", (uid,)).fetchone()
    return _row_to_prefs(updated)


class UserLifeListEntryPayload(BaseModel):
    id: Optional[str] = None
    species: str
    media_type: str = "photo"
    confidence: float = 0.90
    timestamp: Optional[int] = None
    location_label: str = ""
    field_note: str = ""
    user_notes: str = ""
    image_url: str = ""
    audio_url: str = ""
    audio_duration_sec: float = 0.0
    favorite: bool = False
    source_device: str = "iphone"


class UserLifeListBatchPayload(BaseModel):
    entries: list[UserLifeListEntryPayload]


@app.get("/api/v1/user/life-list")
def get_user_life_list(request: Request):
    user = _require_user(request)
    uid = user["id"]
    with get_conn() as conn:
        entries = conn.execute(
            "SELECT * FROM user_life_list WHERE user_id=? ORDER BY timestamp DESC",
            (uid,),
        ).fetchall()
        summary = conn.execute(
            """
            SELECT species,
                   COUNT(*) AS visits,
                   SUM(CASE WHEN COALESCE(media_type, 'photo') = 'photo' THEN 1 ELSE 0 END) AS seen_count,
                   SUM(CASE WHEN COALESCE(media_type, 'photo') = 'audio' THEN 1 ELSE 0 END) AS heard_count,
                   MIN(timestamp) AS first_seen,
                   MAX(timestamp) AS last_seen,
                   MAX(confidence) AS best_confidence,
                   SUM(COALESCE(favorite, 0)) AS favorites
            FROM user_life_list
            WHERE user_id=?
            GROUP BY species
            ORDER BY visits DESC, last_seen DESC
            """,
            (uid,),
        ).fetchall()
    return {
        "user_id": uid,
        "entries": [dict(r) for r in entries],
        "species_summary": [dict(r) for r in summary],
    }


@app.post("/api/v1/user/life-list")
def upsert_user_life_list(request: Request, body: UserLifeListBatchPayload):
    user = _require_user(request)
    uid = user["id"]
    now = int(time.time())
    saved_ids: list[str] = []
    with get_conn() as conn:
        for item in body.entries:
            sp = item.species.strip()
            if not sp:
                continue
            eid = (item.id or f"ull-{uuid.uuid4().hex[:12]}").strip()
            existing = conn.execute(
                "SELECT user_id FROM user_life_list WHERE id=?",
                (eid,),
            ).fetchone()
            if existing and existing["user_id"] != uid:
                raise HTTPException(
                    status_code=403,
                    detail=f"Life-list entry '{eid}' belongs to another user.",
                )
            ts = int(item.timestamp or now)
            conn.execute(
                """
                INSERT INTO user_life_list(
                    id, user_id, species, media_type, confidence, timestamp,
                    location_label, field_note, user_notes, image_url, audio_url,
                    audio_duration_sec, favorite, source_device, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    species=excluded.species,
                    media_type=excluded.media_type,
                    confidence=excluded.confidence,
                    location_label=excluded.location_label,
                    field_note=excluded.field_note,
                    user_notes=excluded.user_notes,
                    image_url=COALESCE(NULLIF(excluded.image_url, ''), user_life_list.image_url),
                    audio_url=COALESCE(NULLIF(excluded.audio_url, ''), user_life_list.audio_url),
                    audio_duration_sec=excluded.audio_duration_sec,
                    favorite=excluded.favorite,
                    updated_at=excluded.updated_at
                WHERE user_life_list.user_id = excluded.user_id
                """,
                (
                    eid,
                    uid,
                    sp,
                    "audio" if item.media_type == "audio" else "photo",
                    max(0.0, min(1.0, float(item.confidence))),
                    ts,
                    item.location_label.strip(),
                    item.field_note.strip(),
                    item.user_notes.strip(),
                    item.image_url.strip(),
                    item.audio_url.strip(),
                    float(item.audio_duration_sec),
                    int(item.favorite),
                    item.source_device.strip() or "iphone",
                    now,
                ),
            )
            saved_ids.append(eid)
    return {"status": "synced", "count": len(saved_ids), "ids": saved_ids}


@app.delete("/api/v1/user/life-list/{entry_id}")
def delete_user_life_list_entry(request: Request, entry_id: str):
    user = _require_user(request)
    with get_conn() as conn:
        conn.execute("DELETE FROM user_life_list WHERE id=? AND user_id=?", (entry_id, user["id"]))
    return {"status": "deleted", "id": entry_id}


# ============================================================================
# A/B TESTING & FEATURE FLAGS (PROD/DEV SEGREGATED)
# ============================================================================
@app.get("/api/v1/experiments")
def get_experiments(
    request: Request,
    response: Response,
    visitor_id: Optional[str] = None,
    avianlens_vid: Optional[str] = Cookie(default=None),
):
    clean_q = (visitor_id or "").strip()[:64]
    vid = clean_q or avianlens_vid or uuid.uuid4().hex[:16]
    if not avianlens_vid or (clean_q and avianlens_vid != clean_q):
        response.set_cookie(
            key="avianlens_vid",
            value=vid,
            max_age=60 * 60 * 24 * 365,
            httponly=False,
            samesite="lax",
            secure=_is_secure_cookie(request),
        )
    v_info = track_visitor(vid, request.headers.get("user-agent", ""))
    return {
        "env": APP_ENV,
        "is_dev": APP_ENV == "dev",
        "visitor_id": vid,
        "is_new_visitor": v_info["is_new_visitor"],
        "visit_count": v_info["visit_count"],
        "device_type": v_info["device_type"],
        "variants": assign_variants(vid),
        "definitions": EXPERIMENTS,
    }


class AbEventPayload(BaseModel):
    visitor_id: str
    experiment: str
    variant: str
    event_name: str


@app.post("/api/v1/experiments/event")
def post_ab_event(body: AbEventPayload):
    record_ab_event(body.visitor_id, body.experiment, body.variant, body.event_name)
    return {"status": "recorded"}


@app.get("/api/v1/experiments/summary")
def ab_metrics_summary():
    return {
        "env": APP_ENV,
        "visitors": get_visitor_stats(),
        "summary": get_ab_summary(),
    }


@app.get("/install", response_class=HTMLResponse)
def hub_install_portal(request: Request):
    """Turnkey Local Home-Wi-Fi Hub Download & Setup Site (for Raspberry Pi deployment)."""
    origin = PUBLIC_BASE_URL or str(request.base_url).rstrip("/")
    return f"""<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>AvianLens S3 — Home Hub Installer</title>
<style>
  body {{ font-family:-apple-system,BlinkMacSystemFont,sans-serif; background:#F6F4EE; color:#16302B; margin:0; padding:20px; line-height:1.5; }}
  .wrap {{ max-width:740px; margin:16px auto; }}
  .hero {{ background:linear-gradient(135deg,#102A25,#1A433B); color:#F7F5F0; padding:26px; border-radius:18px; margin-bottom:18px; }}
  .hero h1 {{ font-family:Georgia,serif; margin:0 0 6px; font-size:26px; }}
  .card {{ background:#fff; border:1px solid #E4DFD3; border-radius:16px; padding:20px; margin-bottom:16px; box-shadow:0 6px 24px rgba(22,48,43,.06); }}
  pre {{ background:#112320; color:#9BE3BE; padding:14px; border-radius:10px; overflow-x:auto; font-size:13px; }}
  .btn {{ display:inline-block; background:#D14D2F; color:#fff; text-decoration:none; padding:10px 16px; border-radius:10px; font-weight:700; font-size:14px; border:0; cursor:pointer; }}
  .btn-sub {{ background:#16302B; }}
  ol {{ padding-left:20px; }} li {{ margin-bottom:8px; }}
</style></head>
<body><div class="wrap">
  <div class="hero">
    <h1>AvianLens S3 — Local Home Hub Installer</h1>
    <p style="margin:0;color:#B8CEC8">Turn any Raspberry Pi (Zero 2 W / Pi 4 / Pi 5) into a 100% private backyard bird server at <b>http://avianlens.local:8000</b> with automatic nightly OTA firmware sync.</p>
  </div>
  <div class="card">
    <h2 style="font-family:Georgia,serif;margin-top:0">1-Line Raspberry Pi Installation</h2>
    <p>Flash <b>Raspberry Pi OS Lite (64-bit)</b> with your home Wi-Fi configured in Raspberry Pi Imager, SSH into the Pi, and paste:</p>
    <pre id="cmd">curl -fsSL {origin}/install.sh | sudo bash</pre>
    <button class="btn" onclick="navigator.clipboard.writeText(document.getElementById('cmd').textContent);this.textContent='Copied!'">Copy Install Command</button>
    <a class="btn btn-sub" href="/install.sh" download="install_local_hub.sh">Download install.sh</a>
  </div>
  <div class="card">
    <h2 style="font-family:Georgia,serif;margin-top:0">3-Step New-House Deployment Checklist</h2>
    <ol>
      <li><b>Join Main 2.4 GHz Wi-Fi:</b> Put both the Raspberry Pi and ESP32-S3 feeder on the home's main 2.4 GHz Wi-Fi (avoid client-isolated Guest Wi-Fi).</li>
      <li><b>Open Local Dashboard:</b> On any phone or laptop on that Wi-Fi, visit <code>http://avianlens.local:8000</code> — you'll automatically see that house's private bird sightings.</li>
      <li><b>Pair the Feeder:</b> Hold the setup magnet on the feeder's rear door for 3 s, join <code>AvianLens-Setup-XXXX</code> (password <code>BIRD-2026</code>), and point the Backend URL to <code>http://avianlens.local:8000</code>.</li>
    </ol>
  </div>
  <div class="card">
    <h2 style="font-family:Georgia,serif;margin-top:0">Automatic Remote Firmware Updates (Fleet OTA)</h2>
    <p>Every night at 3:15 AM, your local Raspberry Pi checks GitHub Releases over outbound HTTPS, verifies the firmware <b>SHA-256</b> hash, and caches it locally. On the feeder's next heartbeat (only when battery ≥ 3.80 V!), it flashes the inactive OTA slot with automatic hardware rollback protection.</p>
    <a class="btn btn-sub" href="/">← Back to Live Bird Sanctuary App</a>
  </div>
</div></body></html>"""


@app.get("/install.sh", response_class=PlainTextResponse)
def serve_install_script():
    script_path = Path(__file__).resolve().parents[2] / "scripts" / "install_local_hub.sh"
    if script_path.exists():
        return PlainTextResponse(script_path.read_text(encoding="utf-8"))
    # Fallback redirect to GitHub raw main if running inside backend-only Docker context
    return PlainTextResponse(
        "#!/usr/bin/env bash\nset -euo pipefail\ncurl -fsSL https://raw.githubusercontent.com/speedmonster45/birdhouse/main/scripts/install_local_hub.sh | sudo bash\n"
    )


async def _sync_ota_releases_impl(include_prereleases: Optional[bool] = None) -> dict:
    """Downloads & SHA-256 verifies latest matching ESP32 OTA release from GitHub Releases.
    Dev (`APP_ENV=dev`) pulls prereleases (e.g. fw-v1.0.2-dev.1) so Dev OTAs never touch Prod."""
    import hashlib

    repo = os.getenv("GITHUB_REPO", "speedmonster45/birdhouse")
    allow_pre = (APP_ENV == "dev") if include_prereleases is None else include_prereleases
    headers = {"Accept": "application/vnd.github+json"}
    gh_token = os.getenv("GITHUB_TOKEN", "").strip()
    if gh_token:
        headers["Authorization"] = f"Bearer {gh_token}"

    async with httpx.AsyncClient(timeout=25.0, follow_redirects=True) as client:
        if allow_pre:
            r = await client.get(f"https://api.github.com/repos/{repo}/releases?per_page=10", headers=headers)
            if r.status_code == 404:
                return {"status": "no_releases_yet", "repo": repo}
            if r.status_code != 200:
                raise HTTPException(status_code=502, detail=f"GitHub API HTTP {r.status_code}")
            releases = [x for x in (r.json() or []) if not x.get("draft")]
            rel = next(
                (x for x in releases if any(a.get("name") == "manifest.json" for a in x.get("assets", []))),
                None,
            )
            if not rel:
                return {"status": "no_releases_yet", "repo": repo}
        else:
            r = await client.get(f"https://api.github.com/repos/{repo}/releases/latest", headers=headers)
            if r.status_code == 404:
                return {"status": "no_releases_yet", "repo": repo}
            if r.status_code != 200:
                raise HTTPException(status_code=502, detail=f"GitHub API HTTP {r.status_code}")
            rel = r.json()

        assets = {a["name"]: a["browser_download_url"] for a in rel.get("assets", [])}
        if "manifest.json" not in assets:
            return {"status": "ignored_no_manifest", "tag": rel.get("tag_name")}

        m_resp = await client.get(assets["manifest.json"], headers=headers)
        manifest = m_resp.json()
        downloaded = []
        for _v_key, v_info in manifest.get("variants", {}).items():
            fname = Path(v_info["filename"]).name
            expected_sha = v_info["sha256"].lower()
            if fname not in assets:
                continue
            dest = OTA_DIR / fname
            if dest.exists() and hashlib.sha256(dest.read_bytes()).hexdigest().lower() == expected_sha:
                continue
            b_resp = await client.get(assets[fname], headers=headers)
            actual_sha = hashlib.sha256(b_resp.content).hexdigest().lower()
            if actual_sha != expected_sha:
                raise HTTPException(status_code=502, detail=f"SHA-256 mismatch on {fname}!")
            dest.write_bytes(b_resp.content)
            downloaded.append(fname)

        (OTA_DIR / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
        return {
            "status": "synced",
            "tag": rel.get("tag_name"),
            "prerelease": bool(rel.get("prerelease")),
            "version": manifest.get("version"),
            "downloaded": downloaded,
        }


@app.on_event("startup")
async def _auto_hydrate_ota_on_boot():
    if os.getenv("AUTO_SYNC_OTA_ON_BOOT", "false").lower() != "true":
        return
    import asyncio

    async def _bg_sync():
        try:
            await _sync_ota_releases_impl()
        except Exception:
            pass

    asyncio.create_task(_bg_sync())


@app.post("/api/v1/admin/sync-ota")
async def sync_ota_from_github(
    include_prereleases: Optional[bool] = None,
    x_api_key: str = Header(default=""),
):
    """Outbound HTTPS check against GitHub Releases to download & SHA-256 verify latest ESP32 OTA .bin."""
    _check_api_key(x_api_key)
    return await _sync_ota_releases_impl(include_prereleases=include_prereleases)


@app.get("/api/v1/admin/ota/status")
def get_ota_cache_status(x_api_key: str = Header(default="")):
    """Reports currently staged OTA manifest and cached .bin binaries on this backend."""
    import hashlib

    _check_api_key(x_api_key)
    manifest_file = OTA_DIR / "manifest.json"
    manifest = None
    if manifest_file.exists():
        try:
            manifest = json.loads(manifest_file.read_text(encoding="utf-8"))
        except Exception:
            manifest = None
    files = []
    for f in sorted(OTA_DIR.glob("*.bin")):
        raw = f.read_bytes()
        files.append(
            {
                "filename": f.name,
                "size_bytes": len(raw),
                "sha256": hashlib.sha256(raw).hexdigest(),
            }
        )
    return {"env": APP_ENV, "manifest": manifest, "files": files}


@app.post("/api/v1/admin/ota/upload")
async def upload_ota_binary(
    request: Request,
    version: str,
    variant: str = "dev",
    x_api_key: str = Header(default=""),
):
    """Directly stage an ESP32 .bin onto this backend for instant OTA testing (requires X-Api-Key)."""
    import hashlib
    import re

    _check_api_key(x_api_key)
    clean_ver = re.sub(r"[^A-Za-z0-9._-]", "", version.strip())[:32]
    clean_var = variant.strip().lower()
    if not clean_ver or clean_var not in {"dev", "prod", "vl53l1x", "vl53l0x"}:
        raise HTTPException(status_code=400, detail="Provide valid version and variant (dev|prod|vl53l1x|vl53l0x).")
    bin_bytes = await _read_bounded_body(request, max_bytes=4 * 1024 * 1024)
    if len(bin_bytes) < 4096 or bin_bytes[0] != 0xE9:
        raise HTTPException(status_code=400, detail="Invalid ESP32 firmware .bin (missing 0xE9 image magic).")

    fname = f"avianlens-{clean_ver}-{clean_var}.bin"
    dest = OTA_DIR / fname
    dest.write_bytes(bin_bytes)
    sha = hashlib.sha256(bin_bytes).hexdigest()

    manifest_file = OTA_DIR / "manifest.json"
    manifest = {"version": clean_ver, "channel": APP_ENV, "min_battery_mv": 3800, "variants": {}}
    if manifest_file.exists():
        try:
            existing = json.loads(manifest_file.read_text(encoding="utf-8"))
            if existing.get("version") == clean_ver and isinstance(existing.get("variants"), dict):
                manifest = existing
        except Exception:
            pass
    manifest["version"] = clean_ver
    manifest.setdefault("variants", {})[clean_var] = {"filename": fname, "sha256": sha}
    manifest_file.write_text(json.dumps(manifest, indent=2), encoding="utf-8")

    return {
        "status": "staged",
        "version": clean_ver,
        "variant": clean_var,
        "filename": fname,
        "size_bytes": len(bin_bytes),
        "sha256": sha,
    }


@app.get("/api/v1/ota/{filename}")
def download_ota(filename: str, x_api_key: str = Header(default="")):
    import hashlib

    _check_api_key(x_api_key)
    safe_name = Path(filename).name
    target = OTA_DIR / safe_name
    if not target.exists():
        raise HTTPException(status_code=404, detail="OTA firmware binary not found")
    sha256_hex = hashlib.sha256(target.read_bytes()).hexdigest()
    return FileResponse(
        str(target),
        media_type="application/octet-stream",
        filename=safe_name,
        headers={"X-Firmware-SHA256": sha256_hex, "Cache-Control": "no-store"},
    )


# ============================================================================
# USB-C DIRECT CAMERA CAPTURE & PROVISIONING (NO WI-FI ANTENNA NEEDED)
# ============================================================================
_USB_SERIAL_LOCK = __import__("threading").Lock()

ESPRESSIF_USB_VIDS = {0x303A}
USB_UART_BRIDGE_VIDS = {
    0x10C4: "Silicon Labs CP210x",
    0x1A86: "WCH CH340/CH341",
    0x0403: "FTDI",
    0x067B: "Prolific",
}


def _discover_esp32_usb_port(preferred_port: str = "") -> str:
    """Auto-discovers the active ESP32-S3 USB-CDC OR D6/D7 USB-to-UART bridge port even while an iPhone is connected.
    Explicitly ignores Apple/iPhone USB devices (VID 0x05AC) and targets Espressif (0x303A) plus
    standard USB-to-UART bridges (CP210x 0x10C4, CH340/CH341 0x1A86, FTDI 0x0403, Prolific 0x067B)."""
    import glob

    try:
        from serial.tools import list_ports

        ports = list(list_ports.comports())
        # 1. Exact Espressif USB VID (0x303A = ESP32-S3 native USB-CDC)
        for p in ports:
            if getattr(p, "vid", None) in ESPRESSIF_USB_VIDS and p.device:
                return p.device
        # 2. Known USB-to-UART bridge VIDs (XIAO header pins D6/D7 -> CP210x / CH340 / FTDI / Prolific)
        for p in ports:
            if getattr(p, "vid", None) in USB_UART_BRIDGE_VIDS and p.device:
                return p.device
        # 3. Any non-Apple usbmodem / ttyACM / usbserial / ttyUSB reported by pyserial
        for p in ports:
            if getattr(p, "vid", None) == 0x05AC:
                continue  # Skip Apple iPhone / iPad USB composite devices!
            desc = f"{getattr(p, 'description', '')} {getattr(p, 'manufacturer', '')}".lower()
            if "apple" in desc or "iphone" in desc or "bluetooth" in desc:
                continue
            dev = getattr(p, "device", "") or ""
            if any(tok in dev for tok in ("usbmodem", "ttyACM", "usbserial", "ttyUSB")):
                return dev
    except PermissionError as exc:
        raise HTTPException(
            status_code=503,
            detail=f"Server lacks OS permission to access USB serial ports ({exc}). Restart server outside sandbox.",
        )
    except Exception:
        pass

    # 4. Direct filesystem fallback (native USB-C & USB-to-UART adapters)
    try:
        if preferred_port and os.path.exists(preferred_port):
            return preferred_port
        matches = sorted(
            glob.glob("/dev/cu.usbmodem*")
            + glob.glob("/dev/ttyACM*")
            + glob.glob("/dev/cu.usbserial*")
            + glob.glob("/dev/ttyUSB*")
        )
        if matches:
            return matches[0]
    except PermissionError as exc:
        raise HTTPException(
            status_code=503,
            detail=f"Server lacks OS permission to read USB port {preferred_port} ({exc}).",
        )
    except OSError:
        pass

    raise HTTPException(
        status_code=404,
        detail="ESP32-S3 USB port not found. Wait 2 seconds after replugging USB-C or D6/D7 USB-UART adapter and try again.",
    )


@app.get("/api/v1/usb-ports")
def list_dev_usb_ports(request: Request, x_api_key: str = Header(default="")):
    """Dev-only USB bench diagnostic showing native ESP32-S3 USB-C and D6/D7 USB-UART bridge ports."""
    if not get_flag("usb_snap_bench"):
        raise HTTPException(status_code=403, detail="USB Bench tools are disabled in Production.")
    _assert_local_network_client(request, x_api_key, require_api_key=False)
    esp_port = ""
    bridge_port = ""
    devices = []
    try:
        from serial.tools import list_ports

        for p in list_ports.comports():
            vid = getattr(p, "vid", None)
            dev = getattr(p, "device", "") or ""
            is_native_esp = vid in ESPRESSIF_USB_VIDS
            is_uart_bridge = vid in USB_UART_BRIDGE_VIDS
            is_apple = vid == 0x05AC
            is_serial_fallback = (
                not is_apple
                and any(tok in dev for tok in ("usbserial", "ttyUSB"))
            )
            is_esp = is_native_esp or is_uart_bridge or is_serial_fallback
            if is_native_esp and not esp_port:
                esp_port = dev
            elif (is_uart_bridge or is_serial_fallback) and not bridge_port:
                bridge_port = dev
            devices.append(
                {
                    "device": dev,
                    "description": getattr(p, "description", ""),
                    "vid": f"0x{vid:04X}" if vid else "",
                    "is_esp32": is_esp,
                    "is_native_espressif": is_native_esp,
                    "is_uart_bridge": is_uart_bridge or is_serial_fallback,
                    "bridge_type": USB_UART_BRIDGE_VIDS.get(vid, ""),
                    "is_apple_device": is_apple,
                }
            )
    except Exception:
        pass
    selected_port = esp_port or bridge_port
    return {
        "usb_snap_enabled": True,
        "esp32_port": selected_port,
        "esp32_detected": bool(selected_port),
        "ports": devices,
    }


def _capture_usb_jpeg_with_retry(preferred_port: str) -> bytes:
    """Reads a single JPEG over ESP32-S3 USB-CDC safely across unplug/replug cycles."""
    import re

    last_err = "Unknown USB capture failure"
    with _USB_SERIAL_LOCK:
        for attempt in range(2):
            port = _discover_esp32_usb_port(preferred_port)
            try:
                import serial
            except ImportError as exc:
                raise HTTPException(
                    status_code=503,
                    detail=f"pyserial is not installed on this server ({exc}).",
                )
            raw = b""
            ser = None
            try:
                ser = serial.Serial()
                ser.port = port
                ser.baudrate = 115200
                ser.timeout = 0.35
                ser.write_timeout = 2.0
                ser.dsrdtr = False
                ser.rtscts = False
                ser.dtr = False
                ser.rts = False
                ser.open()

                # Let USB-CDC settle after fresh replug and clear stale boot logs
                time.sleep(0.18 if attempt == 0 else 0.45)
                ser.reset_input_buffer()
                ser.write(b"\nSNAP_USB\n")
                ser.flush()

                t0 = time.time()
                while time.time() - t0 < 10.0:
                    chunk = ser.read(4096)
                    if chunk:
                        raw += chunk
                        if b"<<JPG_END>>" in raw or b"<<JPG_ERR:" in raw:
                            break
            except PermissionError as exc:
                raise HTTPException(
                    status_code=503,
                    detail=f"OS denied USB port access on {port}: {exc}",
                )
            except Exception as exc:
                last_err = f"USB serial error on {port}: {exc}"
                time.sleep(0.8)
                continue
            finally:
                if ser is not None:
                    try:
                        ser.close()
                    except Exception:
                        pass

            if b"<<JPG_ERR:" in raw:
                raise HTTPException(status_code=502, detail=raw.decode("utf-8", "replace"))

            m = re.search(rb"<<JPG_START:(\d+)>>", raw)
            if not m:
                last_err = (
                    f"ESP32 on {port} did not return JPEG header (got {len(raw)} bytes). "
                    "Wait 2s after plugging in or tap RESET on the board."
                )
                time.sleep(0.8)
                continue

            expected_len = int(m.group(1))
            start_idx = m.end()
            img_bytes = raw[start_idx : start_idx + expected_len]
            if len(img_bytes) < 500:
                last_err = f"Truncated JPEG ({len(img_bytes)}/{expected_len} bytes) on {port}"
                time.sleep(0.6)
                continue
            return img_bytes

    raise HTTPException(status_code=502, detail=last_err)


@app.post("/api/v1/usb-snap")
async def usb_snap_from_esp32(
    request: Request,
    force: bool = False,
    port: str = "",
    device_id: str = "feeder-01",
    x_api_key: str = Header(default=""),
):
    """Dev-only: Captures a live JPEG from XIAO ESP32-S3 Sense over USB-C or D6/D7 USB-UART."""
    if not get_flag("usb_snap_bench"):
        raise HTTPException(
            status_code=403,
            detail="USB Snap is a Dev Bench feature and is disabled in Production.",
        )
    _assert_local_network_client(request, x_api_key, require_api_key=False)
    img_bytes = _capture_usb_jpeg_with_retry(port)

    now = int(time.time())
    sighting_id = uuid.uuid4().hex[:12]
    img_path = IMG_DIR / f"{sighting_id}.jpg"
    thumb_path = THUMB_DIR / f"{sighting_id}.jpg"
    img_path.write_bytes(img_bytes)
    _save_latest_feeder_frame(device_id, img_bytes)

    min_conf = _get_device_min_confidence(device_id)
    cls_out = classifier.predict(img_bytes, img_path, thumb_path)
    llm = analyze_with_llm(img_bytes, cls_out)

    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO feeder_status(device_id, last_seen, battery_mv, rssi, fw_version, snapshot_requested)
            VALUES (?, ?, 4150, 0, '1.0.0-usb', 0)
            ON CONFLICT(device_id) DO UPDATE SET
                last_seen=excluded.last_seen, battery_mv=4150, fw_version='1.0.0-usb', snapshot_requested=0
            """,
            (device_id, now),
        )

    # Strict >= 85% confidence gate (rejects low-confidence / non-bird frames unless user clicks Save Anyway)
    if not force and (not llm.is_bird or cls_out.confidence < min_conf):
        _increment_rejected(device_id)
        return {
            "status": "rejected_low_confidence",
            "accepted": False,
            "sighting_id": sighting_id,
            "threshold": min_conf,
            "bytes": len(img_bytes),
            "species": llm.verified_species,
            "confidence": cls_out.confidence,
            "top3": cls_out.top3,
            "preview_url": f"/images/{sighting_id}.jpg",
            "message": f"Rejected ({int(cls_out.confidence * 100)}% < {int(min_conf * 100)}% threshold).",
        }

    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO sightings (
                id, device_id, timestamp, image_path, thumb_path, trigger_reason, distance_mm,
                dhash_hex, taxon_class, classifier_species, classifier_confidence, top3_json,
                verified_species, is_bird, plumage_notes, behavior, field_note, seed_low,
                user_corrected_species, notified, favorite, user_notes
            ) VALUES (?, ?, ?, ?, ?, 'usb_live_cam', 220, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, 0, 0, '')
            """,
            (
                sighting_id,
                device_id,
                now,
                f"/images/{sighting_id}.jpg",
                f"/thumbs/{sighting_id}.jpg",
                cls_out.dhash_hex,
                cls_out.taxon_class,
                cls_out.top_species,
                cls_out.confidence,
                json.dumps(cls_out.top3),
                llm.verified_species,
                int(llm.is_bird),
                llm.plumage_notes,
                llm.behavior,
                llm.field_note,
                int(llm.seed_tray_low),
            ),
        )

    return {
        "status": "ok",
        "accepted": True,
        "sighting_id": sighting_id,
        "bytes": len(img_bytes),
        "species": llm.verified_species,
        "confidence": cls_out.confidence,
        "top3": cls_out.top3,
        "image_path": f"/images/{sighting_id}.jpg",
    }


class PromotePreviewPayload(BaseModel):
    sighting_id: str
    species: str
    confidence: float = 0.0
    device_id: str = "feeder-01"


@app.post("/api/v1/sightings/promote")
def promote_rejected_preview(
    body: PromotePreviewPayload,
    request: Request,
    x_api_key: str = Header(default=""),
):
    """Lets user manually save a bench preview photo that fell below the 85% auto-accept gate."""
    _require_auth_or_api_key(request, x_api_key)
    img_path = IMG_DIR / f"{Path(body.sighting_id).name}.jpg"
    if not img_path.exists():
        raise HTTPException(status_code=404, detail="Preview image not found")
    now = int(time.time())
    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO sightings (
                id, device_id, timestamp, image_path, thumb_path, trigger_reason, distance_mm,
                taxon_class, classifier_species, classifier_confidence, top3_json,
                verified_species, is_bird, plumage_notes, behavior, field_note, seed_low,
                user_corrected_species, notified, favorite, user_notes
            ) VALUES (?, ?, ?, ?, ?, 'manual_override', 220, 'aves', ?, ?, '[]', ?, 1,
                      'Manually saved from preview', 'Bench test', 'Saved manually by user.', 0, ?, 0, 0, '')
            ON CONFLICT(id) DO UPDATE SET
                verified_species=excluded.verified_species,
                user_corrected_species=excluded.user_corrected_species,
                is_bird=1
            """,
            (
                body.sighting_id,
                body.device_id,
                now,
                f"/images/{body.sighting_id}.jpg",
                f"/thumbs/{body.sighting_id}.jpg",
                body.species,
                body.confidence,
                body.species,
                body.species,
            ),
        )
    return {"status": "ok", "sighting_id": body.sighting_id}


class UsbProvisionPayload(BaseModel):
    ssid: str
    pass_: str = ""
    api_url: str = "http://192.168.86.134:8000"
    api_key: str = "dev-feeder-key"
    pop: str = "BIRD-2026"
    device_id: str = "feeder-01"
    port: str = "/dev/cu.usbmodem1101"


@app.post("/api/v1/usb-provision")
def usb_provision_esp32(
    body: UsbProvisionPayload,
    request: Request,
    x_api_key: str = Header(default=""),
):
    if not get_flag("usb_snap_bench"):
        raise HTTPException(
            status_code=403,
            detail="USB Provisioning is a Dev Bench feature and is disabled in Production.",
        )
    _require_auth_or_api_key(request, x_api_key)
    _assert_local_network_client(request, x_api_key, require_api_key=False)

    port = _discover_esp32_usb_port(body.port)
    try:
        import serial
    except ImportError as exc:
        raise HTTPException(
            status_code=503,
            detail=f"pyserial is not installed on this server ({exc}).",
        )

    payload = json.dumps(
        {
            "pop": body.pop.strip(),
            "ssid": body.ssid.strip(),
            "pass": body.pass_,
            "api_url": body.api_url.strip().rstrip("/"),
            "api_key": body.api_key.strip(),
            "device_id": body.device_id.strip(),
        }
    )

    try:
        with _USB_SERIAL_LOCK:
            ser = serial.Serial()
            ser.port = port
            ser.baudrate = 115200
            ser.timeout = 0.5
            ser.dsrdtr = False
            ser.rtscts = False
            ser.dtr = False
            ser.rts = False
            ser.open()
            try:
                time.sleep(0.18)
                ser.reset_input_buffer()
                ser.write(("PROV:" + payload + "\n").encode("utf-8"))
                ser.flush()
                t0 = time.time()
                chunks = []
                while time.time() - t0 < 16.0:
                    data = ser.read(512)
                    if data:
                        text = data.decode("utf-8", "replace")
                        chunks.append(text)
                        joined = "".join(chunks)
                        if "CONNECTED!" in joined or "WIFI_FAIL" in joined or "AUTH_FAIL" in joined:
                            time.sleep(0.5)
                            chunks.append(ser.read(512).decode("utf-8", "replace"))
                            break
                log_text = "".join(chunks).strip()
                return {"status": "done", "port": port, "log": log_text or "Sent! Check feeder IP."}
            finally:
                ser.close()
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"USB serial error: {exc}")


@app.get("/setup", response_class=HTMLResponse)
def web_ble_setup_page(request: Request):
    default_api = PUBLIC_BASE_URL or str(request.base_url).rstrip("/")
    return f"""<!doctype html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>AvianLens S3 — Wi-Fi Setup</title>
<style>
  body {{ font-family:-apple-system,BlinkMacSystemFont,sans-serif; background:#F6F4EE; margin:0; padding:18px; color:#16302B; }}
  .card {{ max-width:460px; margin:16px auto; background:#fff; padding:22px; border-radius:16px; border:1px solid #E5E1D8; box-shadow:0 6px 24px rgba(22,48,43,.07); }}
  h2 {{ margin-top:0; }} input,button {{ width:100%; padding:12px; margin:8px 0; box-sizing:border-box; border-radius:10px; font-size:15px; }}
  input {{ border:1px solid #d4d0c5; }} button {{ background:#D14D2F; color:#fff; border:0; font-weight:700; cursor:pointer; }}
  .btn-dark {{ background:#16302B; }}
  pre {{ background:#112320; color:#9BE3BE; padding:12px; border-radius:10px; font-size:12px; white-space:pre-wrap; max-height:220px; overflow:auto; }}
  .hint {{ font-size:13px; color:#536661; line-height:1.45; }}
</style></head>
<body><div class="card">
  <h2>AvianLens S3 — Wi-Fi Provisioning</h2>
  <p class="hint">Make sure the 2.4 GHz u.FL antenna is snapped onto the XIAO ESP32-S3 before joining Wi-Fi. Enter your <b>2.4 GHz</b> SSID &amp; password below:</p>
  <input id="ssid" placeholder="Home 2.4 GHz Wi-Fi SSID (case-sensitive)" required>
  <input id="pass" type="password" placeholder="Wi-Fi Password">
  <input id="api" value="{default_api}" placeholder="Backend URL">
  <input id="key" type="password" value="" placeholder="Enter Feeder API Key">
  <input id="pop" value="BIRD-2026" placeholder="Proof-of-Possession PIN">
  <input id="dev" value="feeder-01" placeholder="Device ID">
  <button onclick="sendOverUsb()">Send Wi-Fi Over USB Cable (Fastest)</button>
  <button class="btn-dark" onclick="pairAndSend()">Or Pair Over Bluetooth LE (Chrome localhost)</button>
  <pre id="log">Ready.</pre>
  <p class="hint"><a href="/">← Return to AvianLens Dashboard</a></p>
</div>
<script>
const SVC  = "7a9c1000-4b2e-4f8a-9c31-1e2d3f4a5b60";
const CFG  = "7a9c1001-4b2e-4f8a-9c31-1e2d3f4a5b60";
const STAT = "7a9c1002-4b2e-4f8a-9c31-1e2d3f4a5b60";
const log = (m) => {{ document.getElementById("log").textContent += "\\n" + m; }};
async function sendOverUsb() {{
  const ssid = document.getElementById("ssid").value.trim();
  if (!ssid) {{ alert("Enter your 2.4 GHz Wi-Fi name first!"); return; }}
  log("Sending Wi-Fi credentials over USB-C (~5-10s)...");
  try {{
    const apiKey = document.getElementById("key").value.trim();
    const res = await fetch("/api/v1/usb-provision", {{
      method: "POST", headers: {{ "Content-Type": "application/json", "X-Api-Key": apiKey }},
      body: JSON.stringify({{
        ssid, pass_: document.getElementById("pass").value,
        api_url: document.getElementById("api").value.trim().replace(/\\/$/, ""),
        api_key: apiKey,
        pop: document.getElementById("pop").value.trim(),
        device_id: document.getElementById("dev").value.trim(),
      }})
    }});
    const data = await res.json();
    if (!res.ok) {{ log("ERROR: " + (data.detail || JSON.stringify(data))); return; }}
    log(data.log);
  }} catch (err) {{ log("ERROR: " + err); }}
}}
async function pairAndSend() {{
  try {{
    if (!navigator.bluetooth) {{ log("Chrome requires http://localhost:8000/setup for Web Bluetooth, or use USB above."); return; }}
    const dev = await navigator.bluetooth.requestDevice({{ filters: [{{ namePrefix: "AvianLens-" }}], optionalServices: [SVC] }});
    const srv = await dev.gatt.connect();
    const svc = await srv.getPrimaryService(SVC);
    const statChar = await svc.getCharacteristic(STAT);
    await statChar.startNotifications();
    statChar.addEventListener("characteristicvaluechanged", (e) => log("Feeder -> " + new TextDecoder().decode(e.target.value)));
    const cfgChar = await svc.getCharacteristic(CFG);
    await cfgChar.writeValue(new TextEncoder().encode(JSON.stringify({{
      pop: document.getElementById("pop").value.trim(),
      ssid: document.getElementById("ssid").value.trim(),
      pass: document.getElementById("pass").value,
      api_url: document.getElementById("api").value.trim().replace(/\\/$/, ""),
      api_key: document.getElementById("key").value.trim(),
      device_id: document.getElementById("dev").value.trim(),
    }})));
  }} catch (err) {{ log("ERROR: " + err); }}
}}
</script></body></html>"""


# ============================================================================
# ESP32-S3 INGEST & HEARTBEAT ENDPOINTS (STRICT >= 85% MATCH GATE)
# ============================================================================
@app.post("/api/v1/ingest")
async def ingest_frame(
    request: Request,
    x_api_key: str = Header(default=""),
    x_device_id: str = Header(default="feeder-01"),
    x_trigger: str = Header(default="bird_perch"),
    x_distance_mm: int = Header(default=0),
    x_battery_mv: int = Header(default=0),
    x_battery_valid: Optional[str] = Header(default=None),
    x_solar_charging: Optional[str] = Header(default=None),
    x_raw_d3_mv: int = Header(default=0),
    x_rssi: int = Header(default=0),
    x_fw_version: str = Header(default="unknown"),
):
    _check_api_key(x_api_key)
    img_bytes = await _read_bounded_body(request)
    if len(img_bytes) < 500 or not _is_valid_image_bytes(img_bytes, require_jpeg=True):
        raise HTTPException(status_code=400, detail="Empty or corrupt JPEG payload")

    now = int(time.time())
    sighting_id = uuid.uuid4().hex[:12]
    img_path = IMG_DIR / f"{sighting_id}.jpg"
    thumb_path = THUMB_DIR / f"{sighting_id}.jpg"
    img_path.write_bytes(img_bytes)
    # Preserve latest raw camera frame BEFORE the >=85% bird gate so website & app
    # can always view the camera even indoors when no bird is perched.
    _save_latest_feeder_frame(x_device_id, img_bytes)

    base_url = PUBLIC_BASE_URL or str(request.base_url).rstrip("/")

    bat_valid = (
        str(x_battery_valid).strip().lower() in ("1", "true", "yes")
        if x_battery_valid is not None
        else (2800 <= x_battery_mv <= 4450)
    )
    solar_chg = (
        str(x_solar_charging).strip().lower() in ("1", "true", "yes")
        if x_solar_charging is not None
        else (bat_valid and x_battery_mv >= 4120)
    )

    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO feeder_status(device_id, last_seen, battery_mv, battery_valid, solar_charging, raw_d3_mv, rssi, fw_version, snapshot_requested)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0)
            ON CONFLICT(device_id) DO UPDATE SET
                last_seen=excluded.last_seen,
                battery_mv=excluded.battery_mv,
                battery_valid=excluded.battery_valid,
                solar_charging=excluded.solar_charging,
                raw_d3_mv=excluded.raw_d3_mv,
                rssi=excluded.rssi,
                fw_version=excluded.fw_version,
                snapshot_requested=0
            """,
            (x_device_id, now, x_battery_mv, int(bat_valid), int(solar_chg), x_raw_d3_mv, x_rssi, x_fw_version),
        )
        dev_row = conn.execute(
            "SELECT cooldown_sec, country_iso3, admin1_region, min_confidence FROM feeder_status WHERE device_id=?",
            (x_device_id,),
        ).fetchone()

    cooldown_sec = dev_row["cooldown_sec"] if dev_row else 30
    country = dev_row["country_iso3"] if dev_row else os.getenv("REGION_COUNTRY", "USA")
    admin1 = dev_row["admin1_region"] if dev_row else os.getenv("REGION_ADMIN1", "NC")
    min_conf = float(dev_row["min_confidence"]) if (dev_row and dev_row["min_confidence"] is not None) else DEFAULT_MIN_CONFIDENCE
    ota_url = _resolve_ota_url(x_fw_version, base_url, x_battery_mv)

    cls_out = classifier.predict(img_bytes, img_path, thumb_path, country=country, admin1=admin1)

    # Interpose verification/definition check whenever confidence < 92% or non-bird signal fires
    needs_interpose = cls_out.confidence < AUTO_PASS_CONFIDENCE or cls_out.suspected_non_bird
    llm = analyze_with_llm(img_bytes, cls_out, require_interpose=needs_interpose)
    decision = evaluate_bird_decision(
        cls_out,
        llm,
        min_conf=min_conf,
        auto_pass_conf=AUTO_PASS_CONFIDENCE,
    )

    if not decision["accepted"]:
        _increment_rejected(x_device_id)
        img_path.unlink(missing_ok=True)
        thumb_path.unlink(missing_ok=True)
        return {
            "status": decision["status"],
            "accepted": False,
            "species": decision["species"],
            "confidence": decision["confidence"],
            "threshold": min_conf,
            "interposed": decision["interposed"],
            "summary": decision["summary"],
            "cooldown_sec": cooldown_sec,
            "ota_url": ota_url,
        }

    verified_species = decision["species"]
    final_confidence = float(decision["confidence"])
    enriched_field_note = llm.field_note
    if llm.species_definition.strip() and llm.species_definition.strip() not in enriched_field_note:
        enriched_field_note = f"{llm.species_definition.strip()} {enriched_field_note}".strip()

    with get_conn() as conn:
        last_same_species = (
            conn.execute(
                "SELECT MAX(timestamp) FROM sightings WHERE device_id=? AND verified_species=? AND is_bird=1 AND notified=1",
                (x_device_id, verified_species),
            ).fetchone()[0]
            or 0
        )
        recent_hash_row = conn.execute(
            "SELECT dhash_hex, timestamp FROM sightings WHERE device_id=? ORDER BY timestamp DESC LIMIT 1",
            (x_device_id,),
        ).fetchone()

    is_visual_dup = False
    if recent_hash_row and (now - recent_hash_row["timestamp"]) < 60:
        if hamming_distance_hex(recent_hash_row["dhash_hex"], cls_out.dhash_hex) <= DHASH_MAX_HAMMING:
            is_visual_dup = True

    should_notify = (
        llm.is_bird
        and final_confidence >= min_conf
        and not is_visual_dup
        and (now - last_same_species) >= COOLDOWN_SEC
    )

    # DB connection is released BEFORE outbound APNs/Expo network I/O
    notified_ok = False
    if should_notify:
        notified_ok = await send_bird_push(
            verified_species, final_confidence, enriched_field_note, sighting_id, base_url
        )

    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO sightings (
                id, device_id, timestamp, image_path, thumb_path, trigger_reason, distance_mm,
                dhash_hex, taxon_class, classifier_species, classifier_confidence, top3_json,
                verified_species, is_bird, plumage_notes, behavior, field_note, seed_low,
                user_corrected_species, notified, favorite, user_notes
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, ?, 0, '')
            """,
            (
                sighting_id,
                x_device_id,
                now,
                f"/images/{sighting_id}.jpg",
                f"/thumbs/{sighting_id}.jpg",
                x_trigger,
                x_distance_mm,
                cls_out.dhash_hex,
                cls_out.taxon_class,
                cls_out.top_species,
                final_confidence,
                json.dumps(cls_out.top3),
                verified_species,
                1,
                llm.plumage_notes,
                llm.behavior,
                enriched_field_note,
                int(llm.seed_tray_low),
                int(notified_ok),
            ),
        )

    return {
        "status": "ok",
        "accepted": True,
        "sighting_id": sighting_id,
        "species": verified_species,
        "is_bird": True,
        "confidence": final_confidence,
        "interposed": decision["interposed"],
        "summary": decision["summary"],
        "notified": notified_ok,
        "cooldown_sec": cooldown_sec,
        "ota_url": ota_url,
    }


class HeartbeatPayload(BaseModel):
    device_id: str
    battery_mv: int
    rssi: int
    fw_version: str = "unknown"
    boot_count: int = 0
    battery_valid: Optional[bool] = None
    solar_charging: Optional[bool] = None
    raw_d3_mv: int = 0


@app.post("/api/v1/feeder/heartbeat")
def feeder_heartbeat(
    payload: HeartbeatPayload,
    request: Request,
    x_api_key: str = Header(default=""),
):
    _check_api_key(x_api_key)
    now = int(time.time())
    base_url = PUBLIC_BASE_URL or str(request.base_url).rstrip("/")

    bat_valid = (
        bool(payload.battery_valid)
        if payload.battery_valid is not None
        else (2800 <= payload.battery_mv <= 4450)
    )
    solar_chg = (
        bool(payload.solar_charging)
        if payload.solar_charging is not None
        else (bat_valid and payload.battery_mv >= 4120)
    )

    with get_conn() as conn:
        row = conn.execute(
            "SELECT snapshot_requested, cooldown_sec FROM feeder_status WHERE device_id=?",
            (payload.device_id,),
        ).fetchone()
        snap_req = bool(row["snapshot_requested"]) if row else False
        cooldown = row["cooldown_sec"] if row else 30

        conn.execute(
            """
            INSERT INTO feeder_status(device_id, last_seen, battery_mv, battery_valid, solar_charging, raw_d3_mv, rssi, fw_version, boot_count, snapshot_requested)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(device_id) DO UPDATE SET
                last_seen=excluded.last_seen,
                battery_mv=excluded.battery_mv,
                battery_valid=excluded.battery_valid,
                solar_charging=excluded.solar_charging,
                raw_d3_mv=excluded.raw_d3_mv,
                rssi=excluded.rssi,
                fw_version=excluded.fw_version,
                boot_count=excluded.boot_count
            """,
            (
                payload.device_id,
                now,
                payload.battery_mv,
                int(bat_valid),
                int(solar_chg),
                int(payload.raw_d3_mv or 0),
                payload.rssi,
                payload.fw_version,
                payload.boot_count,
                int(snap_req),
            ),
        )

    return {
        "snapshot_requested": snap_req,
        "cooldown_sec": cooldown,
        "ota_url": _resolve_ota_url(payload.fw_version, base_url, payload.battery_mv),
    }


# ============================================================================
# MOBILE & WEB APP ENDPOINTS (FEED, LIFELIST, ANALYTICS, SETTINGS, PUSH)
# ============================================================================
@app.get("/api/v1/sightings")
def list_sightings(limit: int = 50, only_birds: bool = False):
    query = "SELECT * FROM sightings "
    if only_birds:
        query += "WHERE is_bird = 1 "
    query += "ORDER BY timestamp DESC LIMIT ?"
    with get_conn() as conn:
        rows = conn.execute(query, (limit,)).fetchall()
    return [dict(r) for r in rows]


class SightingUpdatePayload(BaseModel):
    species: Optional[str] = None
    favorite: Optional[bool] = None
    user_notes: Optional[str] = None


@app.patch("/api/v1/sightings/{sighting_id}")
def update_sighting(
    sighting_id: str,
    body: SightingUpdatePayload,
    request: Request,
    x_api_key: str = Header(default=""),
):
    user = _require_auth_or_api_key(request, x_api_key)
    updates = []
    params = []
    if body.species is not None:
        updates.append("user_corrected_species=?, is_bird=1")
        params.append(body.species.strip())
    if body.favorite is not None:
        updates.append("favorite=?")
        params.append(int(body.favorite))
    if body.user_notes is not None:
        updates.append("user_notes=?")
        params.append(body.user_notes.strip())
    if not updates:
        return {"status": "noop"}
    with get_conn() as conn:
        existing = conn.execute(
            "SELECT owner_user_id FROM sightings WHERE id=?",
            (sighting_id,),
        ).fetchone()
        if not existing:
            raise HTTPException(status_code=404, detail="Sighting not found")
        owner = (existing["owner_user_id"] or "").strip()
        if user and owner and owner != user["id"]:
            raise HTTPException(status_code=403, detail="Not authorized to modify another user's sighting.")
        params.append(sighting_id)
        conn.execute(f"UPDATE sightings SET {', '.join(updates)} WHERE id=?", params)
    return {"status": "updated"}


@app.delete("/api/v1/sightings/{sighting_id}")
def delete_sighting(
    sighting_id: str,
    request: Request,
    x_api_key: str = Header(default=""),
):
    user = _require_auth_or_api_key(request, x_api_key)
    with get_conn() as conn:
        row = conn.execute(
            "SELECT image_path, thumb_path, audio_path, owner_user_id FROM sightings WHERE id=?",
            (sighting_id,),
        ).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Sighting not found")
        owner = (row["owner_user_id"] or "").strip()
        if user and owner and owner != user["id"]:
            raise HTTPException(status_code=403, detail="Not authorized to delete another user's sighting.")
        conn.execute("DELETE FROM sightings WHERE id=?", (sighting_id,))
    safe_id = Path(sighting_id).name
    (IMG_DIR / f"{safe_id}.jpg").unlink(missing_ok=True)
    (THUMB_DIR / f"{safe_id}.jpg").unlink(missing_ok=True)
    for ext in ("m4a", "wav", "mp3", "aac"):
        (AUDIO_DIR / f"{safe_id}.{ext}").unlink(missing_ok=True)
    return {"status": "deleted"}


@app.get("/api/v1/lifelist")
def get_lifelist():
    with get_conn() as conn:
        rows = conn.execute(
            """
            WITH grouped AS (
                SELECT COALESCE(user_corrected_species, verified_species) AS species,
                       COUNT(*) AS visits,
                       SUM(CASE WHEN COALESCE(media_type, 'photo') = 'photo' THEN 1 ELSE 0 END) AS seen_count,
                       SUM(CASE WHEN COALESCE(media_type, 'photo') = 'audio' THEN 1 ELSE 0 END) AS heard_count,
                       MIN(timestamp) AS first_seen,
                       MAX(timestamp) AS last_seen,
                       MAX(classifier_confidence) AS best_confidence,
                       SUM(COALESCE(favorite, 0)) AS favorites
                FROM sightings
                WHERE is_bird = 1
                GROUP BY COALESCE(user_corrected_species, verified_species)
            )
            SELECT g.species,
                   g.visits,
                   g.seen_count,
                   g.heard_count,
                   g.first_seen,
                   g.last_seen,
                   g.best_confidence,
                   g.favorites,
                   (SELECT s2.image_path FROM sightings s2
                    WHERE s2.is_bird = 1
                      AND COALESCE(s2.media_type, 'photo') = 'photo'
                      AND COALESCE(s2.user_corrected_species, s2.verified_species) = g.species
                    ORDER BY s2.classifier_confidence DESC, s2.timestamp DESC LIMIT 1) AS best_image,
                   (SELECT s3.audio_path FROM sightings s3
                    WHERE s3.is_bird = 1
                      AND COALESCE(s3.media_type, 'photo') = 'audio'
                      AND COALESCE(s3.user_corrected_species, s3.verified_species) = g.species
                    ORDER BY s3.timestamp DESC LIMIT 1) AS latest_audio
            FROM grouped g
            ORDER BY g.visits DESC, g.last_seen DESC
            """
        ).fetchall()
    return [dict(r) for r in rows]


# ============================================================================
# ON-THE-GO BIRD SONG AUDIO CAPTURE & IDENTIFICATION
# ============================================================================
@app.post("/api/v1/audio/identify")
async def identify_bird_audio(
    request: Request,
    hint_species: str = "",
    region: str = "USA / NC",
):
    """Identifies a recorded bird song/call (m4a/wav) using Gemini 2.5 Flash or graceful fallback."""
    audio_bytes = await _read_bounded_body(request)
    if len(audio_bytes) < 256 or not _is_valid_audio_bytes(audio_bytes):
        raise HTTPException(status_code=400, detail="Audio clip is empty, too short, or invalid audio format.")
    content_type = (request.headers.get("content-type") or "audio/mp4").split(";")[0].strip()
    if not content_type.startswith("audio/"):
        content_type = "audio/mp4"

    result = analyze_bird_audio_with_llm(
        audio_bytes=audio_bytes,
        mime_type=content_type,
        hint_species=hint_species,
        region_hint=region,
    )
    return {
        "status": "ok",
        "is_bird_sound": result.is_bird_sound,
        "species": result.species,
        "confidence": round(float(result.confidence), 3),
        "vocalization_type": result.vocalization_type,
        "field_note": result.field_note,
        "top3": [{"species": c.species, "confidence": round(float(c.confidence), 3)} for c in result.top3],
    }


@app.post("/api/v1/audio/sightings")
async def create_audio_sighting(
    request: Request,
    species: str = "",
    confidence: float = 0.88,
    duration_sec: float = 0.0,
    vocalization_type: str = "Field Recording",
    field_note: str = "",
    user_notes: str = "",
    location_label: str = "On the Go",
    device_id: str = "iphone-field-mic",
):
    """Saves an on-the-go bird song recording straight to Sightings & Life List."""
    audio_bytes = await _read_bounded_body(request)
    if len(audio_bytes) < 128 or not _is_valid_audio_bytes(audio_bytes):
        raise HTTPException(status_code=400, detail="Audio clip is empty, too short, or invalid audio format.")

    content_type = (request.headers.get("content-type") or "audio/mp4").split(";")[0].strip()
    ext = "wav" if "wav" in content_type else "m4a"
    sighting_id = f"aud-{uuid.uuid4().hex[:10]}"
    audio_file = AUDIO_DIR / f"{sighting_id}.{ext}"
    audio_file.write_bytes(audio_bytes)

    resolved_species = species.strip()
    resolved_conf = max(0.0, min(1.0, float(confidence)))
    resolved_note = field_note.strip()
    resolved_behavior = vocalization_type.strip() or "Field Recording"
    top3 = []

    if not resolved_species:
        ai = analyze_bird_audio_with_llm(
            audio_bytes=audio_bytes,
            mime_type=content_type if content_type.startswith("audio/") else "audio/mp4",
        )
        resolved_species = ai.species
        resolved_conf = float(ai.confidence)
        resolved_behavior = ai.vocalization_type
        resolved_note = resolved_note or ai.field_note
        top3 = [{"species": c.species, "confidence": round(float(c.confidence), 3)} for c in ai.top3]
    else:
        top3 = [{"species": resolved_species, "confidence": round(resolved_conf, 3)}]

    if not resolved_note:
        resolved_note = f"Captured bird song on the go ({location_label})."

    now = int(time.time())
    audio_url = f"/audio/{sighting_id}.{ext}"
    user = get_current_user(request)
    owner_id = user["id"] if user else ""
    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO sightings (
                id, device_id, timestamp, image_path, thumb_path, trigger_reason, distance_mm,
                dhash_hex, taxon_class, classifier_species, classifier_confidence, top3_json,
                verified_species, is_bird, plumage_notes, behavior, field_note, seed_low,
                user_corrected_species, notified, favorite, user_notes,
                media_type, audio_path, audio_duration_sec, location_label, owner_user_id
            ) VALUES (?, ?, ?, '', '', 'audio_field_catch', 0, '', 'aves', ?, ?, ?, ?, 1,
                      ?, ?, ?, 0, NULL, 0, 0, ?, 'audio', ?, ?, ?, ?)
            """,
            (
                sighting_id,
                device_id,
                now,
                resolved_species,
                resolved_conf,
                json.dumps(top3),
                resolved_species,
                f"Acoustic capture ({resolved_behavior})",
                resolved_behavior,
                resolved_note,
                user_notes.strip(),
                audio_url,
                float(duration_sec),
                location_label.strip() or "On the Go",
                owner_id,
            ),
        )

    return {
        "status": "ok",
        "sighting_id": sighting_id,
        "species": resolved_species,
        "confidence": round(resolved_conf, 3),
        "media_type": "audio",
        "audio_path": audio_url,
        "audio_duration_sec": float(duration_sec),
        "location_label": location_label.strip() or "On the Go",
    }


# ============================================================================
# PHONE CAMERA / WEB UPLOAD BIRD PHOTO CAPTURE & CLASSIFICATION
# ============================================================================
@app.post("/api/v1/mobile/photo")
async def capture_mobile_bird_photo(
    request: Request,
    species: str = "",
    user_notes: str = "",
    location_label: str = "Phone Camera",
    force: bool = False,
    device_id: str = "iphone-camera",
):
    """Classifies a bird photo taken with the user's phone camera (or web upload) and adds it to Feed & Life List."""
    if not get_flag("phone_camera_capture"):
        raise HTTPException(status_code=403, detail="Phone camera bird capture is disabled by feature flag.")

    img_bytes = await _read_bounded_body(request)
    if len(img_bytes) < 500 or not _is_valid_image_bytes(img_bytes):
        raise HTTPException(status_code=400, detail="Photo payload is empty or invalid image format.")

    now = int(time.time())
    sighting_id = f"cam-{uuid.uuid4().hex[:10]}"
    img_path = IMG_DIR / f"{sighting_id}.jpg"
    thumb_path = THUMB_DIR / f"{sighting_id}.jpg"
    img_path.write_bytes(img_bytes)

    cls_out = classifier.predict(img_bytes, img_path, thumb_path)
    needs_interpose = cls_out.confidence < AUTO_PASS_CONFIDENCE or cls_out.suspected_non_bird
    llm = analyze_with_llm(img_bytes, cls_out, require_interpose=needs_interpose)
    decision = evaluate_bird_decision(
        cls_out,
        llm,
        min_conf=DEFAULT_MIN_CONFIDENCE,
        auto_pass_conf=AUTO_PASS_CONFIDENCE,
    )
    user = get_current_user(request)
    owner_id = user["id"] if user else ""

    final_species = species.strip() or decision["species"]
    final_confidence = float(decision["confidence"])
    is_override = bool(species.strip())
    min_conf = DEFAULT_MIN_CONFIDENCE

    if not force and not is_override and not decision["accepted"]:
        return {
            "status": "needs_confirmation",
            "accepted": False,
            "sighting_id": sighting_id,
            "species": final_species,
            "confidence": final_confidence,
            "threshold": min_conf,
            "top3": cls_out.top3,
            "field_note": llm.field_note,
            "plumage_notes": llm.plumage_notes,
            "preview_url": f"/images/{sighting_id}.jpg",
            "message": decision["summary"],
        }

    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO sightings (
                id, device_id, timestamp, image_path, thumb_path, trigger_reason, distance_mm,
                dhash_hex, taxon_class, classifier_species, classifier_confidence, top3_json,
                verified_species, is_bird, plumage_notes, behavior, field_note, seed_low,
                user_corrected_species, notified, favorite, user_notes,
                media_type, audio_path, audio_duration_sec, location_label, owner_user_id
            ) VALUES (?, ?, ?, ?, ?, 'phone_camera', 0, ?, 'aves', ?, ?, ?, ?, 1,
                      ?, ?, ?, 0, ?, 0, 0, ?, 'photo', '', 0.0, ?, ?)
            """,
            (
                sighting_id,
                device_id,
                now,
                f"/images/{sighting_id}.jpg",
                f"/thumbs/{sighting_id}.jpg",
                cls_out.dhash_hex,
                cls_out.top_species,
                cls_out.confidence,
                json.dumps(cls_out.top3),
                final_species,
                llm.plumage_notes,
                llm.behavior or "Photographed in the field",
                llm.field_note or f"Captured with phone camera ({location_label}).",
                species.strip() or None,
                user_notes.strip(),
                location_label.strip() or "Phone Camera",
                owner_id,
            ),
        )

    return {
        "status": "ok",
        "accepted": True,
        "sighting_id": sighting_id,
        "species": final_species,
        "confidence": cls_out.confidence,
        "top3": cls_out.top3,
        "field_note": llm.field_note,
        "image_path": f"/images/{sighting_id}.jpg",
        "location_label": location_label.strip() or "Phone Camera",
    }


@app.get("/api/v1/analytics")
def get_analytics(device_id: str = "feeder-01"):
    hours = [0] * 24
    days_seen = set()
    with get_conn() as conn:
        rows = conn.execute(
            "SELECT timestamp, favorite FROM sightings WHERE is_bird = 1"
        ).fetchall()
        unique_species = conn.execute(
            "SELECT COUNT(DISTINCT COALESCE(user_corrected_species, verified_species)) FROM sightings WHERE is_bird = 1"
        ).fetchone()[0]
        dev = conn.execute(
            "SELECT rejected_count, min_confidence FROM feeder_status WHERE device_id=?",
            (device_id,),
        ).fetchone()

    favs = 0
    for r in rows:
        dt = datetime.fromtimestamp(r["timestamp"])
        hours[dt.hour] += 1
        days_seen.add(dt.date())
        if r["favorite"]:
            favs += 1

    return {
        "total_visits": len(rows),
        "unique_species": unique_species,
        "favorites_count": favs,
        "active_days": len(days_seen),
        "rejected_count": dev["rejected_count"] if dev else 0,
        "min_confidence": float(dev["min_confidence"]) if (dev and dev["min_confidence"] is not None) else DEFAULT_MIN_CONFIDENCE,
        "hourly_histogram": hours,
    }


@app.get("/api/v1/feeder/latest/{device_id}.jpg")
def get_latest_feeder_frame(device_id: str):
    """Returns the most recent raw JPEG uploaded by this feeder (even if below the 85% bird gate)."""
    target = _latest_frame_path(device_id)
    if not target.exists():
        raise HTTPException(status_code=404, detail="No camera frame received from this feeder yet.")
    return FileResponse(
        str(target),
        media_type="image/jpeg",
        headers={"Cache-Control": "no-store, max-age=0"},
    )


@app.get("/api/v1/feeder/latest.jpg")
def get_latest_any_feeder_frame():
    """Returns the most recent raw JPEG uploaded by any feeder."""
    target = IMG_DIR / "latest_any.jpg"
    if not target.exists():
        raise HTTPException(status_code=404, detail="No camera frame received from any feeder yet.")
    return FileResponse(
        str(target),
        media_type="image/jpeg",
        headers={"Cache-Control": "no-store, max-age=0"},
    )


def _compute_power_fields(row_dict: dict) -> dict:
    mv = int(row_dict.get("battery_mv") or 0)
    raw_d3 = int(row_dict.get("raw_d3_mv") or 0)
    bat_valid = bool(row_dict.get("battery_valid")) or (2800 <= mv <= 4450)
    solar_chg = bool(row_dict.get("solar_charging")) and bat_valid
    pct = max(0, min(100, int((mv - 3300) / 900 * 100))) if bat_valid and mv > 0 else 0
    power_state = "solar_charging" if solar_chg else ("battery" if bat_valid else "usb")
    return {
        "battery_mv": mv,
        "battery_pct": pct,
        "battery_valid": bat_valid,
        "solar_charging": solar_chg,
        "raw_d3_mv": raw_d3,
        "power_state": power_state,
    }


@app.get("/api/v1/feeder/active")
def get_active_feeder():
    """Auto-discovers the most recently active feeder so web & app never rely on hardcoded 'feeder-01'."""
    with get_conn() as conn:
        row = conn.execute(
            "SELECT * FROM feeder_status ORDER BY last_seen DESC LIMIT 1"
        ).fetchone()
        if not row:
            any_latest = (IMG_DIR / "latest_any.jpg").exists()
            return {
                "device_id": "feeder-01",
                "online": False,
                "battery_mv": 0,
                "battery_pct": 0,
                "battery_valid": False,
                "solar_charging": False,
                "raw_d3_mv": 0,
                "power_state": "usb",
                "rssi": 0,
                "fw_version": "unknown",
                "last_seen": 0,
                "snapshot_requested": False,
                "seed_low": False,
                "min_confidence": DEFAULT_MIN_CONFIDENCE,
                "rejected_count": 0,
                "cooldown_sec": 30,
                "country_iso3": "USA",
                "admin1_region": "NC",
                "has_latest_frame": any_latest,
                "latest_image_url": "/api/v1/feeder/latest.jpg" if any_latest else "",
            }
        dev_id = row["device_id"]
        low_row = conn.execute(
            "SELECT seed_low FROM sightings WHERE device_id=? ORDER BY timestamp DESC LIMIT 1",
            (dev_id,),
        ).fetchone()
    row_dict = dict(row)
    has_frame = _latest_frame_path(dev_id).exists()
    return {
        **row_dict,
        **_compute_power_fields(row_dict),
        "online": (int(time.time()) - (row["last_seen"] or 0)) < 3600,
        "seed_low": bool(low_row["seed_low"]) if low_row else False,
        "has_latest_frame": has_frame,
        "latest_image_url": f"/api/v1/feeder/latest/{dev_id}.jpg" if has_frame else "",
    }


@app.get("/api/v1/feeder/status/{device_id}")
def get_feeder_status(device_id: str):
    with get_conn() as conn:
        row = conn.execute(
            "SELECT * FROM feeder_status WHERE device_id=?", (device_id,)
        ).fetchone()
        low_row = conn.execute(
            "SELECT seed_low FROM sightings WHERE device_id=? ORDER BY timestamp DESC LIMIT 1",
            (device_id,),
        ).fetchone()
    has_frame = _latest_frame_path(device_id).exists()
    if not row:
        return {
            "device_id": device_id,
            "online": False,
            "battery_mv": 0,
            "battery_pct": 0,
            "battery_valid": False,
            "solar_charging": False,
            "raw_d3_mv": 0,
            "power_state": "usb",
            "rssi": 0,
            "fw_version": "unknown",
            "snapshot_requested": False,
            "seed_low": False,
            "min_confidence": DEFAULT_MIN_CONFIDENCE,
            "rejected_count": 0,
            "cooldown_sec": 30,
            "country_iso3": "USA",
            "admin1_region": "NC",
            "has_latest_frame": has_frame,
            "latest_image_url": f"/api/v1/feeder/latest/{device_id}.jpg" if has_frame else "",
        }
    row_dict = dict(row)
    return {
        **row_dict,
        **_compute_power_fields(row_dict),
        "online": (int(time.time()) - row["last_seen"]) < 3600,
        "seed_low": bool(low_row["seed_low"]) if low_row else False,
        "has_latest_frame": has_frame,
        "latest_image_url": f"/api/v1/feeder/latest/{device_id}.jpg" if has_frame else "",
    }


@app.get("/api/v1/feeders")
def list_local_feeders(request: Request, x_api_key: str = Header(default="")):
    """Lists ONLY feeders registered on this local LAN hub."""
    _assert_local_network_client(request, x_api_key)
    now = int(time.time())
    with get_conn() as conn:
        rows = conn.execute("SELECT * FROM feeder_status ORDER BY last_seen DESC").fetchall()
    out = []
    for row in rows:
        row_dict = dict(row)
        out.append({
            **row_dict,
            **_compute_power_fields(row_dict),
            "online": (now - row["last_seen"]) < 3600,
        })
    return out


@app.post("/api/v1/feeder/check/{device_id}")
def request_remote_check(
    device_id: str,
    request: Request,
    x_api_key: str = Header(default=""),
):
    _assert_local_network_client(request, x_api_key)
    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO feeder_status(device_id, snapshot_requested)
            VALUES (?, 1)
            ON CONFLICT(device_id) DO UPDATE SET snapshot_requested=1
            """,
            (device_id,),
        )
    return {"status": "queued", "message": "Feeder will snap a live photo on its next wake."}


class DeviceSettingsPayload(BaseModel):
    cooldown_sec: int = 30
    country_iso3: str = "USA"
    admin1_region: str = "NC"
    notify_squirrels: bool = False
    min_confidence: float = 0.85


@app.patch("/api/v1/feeder/settings/{device_id}")
def update_device_settings(
    device_id: str,
    body: DeviceSettingsPayload,
    request: Request,
    x_api_key: str = Header(default=""),
):
    _assert_local_network_client(request, x_api_key)
    clamped_conf = max(0.50, min(0.99, float(body.min_confidence)))
    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO feeder_status(device_id, cooldown_sec, country_iso3, admin1_region, notify_squirrels, min_confidence)
            VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(device_id) DO UPDATE SET
                cooldown_sec=excluded.cooldown_sec,
                country_iso3=excluded.country_iso3,
                admin1_region=excluded.admin1_region,
                notify_squirrels=excluded.notify_squirrels,
                min_confidence=excluded.min_confidence
            """,
            (
                device_id,
                max(10, min(600, body.cooldown_sec)),
                body.country_iso3.upper()[:3],
                body.admin1_region.upper()[:8],
                int(body.notify_squirrels),
                clamped_conf,
            ),
        )
    return {"status": "updated", "min_confidence": clamped_conf}


class PushTokenPayload(BaseModel):
    token: str
    platform: str = "ios"
    token_type: str = "apns"  # "apns" | "expo"
    apns_env: str = "production"  # "development" | "production"
    quiet_start_hour: int = 22
    quiet_end_hour: int = 6


@app.post("/api/v1/push/register")
def register_push(payload: PushTokenPayload, request: Request):
    user = get_current_user(request)
    uid = user["id"] if user else ""
    now = int(time.time())
    token_type = payload.token_type if payload.token_type in ("apns", "expo") else ("expo" if payload.token.startswith("ExponentPushToken") else "apns")
    apns_env = "development" if payload.apns_env == "development" else "production"
    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO push_tokens(token, platform, quiet_start_hour, quiet_end_hour, user_id, token_type, apns_env, updated_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(token) DO UPDATE SET
                platform=excluded.platform,
                quiet_start_hour=excluded.quiet_start_hour,
                quiet_end_hour=excluded.quiet_end_hour,
                user_id=COALESCE(NULLIF(excluded.user_id, ''), push_tokens.user_id),
                token_type=excluded.token_type,
                apns_env=excluded.apns_env,
                updated_at=excluded.updated_at
            """,
            (payload.token.strip(), payload.platform, payload.quiet_start_hour, payload.quiet_end_hour, uid, token_type, apns_env, now),
        )
    return {"status": "registered", "token_type": token_type, "apns_env": apns_env, "apns_configured": is_apns_configured()}


class PushTestPayload(BaseModel):
    species: str = "Northern Cardinal"
    confidence: float = 0.94
    field_note: str = "Test bird alert from your AvianLens S3 feeder!"


@app.post("/api/v1/push/test")
async def trigger_test_push(
    request: Request,
    body: Optional[PushTestPayload] = None,
    x_api_key: str = Header(default=""),
):
    user = _require_auth_or_api_key(request, x_api_key)
    payload = body or PushTestPayload()
    base_url = PUBLIC_BASE_URL or str(request.base_url).rstrip("/")
    sent = await send_bird_push(
        species=payload.species,
        confidence=payload.confidence,
        field_note=payload.field_note,
        sighting_id="sample-cardinal",
        base_url=base_url,
        user_id=user["id"] if user else None,
        thumb_url=f"{base_url}/static/samples/cardinal.jpg",
        include_anonymous=(user is None),
    )
    return {
        "status": "sent" if sent else "not_sent",
        "sent": sent,
        "apns_configured": is_apns_configured(),
        "detail": (
            "Push notification dispatched!"
            if sent
            else ("APNs key not configured on server yet (set APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY)." if not is_apns_configured() else "No active device token or currently in quiet hours.")
        ),
    }
