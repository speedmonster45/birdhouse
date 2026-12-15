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


def test_usb_snap_blocked_in_prod_and_returns_clean_json_in_dev(monkeypatch):
    # In Prod (default), USB Snap must be blocked with 403
    monkeypatch.setattr(main_mod, "get_flag", lambda key, surface="web": False if key == "usb_snap_bench" else True)
    r_prod = client.post("/api/v1/usb-snap")
    assert r_prod.status_code == 403

    # In Dev (usb_snap_bench=True), unplugged ESP32-S3 must return clean JSON 404
    monkeypatch.setattr(main_mod, "get_flag", lambda key, surface="web": True)
    monkeypatch.setattr(main_mod, "_discover_esp32_usb_port", lambda preferred="": (_ for _ in ()).throw(
        main_mod.HTTPException(status_code=404, detail="ESP32-S3 USB port not found.")
    ))
    r = client.post("/api/v1/usb-snap")
    assert r.status_code == 404
    body = r.json()
    assert "detail" in body
    assert "USB port not found" in body["detail"]


def test_feature_flags_and_email_auth_and_phone_photo():
    import uuid

    f_web = client.get("/api/v1/flags?surface=web")
    assert f_web.status_code == 200
    assert "usb_snap_bench" in f_web.json()["flags"]
    assert "phone_camera_capture" in f_web.json()["flags"]

    # Email sign-up, /me, login, logout
    unique_email = f"birder-{uuid.uuid4().hex[:8]}@example.com"
    su = client.post(
        "/api/v1/auth/signup",
        json={"email": unique_email, "password": "secretpassword1", "display_name": "Backyard Birder"},
    )
    assert su.status_code == 200
    token = su.json()["token"]
    me = client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {token}"})
    assert me.status_code == 200
    assert me.json()["authenticated"] is True
    assert me.json()["user"]["email"] == unique_email

    # Phone camera photo capture with explicit species
    ph = client.post(
        "/api/v1/mobile/photo",
        params={"species": "Northern Cardinal", "location_label": "Back Deck", "force": True},
        content=_make_dummy_jpeg(),
        headers={"Content-Type": "image/jpeg", "Authorization": f"Bearer {token}"},
    )
    assert ph.status_code == 200
    assert ph.json()["accepted"] is True
    assert ph.json()["species"] == "Northern Cardinal"

    # Cross-device User Preferences sync (GET / PATCH)
    pref_get = client.get("/api/v1/user/preferences", headers={"Authorization": f"Bearer {token}"})
    assert pref_get.status_code == 200
    assert pref_get.json()["theme_mode"] == "auto"

    pref_patch = client.patch(
        "/api/v1/user/preferences",
        headers={"Authorization": f"Bearer {token}"},
        json={"theme_mode": "dark", "tour_done": True, "min_confidence": 0.90, "quiet_start_hour": 21, "quiet_end_hour": 7},
    )
    assert pref_patch.status_code == 200
    assert pref_patch.json()["theme_mode"] == "dark"
    assert pref_patch.json()["tour_done"] is True
    assert pref_patch.json()["quiet_start_hour"] == 21

    # Cross-device User Life List sync (POST / GET / DELETE)
    ll_post = client.post(
        "/api/v1/user/life-list",
        headers={"Authorization": f"Bearer {token}"},
        json={
            "entries": [
                {
                    "id": "sync-cardinal-1",
                    "species": "Northern Cardinal",
                    "media_type": "audio",
                    "confidence": 0.92,
                    "location_label": "Umstead Trail",
                    "favorite": True,
                }
            ]
        },
    )
    assert ll_post.status_code == 200
    assert ll_post.json()["count"] == 1

    ll_get = client.get("/api/v1/user/life-list", headers={"Authorization": f"Bearer {token}"})
    assert ll_get.status_code == 200
    assert any(s["species"] == "Northern Cardinal" and s["heard_count"] >= 1 for s in ll_get.json()["species_summary"])

    # APNs Push Token registration
    push_reg = client.post(
        "/api/v1/push/register",
        headers={"Authorization": f"Bearer {token}"},
        json={"token": "deadbeef1234567890", "platform": "ios", "token_type": "apns", "apns_env": "development"},
    )
    assert push_reg.status_code == 200
    assert push_reg.json()["token_type"] == "apns"


def test_audio_sighting_adds_to_lifelist_and_plays_back():
    fake_m4a = b"\x00\x00\x00\x20ftypM4A " + b"\x11" * 512
    r = client.post(
        "/api/v1/audio/sightings",
        params={
            "species": "Carolina Wren",
            "confidence": 0.91,
            "duration_sec": 4.2,
            "vocalization_type": "Territorial Song",
            "location_label": "Umstead Trail",
        },
        content=fake_m4a,
        headers={"Content-Type": "audio/mp4"},
    )
    assert r.status_code == 200
    body = r.json()
    assert body["media_type"] == "audio"
    assert body["species"] == "Carolina Wren"
    assert body["audio_path"].startswith("/audio/aud-")

    ll = client.get("/api/v1/lifelist")
    assert ll.status_code == 200
    wren = next((row for row in ll.json() if row["species"] == "Carolina Wren"), None)
    assert wren is not None
    assert wren["heard_count"] >= 1


def test_lan_only_guard_blocks_wan_remote_control():
    # Public WAN forwarded IP must be blocked with 403
    r_wan = client.post(
        "/api/v1/feeder/check/test-feeder",
        headers={"X-Forwarded-For": "203.0.113.45"},
    )
    assert r_wan.status_code == 403

    # Local LAN private IP must succeed
    r_lan = client.post(
        "/api/v1/feeder/check/test-feeder",
        headers={"X-Forwarded-For": "192.168.1.42"},
    )
    assert r_lan.status_code == 200

    # Wrong API key on LAN is rejected
    r_bad_key = client.post(
        "/api/v1/feeder/check/test-feeder",
        headers={"X-Forwarded-For": "192.168.1.42", "X-Api-Key": "wrong-key"},
    )
    assert r_bad_key.status_code == 401



