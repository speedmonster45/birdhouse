import io
import json
from fastapi.testclient import TestClient
from PIL import Image

import app.main as main_mod
from app.main import API_KEY, app, _resolve_ota_url

client = TestClient(app)


def _make_dummy_jpeg(color=(180, 40, 40)) -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", (640, 480), color=color).save(buf, format="JPEG", quality=85)
    return buf.getvalue()


def test_ab_experiments_bucketing_and_events():
    r = client.get("/api/v1/experiments")
    assert r.status_code == 200
    data = r.json()
    assert "visitor_id" in data
    assert data["variants"]["confidence_display"] in ("A", "B")
    assert data["variants"]["feed_layout"] in ("A", "B")

    ev = client.post(
        "/api/v1/experiments/event",
        json={
            "visitor_id": data["visitor_id"],
            "experiment": "confidence_display",
            "variant": data["variants"]["confidence_display"],
            "event_name": "page_view",
        },
    )
    assert ev.status_code == 200
    summary = client.get("/api/v1/experiments/summary")
    assert summary.status_code == 200
    assert len(summary.json()["summary"]) >= 1


def test_health():
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json()["status"] == "ok"


def test_ingest_auth_rejected():
    r = client.post("/api/v1/ingest", content=_make_dummy_jpeg(), headers={"X-Api-Key": "wrong"})
    assert r.status_code == 401


def test_low_confidence_below_85_rejected():
    headers = {
        "X-Api-Key": API_KEY,
        "X-Device-Id": "test-feeder-gate",
        "X-Trigger": "bird_perch",
        "X-Distance-Mm": "220",
        "X-Battery-Mv": "4020",
        "X-Rssi": "-62",
        "X-Fw-Version": "1.0.0",
    }
    r = client.post("/api/v1/ingest", content=_make_dummy_jpeg(), headers=headers)
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "rejected_low_confidence"
    assert body["threshold"] >= 0.85


def test_full_sighting_and_correction_flow():
    headers = {
        "X-Api-Key": API_KEY,
        "X-Device-Id": "test-feeder",
        "X-Trigger": "manual_check",
        "X-Distance-Mm": "215",
        "X-Battery-Mv": "4020",
        "X-Rssi": "-62",
        "X-Fw-Version": "1.0.0",
    }
    r = client.post("/api/v1/ingest", content=_make_dummy_jpeg(), headers=headers)
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "ok"
    sid = body["sighting_id"]

    # Correct species ID
    patch = client.patch(f"/api/v1/sightings/{sid}", json={"species": "Northern Cardinal"})
    assert patch.status_code == 200

    # Verify appears in Life List
    ll = client.get("/api/v1/lifelist")
    assert ll.status_code == 200
    assert any(row["species"] == "Northern Cardinal" for row in ll.json())

    # Queue remote snapshot & verify heartbeat returns snapshot_requested=True
    chk = client.post("/api/v1/feeder/check/test-feeder")
    assert chk.status_code == 200
    hb = client.post(
        "/api/v1/feeder/heartbeat",
        json={"device_id": "test-feeder", "battery_mv": 4010, "rssi": -64, "fw_version": "1.0.0"},
        headers={"X-Api-Key": API_KEY},
    )
    assert hb.status_code == 200
    assert hb.json()["snapshot_requested"] is True


def test_hub_install_portal_and_script():
    r = client.get("/install")
    assert r.status_code == 200
    assert "install.sh" in r.text
    assert "avianlens.local" in r.text

    s = client.get("/install.sh")
    assert s.status_code == 200
    assert "avianlens.service" in s.text
    assert "avianlens-ota-sync.timer" in s.text


def test_ota_battery_guard_and_variant_matching(tmp_path, monkeypatch):
    monkeypatch.setattr(main_mod, "OTA_DIR", tmp_path)
    monkeypatch.setattr(main_mod, "OTA_TARGET_VERSION", "")

    (tmp_path / "manifest.json").write_text(
        json.dumps({"version": "1.2.0", "min_battery_mv": 3800}),
        encoding="utf-8",
    )
    (tmp_path / "avianlens-1.2.0-xmas.bin").write_bytes(b"fake-bin-xmas")
    (tmp_path / "avianlens-1.2.0-vl53l1x.bin").write_bytes(b"fake-bin-vl53l1x")

    # Safety Guard: low battery (< 3800 mV) defers OTA
    assert _resolve_ota_url("1.0.0-xmas", "http://avianlens.local:8000", battery_mv=3650) is None

    # Healthy battery gets variant-matched binary
    url_xmas = _resolve_ota_url("1.0.0-xmas", "http://avianlens.local:8000", battery_mv=4050)
    assert url_xmas == "http://avianlens.local:8000/api/v1/ota/avianlens-1.2.0-xmas.bin"

    # USB-powered (battery_mv == 0) is allowed to flash
    url_usb = _resolve_ota_url("1.0.0", "http://avianlens.local:8000", battery_mv=0)
    assert url_usb == "http://avianlens.local:8000/api/v1/ota/avianlens-1.2.0-vl53l1x.bin"

    # Already up-to-date firmware returns None
    assert _resolve_ota_url("1.2.0-xmas", "http://avianlens.local:8000", battery_mv=4100) is None


def test_usb_snap_returns_clean_json_when_unplugged(monkeypatch):
    # Simulate unplugged ESP32-S3 -> must return JSON 404, NEVER plain-text 500 Internal Server Error
    monkeypatch.setattr(main_mod, "_discover_esp32_usb_port", lambda preferred="": (_ for _ in ()).throw(
        main_mod.HTTPException(status_code=404, detail="ESP32-S3 USB port not found.")
    ))
    r = client.post("/api/v1/usb-snap")
    assert r.status_code == 404
    body = r.json()
    assert "detail" in body
    assert "USB port not found" in body["detail"]


