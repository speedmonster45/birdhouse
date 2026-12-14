from __future__ import annotations

import json
import os
import time
import uuid
from pathlib import Path
from typing import Optional

import httpx
from dotenv import load_dotenv
from fastapi import FastAPI, Header, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, HTMLResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

from app.classifier import (
    GoogleBirdClassifier,
    analyze_with_llm,
    hamming_distance_hex,
)
from app.db import IMG_DIR, OTA_DIR, THUMB_DIR, get_conn, init_db

load_dotenv()

API_KEY = os.getenv("FEEDER_API_KEY", "dev-feeder-key")
PUBLIC_BASE_URL = os.getenv("PUBLIC_BASE_URL", "").rstrip("/")
MIN_CONFIDENCE = float(os.getenv("MIN_BIRD_CONFIDENCE", "0.40"))
COOLDOWN_SEC = int(os.getenv("NOTIFY_COOLDOWN_SEC", "180"))
DHASH_MAX_HAMMING = int(os.getenv("DHASH_MAX_HAMMING", "8"))
OTA_TARGET_VERSION = os.getenv("OTA_TARGET_VERSION", "").strip()

init_db()
classifier = GoogleBirdClassifier()

app = FastAPI(title="AvianLens S3 Smart Bird Feeder API", version="1.0.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)
app.mount("/images", StaticFiles(directory=str(IMG_DIR)), name="images")
app.mount("/thumbs", StaticFiles(directory=str(THUMB_DIR)), name="thumbs")


def _check_api_key(x_api_key: str) -> None:
    if x_api_key != API_KEY:
        raise HTTPException(status_code=401, detail="Invalid API key")


def _resolve_ota_url(current_fw: str, base_url: str) -> Optional[str]:
    if not OTA_TARGET_VERSION or current_fw == OTA_TARGET_VERSION:
        return None
    ota_file = OTA_DIR / f"{OTA_TARGET_VERSION}.bin"
    if ota_file.exists():
        return f"{base_url}/api/v1/ota/{OTA_TARGET_VERSION}.bin"
    return None


async def send_bird_push(
    species: str,
    confidence: float,
    field_note: str,
    sighting_id: str,
    base_url: str,
) -> bool:
    now_hour = time.localtime().tm_hour
    with get_conn() as conn:
        tokens = conn.execute(
            "SELECT token, quiet_start_hour, quiet_end_hour FROM push_tokens"
        ).fetchall()

    thumb_url = f"{base_url}/thumbs/{sighting_id}.jpg"
    messages = []
    for row in tokens:
        q_start, q_end = row["quiet_start_hour"], row["quiet_end_hour"]
        in_quiet = (
            (now_hour >= q_start or now_hour < q_end)
            if q_start > q_end
            else (q_start <= now_hour < q_end)
        )
        if in_quiet:
            continue
        messages.append(
            {
                "to": row["token"],
                "sound": "default",
                "priority": "high",
                "mutableContent": True,
                "title": f"Bird Spotted: {species}",
                "body": f"{int(confidence * 100)}% match • {field_note}",
                "richContent": {"image": thumb_url},
                "data": {
                    "type": "bird_sighting",
                    "sighting_id": sighting_id,
                    "species": species,
                    "image_url": thumb_url,
                },
            }
        )

    if not messages:
        return False

    try:
        async with httpx.AsyncClient(timeout=8.0) as client:
            resp = await client.post("https://exp.host/--/api/v2/push/send", json=messages)
            return resp.status_code == 200
    except Exception:
        return False


# ============================================================================
# LIVE MOBILE/DESKTOP WEB APP DASHBOARD (GET /)
# Zero-install app view: Sighting Feed, Life List, Telemetry, Manual ID Edit
# ============================================================================
@app.get("/", response_class=HTMLResponse)
def web_app_dashboard():
    return """<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>AvianLens S3 — Backyard Bird Feeder</title>
<style>
  :root { --bg:#F5F5F0; --dark:#1D1F22; --accent:#D95D39; --card:#FFFFFF; --muted:#666; }
  * { box-sizing:border-box; }
  body { margin:0; font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif; background:var(--bg); color:var(--dark); padding-bottom:74px; }
  header { background:var(--dark); color:#fff; padding:16px 18px; position:sticky; top:0; z-index:10; display:flex; justify-content:space-between; align-items:center; }
  header h1 { margin:0; font-size:19px; }
  header .sub { font-size:12px; color:#A9B0B8; margin-top:2px; }
  main { max-width:640px; margin:0 auto; padding:14px; }
  .card { background:var(--card); border-radius:14px; overflow:hidden; margin-bottom:14px; box-shadow:0 2px 10px rgba(0,0,0,.05); }
  .card img { width:100%; max-height:360px; object-fit:cover; display:block; background:#181818; }
  .pad { padding:14px; }
  .row { display:flex; justify-content:space-between; align-items:center; gap:8px; }
  .species { font-size:18px; font-weight:700; }
  .badge { background:#E8F5E9; color:#2E7D32; padding:3px 9px; border-radius:999px; font-size:12px; font-weight:700; }
  .meta { font-size:12px; color:var(--muted); margin:4px 0 8px; }
  .note { font-size:14px; line-height:1.4; margin:4px 0; }
  .btn { background:var(--accent); color:#fff; border:0; border-radius:9px; padding:11px 16px; font-weight:700; font-size:14px; cursor:pointer; width:100%; margin-top:10px; }
  .btn-sm { background:transparent; color:var(--accent); border:0; padding:6px 0; font-weight:700; font-size:12px; cursor:pointer; }
  .btn-dark { background:#2E3136; }
  .empty { text-align:center; padding:40px 18px; color:var(--muted); }
  nav { position:fixed; bottom:0; left:0; right:0; background:#fff; border-top:1px solid #E2E2DC; display:flex; }
  nav button { flex:1; border:0; background:none; padding:14px 6px; font-size:12px; font-weight:700; color:#888; cursor:pointer; }
  nav button.active { color:var(--accent); }
  .stat { font-size:15px; padding:6px 0; border-bottom:1px solid #F0F0EC; display:flex; justify-content:space-between; }
  .hidden { display:none; }
  a.btn-link { display:block; text-align:center; text-decoration:none; }
</style></head>
<body>
<header>
  <div>
    <h1>AvianLens S3</h1>
    <div class="sub" id="hdr-status">Loading feeder status...</div>
  </div>
  <button onclick="refreshAll()" style="background:#2E3136;color:#fff;border:0;padding:8px 12px;border-radius:8px;font-weight:700;cursor:pointer;">Refresh</button>
</header>

<main>
  <section id="tab-feed"></section>
  <section id="tab-lifelist" class="hidden"></section>
  <section id="tab-health" class="hidden"></section>
</main>

<nav>
  <button id="nav-feed" class="active" onclick="showTab('feed')">FEED</button>
  <button id="nav-lifelist" onclick="showTab('lifelist')">LIFE LIST</button>
  <button id="nav-health" onclick="showTab('health')">FEEDER &amp; SETUP</button>
</nav>

<script>
const DEVICE_ID = "feeder-01";
let currentTab = "feed";

function showTab(t) {
  currentTab = t;
  for (const name of ["feed", "lifelist", "health"]) {
    document.getElementById("tab-" + name).classList.toggle("hidden", name !== t);
    document.getElementById("nav-" + name).classList.toggle("active", name === t);
  }
}

async function editSpecies(id, current) {
  const next = prompt("Enter corrected bird species name:", current);
  if (!next || !next.trim()) return;
  await fetch("/api/v1/sightings/" + id, {
    method: "PATCH",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ species: next.trim() })
  });
  refreshAll();
}

async function requestSnap() {
  await fetch("/api/v1/feeder/check/" + DEVICE_ID, { method: "POST" });
  alert("Snapshot queued for feeder's next wake (or click 'Snap & Classify Now' on the ESP32 bench page!).");
  refreshAll();
}

async function refreshAll() {
  try {
    const [sightings, lifelist, st] = await Promise.all([
      fetch("/api/v1/sightings").then(r => r.json()),
      fetch("/api/v1/lifelist").then(r => r.json()),
      fetch("/api/v1/feeder/status/" + DEVICE_ID).then(r => r.json())
    ]);

    document.getElementById("hdr-status").textContent = st.last_seen
      ? `${st.online ? "Online" : "Idle"} • Bat ${st.battery_pct}% • ${st.rssi} dBm • v${st.fw_version}`
      : "Waiting for first upload from ESP32-S3...";

    const feedEl = document.getElementById("tab-feed");
    if (!sightings.length) {
      feedEl.innerHTML = `<div class="card empty">
        <h3>No photos captured yet</h3>
        <p>Join <b>AvianLens-Setup-*</b> Wi-Fi on your phone (password <code>BIRD-2026</code>), open <code>http://192.168.4.1</code>, and point the feeder at this server URL: <code>${location.origin}</code>.</p>
        <a class="btn btn-link" href="/setup">Open BLE Wi-Fi Setup Page</a>
      </div>`;
    } else {
      feedEl.innerHTML = sightings.map(s => {
        const name = s.user_corrected_species || s.verified_species || "Unknown";
        const pct = Math.round((s.classifier_confidence || 0) * 100);
        const dt = new Date(s.timestamp * 1000).toLocaleString();
        return `<div class="card">
          <a href="${s.image_path}" target="_blank"><img src="${s.image_path}" alt="${name}"></a>
          <div class="pad">
            <div class="row"><span class="species">${name}</span><span class="badge">${pct}%</span></div>
            <div class="meta">${dt} • ${s.trigger_reason} ${s.distance_mm ? "• " + s.distance_mm + " mm" : ""}</div>
            <div class="note">${s.field_note || ""}</div>
            <button class="btn-sm" onclick="editSpecies('${s.id}', '${name.replace(/'/g, "")}')">Wrong species? Edit ID</button>
          </div>
        </div>`;
      }).join("");
    }

    const llEl = document.getElementById("tab-lifelist");
    llEl.innerHTML = lifelist.length
      ? lifelist.map(x => `<div class="card pad row"><span class="species">${x.species}</span><span class="meta">${x.visits} visits</span></div>`).join("")
      : `<div class="card empty">Your yard species Life List will populate automatically as birds visit.</div>`;

    document.getElementById("tab-health").innerHTML = `<div class="card pad">
      <h3 style="margin-top:0">Feeder Health &amp; Onboarding</h3>
      <div class="stat"><span>Status</span><b>${st.online ? "Online" : "Waiting / Sleeping"}</b></div>
      <div class="stat"><span>Battery</span><b>${st.battery_pct}% (${st.battery_mv || 0} mV)</b></div>
      <div class="stat"><span>Wi-Fi RSSI</span><b>${st.rssi || "--"} dBm</b></div>
      <div class="stat"><span>Firmware</span><b>v${st.fw_version || "unknown"}</b></div>
      <div class="stat"><span>Last Seen</span><b>${st.last_seen ? new Date(st.last_seen * 1000).toLocaleString() : "Never"}</b></div>
      <button class="btn" onclick="requestSnap()">Queue Remote Snapshot</button>
      <a class="btn btn-dark btn-link" href="/setup">Open BLE Wi-Fi Provisioning (/setup)</a>
    </div>`;
  } catch (e) {
    document.getElementById("hdr-status").textContent = "Server error: " + e;
  }
}

refreshAll();
setInterval(refreshAll, 5000);
</script></body></html>"""


# ============================================================================
# HEALTH, ZERO-XCODE WEB BLUETOOTH SETUP & OTA ENDPOINTS
# ============================================================================
@app.get("/health")
def health():
    return {"status": "ok", "version": "1.0.0"}


@app.get("/setup", response_class=HTMLResponse)
def web_ble_setup_page(request: Request):
    """Zero-Xcode Web Bluetooth provisioning page (Chrome on Mac/Android or Bluefy on iOS)."""
    default_api = PUBLIC_BASE_URL or str(request.base_url).rstrip("/")
    return f"""<!doctype html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>AvianLens S3 — BLE Wi-Fi Setup</title>
<style>
  body {{ font-family:-apple-system,BlinkMacSystemFont,sans-serif; background:#F5F5F0; margin:0; padding:18px; color:#1D1F22; }}
  .card {{ max-width:440px; margin:12px auto; background:#fff; padding:20px; border-radius:14px; box-shadow:0 2px 10px rgba(0,0,0,.06); }}
  h2 {{ margin-top:0; }} input,button {{ width:100%; padding:12px; margin:8px 0; box-sizing:border-box; border-radius:9px; font-size:15px; }}
  input {{ border:1px solid #d4d4ce; }} button {{ background:#D95D39; color:#fff; border:0; font-weight:700; cursor:pointer; }}
  pre {{ background:#1D1F22; color:#8CE99A; padding:12px; border-radius:9px; font-size:12px; white-space:pre-wrap; }}
  .hint {{ font-size:13px; color:#555; line-height:1.4; }}
</style></head>
<body><div class="card">
  <h2>AvianLens S3 — BLE Wi-Fi Setup</h2>
  <p class="hint">Works directly in <b>Chrome (Mac/Android)</b> or <b>Bluefy (iPhone)</b> — no Xcode build required. Hold a magnet on the rear cover 3 s first.</p>
  <input id="ssid" placeholder="Home 2.4 GHz Wi-Fi SSID" required>
  <input id="pass" type="password" placeholder="Wi-Fi Password">
  <input id="api" value="{default_api}" placeholder="Backend URL">
  <input id="key" value="{API_KEY}" placeholder="API Key">
  <input id="pop" value="BIRD-2026" placeholder="Proof-of-Possession PIN">
  <input id="dev" value="feeder-01" placeholder="Device ID">
  <button onclick="pairAndSend()">Connect Over Bluetooth LE & Provision</button>
  <pre id="log">Ready. Click button above to scan for AvianLens-XXXX...</pre>
  <p class="hint"><b>iPhone Safari Alternative:</b> Join Wi-Fi <code>AvianLens-Setup-XXXX</code> (password <code>BIRD-2026</code>) and open <code>http://192.168.4.1</code>.</p>
</div>
<script>
const SVC  = "7a9c1000-4b2e-4f8a-9c31-1e2d3f4a5b60";
const CFG  = "7a9c1001-4b2e-4f8a-9c31-1e2d3f4a5b60";
const STAT = "7a9c1002-4b2e-4f8a-9c31-1e2d3f4a5b60";
const log = (m) => {{ document.getElementById("log").textContent += "\\n" + m; }};
async function pairAndSend() {{
  try {{
    if (!navigator.bluetooth) {{ log("ERROR: Browser lacks Web Bluetooth. Use Chrome or iPhone SoftAP (192.168.4.1)."); return; }}
    log("Scanning for AvianLens-* ...");
    const dev = await navigator.bluetooth.requestDevice({{ filters: [{{ namePrefix: "AvianLens-" }}], optionalServices: [SVC] }});
    log("Connecting to " + dev.name + " ...");
    const srv = await dev.gatt.connect();
    const svc = await srv.getPrimaryService(SVC);
    const statChar = await svc.getCharacteristic(STAT);
    await statChar.startNotifications();
    statChar.addEventListener("characteristicvaluechanged", (e) => {{
      log("Feeder -> " + new TextDecoder().decode(e.target.value));
    }});
    const cfgChar = await svc.getCharacteristic(CFG);
    const payload = JSON.stringify({{
      pop: document.getElementById("pop").value.trim(),
      ssid: document.getElementById("ssid").value.trim(),
      pass: document.getElementById("pass").value,
      api_url: document.getElementById("api").value.trim().replace(/\\/$/, ""),
      api_key: document.getElementById("key").value.trim(),
      device_id: document.getElementById("dev").value.trim(),
    }});
    log("Sending Wi-Fi credentials...");
    await cfgChar.writeValue(new TextEncoder().encode(payload));
  }} catch (err) {{ log("ERROR: " + err); }}
}}
</script></body></html>"""


@app.get("/api/v1/ota/{filename}")
def download_ota(filename: str, x_api_key: str = Header(default="")):
    _check_api_key(x_api_key)
    safe_name = Path(filename).name
    target = OTA_DIR / safe_name
    if not target.exists():
        raise HTTPException(status_code=404, detail="OTA firmware binary not found")
    return FileResponse(str(target), media_type="application/octet-stream", filename=safe_name)


# ============================================================================
# ESP32-S3 INGEST & HEARTBEAT ENDPOINTS
# ============================================================================
@app.post("/api/v1/ingest")
async def ingest_frame(
    request: Request,
    x_api_key: str = Header(default=""),
    x_device_id: str = Header(default="feeder-01"),
    x_trigger: str = Header(default="bird_perch"),
    x_distance_mm: int = Header(default=0),
    x_battery_mv: int = Header(default=0),
    x_rssi: int = Header(default=0),
    x_fw_version: str = Header(default="unknown"),
):
    _check_api_key(x_api_key)
    img_bytes = await request.body()
    if len(img_bytes) < 500:
        raise HTTPException(status_code=400, detail="Empty or corrupt JPEG payload")

    now = int(time.time())
    sighting_id = uuid.uuid4().hex[:12]
    img_path = IMG_DIR / f"{sighting_id}.jpg"
    thumb_path = THUMB_DIR / f"{sighting_id}.jpg"
    img_path.write_bytes(img_bytes)

    base_url = PUBLIC_BASE_URL or str(request.base_url).rstrip("/")

    # Update telemetry & read device geofence / settings
    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO feeder_status(device_id, last_seen, battery_mv, rssi, fw_version, snapshot_requested)
            VALUES (?, ?, ?, ?, ?, 0)
            ON CONFLICT(device_id) DO UPDATE SET
                last_seen=excluded.last_seen,
                battery_mv=excluded.battery_mv,
                rssi=excluded.rssi,
                fw_version=excluded.fw_version,
                snapshot_requested=0
            """,
            (x_device_id, now, x_battery_mv, x_rssi, x_fw_version),
        )
        dev_row = conn.execute(
            "SELECT cooldown_sec, country_iso3, admin1_region FROM feeder_status WHERE device_id=?",
            (x_device_id,),
        ).fetchone()

    cooldown_sec = dev_row["cooldown_sec"] if dev_row else 30
    country = dev_row["country_iso3"] if dev_row else os.getenv("REGION_COUNTRY", "USA")
    admin1 = dev_row["admin1_region"] if dev_row else os.getenv("REGION_ADMIN1", "NC")
    ota_url = _resolve_ota_url(x_fw_version, base_url)

    # Tier 2A: Fast Google Vision Classifier (SpeciesNet or AIY LiteRT)
    cls_out = classifier.predict(img_bytes, img_path, thumb_path, country=country, admin1=admin1)

    if x_trigger != "manual_check" and (
        cls_out.taxon_class == "empty" or cls_out.confidence < MIN_CONFIDENCE
    ):
        return {
            "status": "ignored_low_confidence",
            "species": cls_out.top_species,
            "confidence": cls_out.confidence,
            "cooldown_sec": cooldown_sec,
            "ota_url": ota_url,
        }

    # Tier 2B: Optional Gemini 2.5 Flash verification & field notes
    llm = analyze_with_llm(img_bytes, cls_out)

    # Deduplication check: per-species cooldown AND visual dHash similarity
    should_notify = False
    with get_conn() as conn:
        last_same_species = (
            conn.execute(
                "SELECT MAX(timestamp) FROM sightings WHERE device_id=? AND verified_species=? AND is_bird=1 AND notified=1",
                (x_device_id, llm.verified_species),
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
            and not is_visual_dup
            and (now - last_same_species) >= COOLDOWN_SEC
        )

        notified_ok = False
        if should_notify:
            notified_ok = await send_bird_push(
                llm.verified_species, cls_out.confidence, llm.field_note, sighting_id, base_url
            )

        conn.execute(
            """
            INSERT INTO sightings (
                id, device_id, timestamp, image_path, thumb_path, trigger_reason, distance_mm,
                dhash_hex, taxon_class, classifier_species, classifier_confidence, top3_json,
                verified_species, is_bird, plumage_notes, behavior, field_note, seed_low,
                user_corrected_species, notified
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, ?)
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
                cls_out.confidence,
                json.dumps(cls_out.top3),
                llm.verified_species,
                int(llm.is_bird),
                llm.plumage_notes,
                llm.behavior,
                llm.field_note,
                int(llm.seed_tray_low),
                int(notified_ok),
            ),
        )

    return {
        "status": "ok",
        "sighting_id": sighting_id,
        "species": llm.verified_species,
        "is_bird": llm.is_bird,
        "confidence": cls_out.confidence,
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


@app.post("/api/v1/feeder/heartbeat")
def feeder_heartbeat(
    payload: HeartbeatPayload,
    request: Request,
    x_api_key: str = Header(default=""),
):
    _check_api_key(x_api_key)
    now = int(time.time())
    base_url = PUBLIC_BASE_URL or str(request.base_url).rstrip("/")

    with get_conn() as conn:
        row = conn.execute(
            "SELECT snapshot_requested, cooldown_sec FROM feeder_status WHERE device_id=?",
            (payload.device_id,),
        ).fetchone()
        snap_req = bool(row["snapshot_requested"]) if row else False
        cooldown = row["cooldown_sec"] if row else 30

        conn.execute(
            """
            INSERT INTO feeder_status(device_id, last_seen, battery_mv, rssi, fw_version, boot_count, snapshot_requested)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(device_id) DO UPDATE SET
                last_seen=excluded.last_seen,
                battery_mv=excluded.battery_mv,
                rssi=excluded.rssi,
                fw_version=excluded.fw_version,
                boot_count=excluded.boot_count
            """,
            (
                payload.device_id,
                now,
                payload.battery_mv,
                payload.rssi,
                payload.fw_version,
                payload.boot_count,
                int(snap_req),
            ),
        )

    return {
        "snapshot_requested": snap_req,
        "cooldown_sec": cooldown,
        "ota_url": _resolve_ota_url(payload.fw_version, base_url),
    }


# ============================================================================
# MOBILE APP ENDPOINTS (FEED, LIFELIST, TELEMETRY, SETTINGS, PUSH)
# ============================================================================
@app.get("/api/v1/sightings")
def list_sightings(limit: int = 30, only_birds: bool = False):
    query = "SELECT * FROM sightings "
    if only_birds:
        query += "WHERE is_bird = 1 "
    query += "ORDER BY timestamp DESC LIMIT ?"
    with get_conn() as conn:
        rows = conn.execute(query, (limit,)).fetchall()
    return [dict(r) for r in rows]


class CorrectionPayload(BaseModel):
    species: str


@app.patch("/api/v1/sightings/{sighting_id}")
def correct_species(sighting_id: str, body: CorrectionPayload):
    with get_conn() as conn:
        cur = conn.execute(
            "UPDATE sightings SET user_corrected_species=?, is_bird=1 WHERE id=?",
            (body.species.strip(), sighting_id),
        )
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Sighting not found")
    return {"status": "updated", "species": body.species.strip()}


@app.get("/api/v1/lifelist")
def get_lifelist():
    with get_conn() as conn:
        rows = conn.execute(
            """
            SELECT COALESCE(user_corrected_species, verified_species) AS species,
                   COUNT(*) AS visits,
                   MIN(timestamp) AS first_seen,
                   MAX(timestamp) AS last_seen
            FROM sightings
            WHERE is_bird = 1
            GROUP BY species
            ORDER BY visits DESC
            """
        ).fetchall()
    return [dict(r) for r in rows]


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
    if not row:
        return {
            "online": False,
            "battery_mv": 0,
            "battery_pct": 0,
            "rssi": 0,
            "fw_version": "unknown",
            "snapshot_requested": False,
            "seed_low": False,
        }
    mv = row["battery_mv"]
    pct = max(0, min(100, int((mv - 3200) / (4180 - 3200) * 100))) if mv > 0 else 0
    return {
        **dict(row),
        "online": (int(time.time()) - row["last_seen"]) < 3600,
        "battery_pct": pct,
        "seed_low": bool(low_row["seed_low"]) if low_row else False,
    }


@app.post("/api/v1/feeder/check/{device_id}")
def request_remote_check(device_id: str):
    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO feeder_status(device_id, snapshot_requested)
            VALUES (?, 1)
            ON CONFLICT(device_id) DO UPDATE SET snapshot_requested=1
            """,
            (device_id,),
        )
    return {
        "status": "queued",
        "message": "Feeder will snap a live diagnostic photo on its next wake.",
    }


class DeviceSettingsPayload(BaseModel):
    cooldown_sec: int = 30
    country_iso3: str = "USA"
    admin1_region: str = "NC"
    notify_squirrels: bool = False


@app.patch("/api/v1/feeder/settings/{device_id}")
def update_device_settings(device_id: str, body: DeviceSettingsPayload):
    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO feeder_status(device_id, cooldown_sec, country_iso3, admin1_region, notify_squirrels)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(device_id) DO UPDATE SET
                cooldown_sec=excluded.cooldown_sec,
                country_iso3=excluded.country_iso3,
                admin1_region=excluded.admin1_region,
                notify_squirrels=excluded.notify_squirrels
            """,
            (
                device_id,
                max(10, min(600, body.cooldown_sec)),
                body.country_iso3.upper()[:3],
                body.admin1_region.upper()[:8],
                int(body.notify_squirrels),
            ),
        )
    return {"status": "updated"}


class PushTokenPayload(BaseModel):
    token: str
    platform: str = "unknown"
    quiet_start_hour: int = 22
    quiet_end_hour: int = 6


@app.post("/api/v1/push/register")
def register_push(payload: PushTokenPayload):
    with get_conn() as conn:
        conn.execute(
            "INSERT OR REPLACE INTO push_tokens VALUES (?, ?, ?, ?)",
            (payload.token, payload.platform, payload.quiet_start_hour, payload.quiet_end_hour),
        )
    return {"status": "registered"}
