import io
import json
import os
import tempfile
import types
import uuid
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from PIL import Image

# Isolate DATA_DIR BEFORE importing app.main so import-time init_db never touches backend/data/
_BOOT_TMP_DIR = tempfile.mkdtemp(prefix="avianlens-pytest-boot-")
os.environ["DATA_DIR"] = _BOOT_TMP_DIR

import app.auth as auth_mod
import app.db as db_mod
import app.main as main_mod
import app.push as push_mod
from app.main import API_KEY, _resolve_ota_url


@pytest.fixture(autouse=True)
def isolated_backend(tmp_path: Path, monkeypatch: pytest.MonkeyPatch):
    """Isolates SQLite DB and media dirs per test into tmp_path; never mutates backend/data/."""
    db_mod.configure_data_dir(tmp_path)
    monkeypatch.setattr(main_mod, "IMG_DIR", db_mod.IMG_DIR)
    monkeypatch.setattr(main_mod, "THUMB_DIR", db_mod.THUMB_DIR)
    monkeypatch.setattr(main_mod, "AUDIO_DIR", db_mod.AUDIO_DIR)
    monkeypatch.setattr(main_mod, "OTA_DIR", db_mod.OTA_DIR)

    db_mod.init_db()
    main_mod.init_ab_tables()
    main_mod.init_auth_tables()
    auth_mod._OAUTH_STATES.clear()
    yield tmp_path


@pytest.fixture
def client() -> TestClient:
    return TestClient(main_mod.app)


def _make_dummy_jpeg(color=(180, 40, 40)) -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", (640, 480), color=color).save(buf, format="JPEG", quality=85)
    return buf.getvalue()


def _make_dummy_m4a() -> bytes:
    return b"\x00\x00\x00\x20ftypM4A " + b"\x11" * 512


def _signup(client: TestClient, email: str | None = None, password: str = "secretpassword1", name: str = "Birder"):
    em = email or f"birder-{uuid.uuid4().hex[:8]}@example.com"
    r = client.post(
        "/api/v1/auth/signup",
        json={"email": em, "password": password, "display_name": name},
    )
    assert r.status_code == 200, r.text
    return r.json()["user"], r.json()["token"], r


# ============================================================================
# HEALTH, EXPERIMENTS & FLAGS
# ============================================================================
def test_health(client: TestClient):
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json()["status"] == "ok"


def test_ab_experiments_bucketing_and_events(client: TestClient):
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


def test_experiments_visitor_id_query_param_determinism():
    # Two completely separate cookie-less clients passing the same visitor_id must get identical variants
    c1 = TestClient(main_mod.app)
    c2 = TestClient(main_mod.app)
    r1 = c1.get("/api/v1/experiments", params={"visitor_id": "test-123"})
    r2 = c2.get("/api/v1/experiments", params={"visitor_id": "test-123"})
    assert r1.status_code == 200
    assert r2.status_code == 200
    assert r1.json()["visitor_id"] == "test-123"
    assert r2.json()["visitor_id"] == "test-123"
    assert r1.json()["variants"] == r2.json()["variants"]


# ============================================================================
# P0 SECURITY FIXES (T-003)
# ============================================================================
def test_setup_page_does_not_leak_api_key(client: TestClient):
    r = client.get("/setup")
    assert r.status_code == 200
    assert API_KEY not in r.text
    assert 'value=""' in r.text


def test_full_account_lifecycle_and_gdpr_deletion(client: TestClient):
    email = f"gdpr-{uuid.uuid4().hex[:8]}@example.com"
    user, token, _ = _signup(client, email=email, password="secretpassword1", name="Backyard Birder")
    uid = user["id"]
    auth_hdr = {"Authorization": f"Bearer {token}"}

    # Login works and returns a valid session token
    login_r = client.post("/api/v1/auth/login", json={"email": email, "password": "secretpassword1"})
    assert login_r.status_code == 200
    login_token = login_r.json()["token"]
    assert login_token

    # /me returns authenticated user
    me = client.get("/api/v1/auth/me", headers=auth_hdr)
    assert me.status_code == 200
    assert me.json()["authenticated"] is True
    assert me.json()["user"]["email"] == email

    # Phone camera photo capture owned by user
    ph = client.post(
        "/api/v1/mobile/photo",
        params={"species": "Northern Cardinal", "location_label": "Back Deck", "force": True},
        content=_make_dummy_jpeg(),
        headers={"Content-Type": "image/jpeg", **auth_hdr},
    )
    assert ph.status_code == 200
    assert ph.json()["accepted"] is True
    photo_sid = ph.json()["sighting_id"]
    assert (db_mod.IMG_DIR / f"{photo_sid}.jpg").exists()

    # Preferences GET / PATCH
    pref_get = client.get("/api/v1/user/preferences", headers=auth_hdr)
    assert pref_get.status_code == 200
    assert pref_get.json()["theme_mode"] == "auto"

    pref_patch = client.patch(
        "/api/v1/user/preferences",
        headers=auth_hdr,
        json={"theme_mode": "dark", "tour_done": True, "min_confidence": 0.90, "quiet_start_hour": 21, "quiet_end_hour": 7},
    )
    assert pref_patch.status_code == 200
    assert pref_patch.json()["theme_mode"] == "dark"

    # Life list POST / GET / DELETE
    ll_post = client.post(
        "/api/v1/user/life-list",
        headers=auth_hdr,
        json={
            "entries": [
                {
                    "id": "sync-cardinal-1",
                    "species": "Northern Cardinal",
                    "media_type": "audio",
                    "confidence": 0.92,
                    "location_label": "Umstead Trail",
                    "favorite": True,
                },
                {
                    "id": "sync-wren-2",
                    "species": "Carolina Wren",
                    "media_type": "photo",
                    "confidence": 0.95,
                },
            ]
        },
    )
    assert ll_post.status_code == 200
    assert ll_post.json()["count"] == 2

    ll_get = client.get("/api/v1/user/life-list", headers=auth_hdr)
    assert ll_get.status_code == 200
    assert any(s["species"] == "Northern Cardinal" and s["heard_count"] >= 1 for s in ll_get.json()["species_summary"])

    ll_del = client.delete("/api/v1/user/life-list/sync-wren-2", headers=auth_hdr)
    assert ll_del.status_code == 200

    # Register APNs push token
    push_reg = client.post(
        "/api/v1/push/register",
        headers=auth_hdr,
        json={"token": "deadbeef1234567890", "platform": "ios", "token_type": "apns", "apns_env": "development"},
    )
    assert push_reg.status_code == 200
    assert push_reg.json()["token_type"] == "apns"

    # GDPR Export
    exp = client.get("/api/v1/user/export", headers=auth_hdr)
    assert exp.status_code == 200
    assert exp.json()["user"]["email"] == email
    assert len(exp.json()["life_list_entries"]) == 1

    # GDPR Account Deletion (must return 200 and clean up push_tokens & owned sightings!)
    del_r = client.delete("/api/v1/user/account", headers=auth_hdr)
    assert del_r.status_code == 200
    assert del_r.json()["ok"] is True
    assert del_r.json()["deleted_user_id"] == uid

    # Verify full DB and disk cleanup
    with db_mod.get_conn() as conn:
        assert conn.execute("SELECT COUNT(*) FROM users WHERE id=?", (uid,)).fetchone()[0] == 0
        assert conn.execute("SELECT COUNT(*) FROM user_sessions WHERE user_id=?", (uid,)).fetchone()[0] == 0
        assert conn.execute("SELECT COUNT(*) FROM user_preferences WHERE user_id=?", (uid,)).fetchone()[0] == 0
        assert conn.execute("SELECT COUNT(*) FROM user_life_list WHERE user_id=?", (uid,)).fetchone()[0] == 0
        assert conn.execute("SELECT COUNT(*) FROM push_tokens WHERE user_id=?", (uid,)).fetchone()[0] == 0
        assert conn.execute("SELECT COUNT(*) FROM sightings WHERE owner_user_id=?", (uid,)).fetchone()[0] == 0
    assert not (db_mod.IMG_DIR / f"{photo_sid}.jpg").exists()

    # Old bearer token is no longer authenticated
    me_after = client.get("/api/v1/auth/me", headers=auth_hdr)
    assert me_after.status_code == 200
    assert me_after.json()["authenticated"] is False


def test_cross_user_life_list_idor_rejected(client: TestClient):
    _, token_a, _ = _signup(client, name="User A")
    _, token_b, _ = _signup(client, name="User B")

    # User A creates an entry with a known ID
    r_a = client.post(
        "/api/v1/user/life-list",
        headers={"Authorization": f"Bearer {token_a}"},
        json={"entries": [{"id": "shared-entry-1", "species": "Northern Cardinal", "confidence": 0.94}]},
    )
    assert r_a.status_code == 200

    # User B attempts to overwrite User A's entry ID -> MUST be rejected with 403
    r_b = client.post(
        "/api/v1/user/life-list",
        headers={"Authorization": f"Bearer {token_b}"},
        json={"entries": [{"id": "shared-entry-1", "species": "Pigeon Hijack", "confidence": 0.99}]},
    )
    assert r_b.status_code == 403

    # Verify User A's entry is untouched
    ll_a = client.get("/api/v1/user/life-list", headers={"Authorization": f"Bearer {token_a}"})
    assert ll_a.status_code == 200
    entries_a = ll_a.json()["entries"]
    assert len(entries_a) == 1
    assert entries_a[0]["species"] == "Northern Cardinal"


def test_push_test_requires_auth_and_uses_valid_sample_thumb(client: TestClient, monkeypatch: pytest.MonkeyPatch):
    # Unauthenticated request must be rejected (401)
    r_unauth = client.post("/api/v1/push/test")
    assert r_unauth.status_code == 401

    # Invalid API key must be rejected (401)
    r_bad = client.post("/api/v1/push/test", headers={"X-Api-Key": "wrong-key"})
    assert r_bad.status_code == 401

    # Authenticated user succeeds and sends valid /static/samples/cardinal.jpg thumb URL scoped to user_id
    captured = {}

    async def _fake_send(species, confidence, field_note, sighting_id, base_url, user_id=None, thumb_url=None, include_anonymous=True):
        captured.update(
            {
                "species": species,
                "sighting_id": sighting_id,
                "user_id": user_id,
                "thumb_url": thumb_url,
                "include_anonymous": include_anonymous,
            }
        )
        return True

    monkeypatch.setattr(main_mod, "send_bird_push", _fake_send)
    user, token, _ = _signup(client)
    r_ok = client.post("/api/v1/push/test", headers={"Authorization": f"Bearer {token}"})
    assert r_ok.status_code == 200
    assert r_ok.json()["sent"] is True
    assert captured["user_id"] == user["id"]
    assert captured["include_anonymous"] is False
    assert captured["thumb_url"].endswith("/static/samples/cardinal.jpg")


def test_unauthenticated_destructive_routes_rejected(client: TestClient, monkeypatch: pytest.MonkeyPatch):
    from app.classifier import ClassificationOutput, compute_dhash_and_thumbnail

    monkeypatch.setattr(
        main_mod.classifier,
        "predict",
        lambda img_bytes, img_path, thumb_path, country="USA", admin1="NC": ClassificationOutput(
            taxon_class="aves",
            is_bird=True,
            top_species="Blue Jay",
            confidence=0.95,
            top3=[{"species": "Blue Jay", "confidence": 0.95}],
            bbox_norm=None,
            dhash_hex=compute_dhash_and_thumbnail(img_bytes, thumb_path, None),
        ),
    )
    # Create a sighting first via authorized ingest
    r_ing = client.post(
        "/api/v1/ingest",
        content=_make_dummy_jpeg(),
        headers={"X-Api-Key": API_KEY, "X-Device-Id": "test-feeder", "X-Trigger": "manual_check"},
    )
    assert r_ing.status_code == 200
    sid = r_ing.json()["sighting_id"]

    # Unauthenticated PATCH/DELETE/promote/instagram-evaluate must return 401
    assert client.patch(f"/api/v1/sightings/{sid}", json={"species": "Blue Jay"}).status_code == 401
    assert client.delete(f"/api/v1/sightings/{sid}").status_code == 401
    assert client.post("/api/v1/sightings/promote", json={"sighting_id": sid, "species": "Blue Jay"}).status_code == 401
    assert client.post(
        "/api/v1/showcase/instagram/evaluate",
        json={
            "sighting_id": sid,
            "species": "Blue Jay",
            "image_url": f"/images/{sid}.jpg",
            "confidence": 0.95,
            "opt_in_consent": True,
        },
    ).status_code == 401

    # Valid X-Api-Key works for showcase evaluate and DELETE
    ev_ok = client.post(
        "/api/v1/showcase/instagram/evaluate",
        headers={"X-Api-Key": API_KEY},
        json={
            "sighting_id": sid,
            "species": "Blue Jay",
            "image_url": f"/images/{sid}.jpg",
            "confidence": 0.95,
            "opt_in_consent": True,
        },
    )
    assert ev_ok.status_code == 200
    assert ev_ok.json()["eligible"] is True

    del_ok = client.delete(f"/api/v1/sightings/{sid}", headers={"X-Api-Key": API_KEY})
    assert del_ok.status_code == 200

    # /api/v1/usb-provision blocked in prod (403) and requires auth in dev (401)
    monkeypatch.setattr(main_mod, "get_flag", lambda key, surface="web": False if key == "usb_snap_bench" else True)
    assert client.post("/api/v1/usb-provision", json={"ssid": "HomeWiFi"}).status_code == 403

    monkeypatch.setattr(main_mod, "get_flag", lambda key, surface="web": True)
    assert client.post("/api/v1/usb-provision", json={"ssid": "HomeWiFi"}).status_code == 401


def test_upload_size_and_magic_byte_validation(client: TestClient):
    # Invalid image bytes rejected before writing to disk
    r_bad_img = client.post(
        "/api/v1/mobile/photo",
        content=b"not a real image " * 60,
        headers={"Content-Type": "image/jpeg"},
    )
    assert r_bad_img.status_code == 400
    assert list(db_mod.IMG_DIR.glob("*")) == []

    # Oversized photo (>10 MB via Content-Length) rejected with 413
    r_big_img = client.post(
        "/api/v1/mobile/photo",
        content=_make_dummy_jpeg(),
        headers={"Content-Type": "image/jpeg", "Content-Length": str(11 * 1024 * 1024)},
    )
    assert r_big_img.status_code == 413

    # Invalid audio bytes rejected on both audio endpoints
    r_bad_aud1 = client.post("/api/v1/audio/identify", content=b"<html>evil</html>" * 40)
    assert r_bad_aud1.status_code == 400
    r_bad_aud2 = client.post("/api/v1/audio/sightings", content=b"<html>evil</html>" * 40)
    assert r_bad_aud2.status_code == 400
    assert list(db_mod.AUDIO_DIR.glob("*")) == []

    # Oversized audio (>10 MB) rejected with 413
    r_big_aud = client.post(
        "/api/v1/audio/sightings",
        content=_make_dummy_m4a(),
        headers={"Content-Type": "audio/mp4", "Content-Length": str(11 * 1024 * 1024)},
    )
    assert r_big_aud.status_code == 413


# ============================================================================
# ESP32 INGEST, HEARTBEAT, LIFELIST & LAN GUARD (T-004 / T-005)
# ============================================================================
def test_ingest_auth_rejected(client: TestClient):
    r = client.post("/api/v1/ingest", content=_make_dummy_jpeg(), headers={"X-Api-Key": "wrong"})
    assert r.status_code == 401


def test_low_confidence_below_85_rejected(client: TestClient):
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
    assert body["accepted"] is False
    assert body["status"] in ("rejected_low_confidence", "rejected_non_bird")
    assert body["threshold"] >= 0.85


def test_full_sighting_and_correction_flow(client: TestClient, monkeypatch: pytest.MonkeyPatch):
    from app.classifier import ClassificationOutput, compute_dhash_and_thumbnail

    def _fake_predict(img_bytes, img_path, thumb_path, country="USA", admin1="NC"):
        dhash = compute_dhash_and_thumbnail(img_bytes, thumb_path, None)
        return ClassificationOutput(
            taxon_class="aves",
            is_bird=True,
            top_species="American Goldfinch",
            confidence=0.94,
            top3=[{"species": "American Goldfinch", "confidence": 0.94}],
            bbox_norm=None,
            dhash_hex=dhash,
        )

    monkeypatch.setattr(main_mod.classifier, "predict", _fake_predict)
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
    assert body["accepted"] is True
    assert "94%" in body["summary"]
    sid = body["sighting_id"]

    # Correct species ID (authorized with X-Api-Key)
    patch = client.patch(
        f"/api/v1/sightings/{sid}",
        json={"species": "Northern Cardinal"},
        headers={"X-Api-Key": API_KEY},
    )
    assert patch.status_code == 200

    # Verify appears in Life List (CTE PostgreSQL-compatible query)
    ll = client.get("/api/v1/lifelist")
    assert ll.status_code == 200
    cardinal = next((row for row in ll.json() if row["species"] == "Northern Cardinal"), None)
    assert cardinal is not None
    assert cardinal["seen_count"] >= 1
    assert cardinal["best_image"] == f"/images/{sid}.jpg"

    # Queue remote snapshot & verify heartbeat returns snapshot_requested=True
    chk = client.post("/api/v1/feeder/check/test-feeder", headers={"X-Api-Key": API_KEY})
    assert chk.status_code == 200
    hb = client.post(
        "/api/v1/feeder/heartbeat",
        json={"device_id": "test-feeder", "battery_mv": 4010, "rssi": -64, "fw_version": "1.0.0"},
        headers={"X-Api-Key": API_KEY},
    )
    assert hb.status_code == 200
    assert hb.json()["snapshot_requested"] is True


def test_audio_sighting_adds_to_lifelist_and_plays_back(client: TestClient):
    r = client.post(
        "/api/v1/audio/sightings",
        params={
            "species": "Carolina Wren",
            "confidence": 0.91,
            "duration_sec": 4.2,
            "vocalization_type": "Territorial Song",
            "location_label": "Umstead Trail",
        },
        content=_make_dummy_m4a(),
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
    assert wren["latest_audio"] == body["audio_path"]


def test_lan_only_guard_blocks_wan_and_spoofed_xff_without_key(client: TestClient):
    # Spoofed X-Forwarded-For: 127.0.0.1 WITHOUT X-Api-Key MUST be rejected (401)
    r_spoof_no_key = client.post(
        "/api/v1/feeder/check/test-feeder",
        headers={"X-Forwarded-For": "127.0.0.1"},
    )
    assert r_spoof_no_key.status_code == 401

    # Public WAN forwarded IP even WITH valid X-Api-Key must be blocked with 403
    r_wan = client.post(
        "/api/v1/feeder/check/test-feeder",
        headers={"X-Forwarded-For": "203.0.113.45", "X-Api-Key": API_KEY},
    )
    assert r_wan.status_code == 403

    # Spoofed leftmost 127.0.0.1 with proxy-appended WAN IP on right MUST be blocked with 403
    r_spoof_chain = client.post(
        "/api/v1/feeder/check/test-feeder",
        headers={"X-Forwarded-For": "127.0.0.1, 203.0.113.45", "X-Api-Key": API_KEY},
    )
    assert r_spoof_chain.status_code == 403

    # Local LAN private IP with valid X-Api-Key succeeds
    r_lan = client.post(
        "/api/v1/feeder/check/test-feeder",
        headers={"X-Forwarded-For": "192.168.1.42", "X-Api-Key": API_KEY},
    )
    assert r_lan.status_code == 200

    # Wrong API key on LAN is rejected with 401
    r_bad_key = client.post(
        "/api/v1/feeder/check/test-feeder",
        headers={"X-Forwarded-For": "192.168.1.42", "X-Api-Key": "wrong-key"},
    )
    assert r_bad_key.status_code == 401


# ============================================================================
# OAUTH, APPLE SIGN-IN & COOKIE HARDENING (T-004)
# ============================================================================
def test_oauth_redirect_scheme_allowlist_and_apple_state_validation(client: TestClient, monkeypatch: pytest.MonkeyPatch):
    # Invalid redirect_scheme=evil MUST be rejected with 400
    r_evil = client.get("/api/v1/auth/google/start", params={"platform": "ios", "redirect_scheme": "evil"})
    assert r_evil.status_code == 400

    r_js = client.get("/api/v1/auth/google/start", params={"platform": "ios", "redirect_scheme": "javascript"})
    assert r_js.status_code == 400

    # Apple Web callback without valid state MUST be rejected with 400
    r_no_state = client.post("/api/v1/auth/apple/callback", data={"id_token": "fake.jwt.token"})
    assert r_no_state.status_code == 400

    r_bad_state = client.post("/api/v1/auth/apple/callback", data={"id_token": "fake.jwt.token", "state": "forged-state"})
    assert r_bad_state.status_code == 400

    # Unverified email cannot merge into an existing email account
    existing_email = f"victim-{uuid.uuid4().hex[:8]}@example.com"
    _signup(client, email=existing_email)

    with pytest.raises(main_mod.HTTPException) as exc_google:
        auth_mod.upsert_google_user("g-sub-1", existing_email, "Attacker", email_verified=False)
    assert exc_google.value.status_code == 403

    with pytest.raises(main_mod.HTTPException) as exc_apple:
        auth_mod.upsert_apple_user("a-sub-1", existing_email, "Attacker", email_verified=False)
    assert exc_apple.value.status_code == 403

    # Untrusted client email_hint must NEVER link apple_sub to an existing account
    import asyncio
    import sys

    class _FakeResp:
        status_code = 200

        def json(self):
            return {"keys": [{"kid": "k1"}]}

    class _FakeClient:
        def __init__(self, *args, **kwargs):
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *args):
            return False

        async def get(self, *args, **kwargs):
            return _FakeResp()

    fake_jwt = types.SimpleNamespace(
        get_unverified_header=lambda tok: {"kid": "k1"},
        decode=lambda tok, **kw: {"sub": "apple-sub-999999"},
    )
    fake_algs = types.SimpleNamespace(RSAAlgorithm=types.SimpleNamespace(from_jwk=lambda j: "pub"))
    monkeypatch.setitem(sys.modules, "jwt", fake_jwt)
    monkeypatch.setitem(sys.modules, "jwt.algorithms", fake_algs)
    monkeypatch.setattr(auth_mod.httpx, "AsyncClient", _FakeClient)

    apple_user, _ = asyncio.run(
        auth_mod.verify_apple_identity_token("dummy.jwt.tok", full_name="Apple User", email_hint=existing_email)
    )
    assert apple_user["email"] != existing_email
    assert apple_user["email"].endswith("@privaterelay.appleid.com")

    # Session cookies get Secure flag under HTTPS / production
    r_https = client.post(
        "/api/v1/auth/signup",
        json={"email": f"https-{uuid.uuid4().hex[:8]}@example.com", "password": "secretpassword1"},
        headers={"X-Forwarded-Proto": "https"},
    )
    assert r_https.status_code == 200
    assert "secure" in r_https.headers.get("set-cookie", "").lower()

    monkeypatch.setenv("APP_ENV", "production")
    r_prod = client.post(
        "/api/v1/auth/signup",
        json={"email": f"prod-{uuid.uuid4().hex[:8]}@example.com", "password": "secretpassword1"},
    )
    assert r_prod.status_code == 200
    assert "secure" in r_prod.headers.get("set-cookie", "").lower()


# ============================================================================
# HUB INSTALL, OTA, USB-C & USB-TO-UART BRIDGE DETECTION (T-020)
# ============================================================================
def test_hub_install_portal_and_script(client: TestClient):
    r = client.get("/install")
    assert r.status_code == 200
    assert "install.sh" in r.text
    assert "avianlens.local" in r.text

    s = client.get("/install.sh")
    assert s.status_code == 200
    assert "avianlens.service" in s.text
    assert "avianlens-ota-sync.timer" in s.text


def test_ota_battery_guard_and_variant_matching(tmp_path: Path, monkeypatch: pytest.MonkeyPatch):
    monkeypatch.setattr(main_mod, "OTA_DIR", tmp_path)
    monkeypatch.setattr(main_mod, "OTA_TARGET_VERSION", "")

    (tmp_path / "manifest.json").write_text(
        json.dumps({"version": "1.2.0", "min_battery_mv": 3800}),
        encoding="utf-8",
    )
    (tmp_path / "avianlens-1.2.0-xmas.bin").write_bytes(b"fake-bin-xmas")
    (tmp_path / "avianlens-1.2.0-vl53l1x.bin").write_bytes(b"fake-bin-vl53l1x")

    assert _resolve_ota_url("1.0.0-xmas", "http://avianlens.local:8000", battery_mv=3650) is None
    assert (
        _resolve_ota_url("1.0.0-xmas", "http://avianlens.local:8000", battery_mv=4050)
        == "http://avianlens.local:8000/api/v1/ota/avianlens-1.2.0-xmas.bin"
    )
    assert (
        _resolve_ota_url("1.0.0", "http://avianlens.local:8000", battery_mv=0)
        == "http://avianlens.local:8000/api/v1/ota/avianlens-1.2.0-vl53l1x.bin"
    )
    assert _resolve_ota_url("1.2.0-xmas", "http://avianlens.local:8000", battery_mv=4100) is None

    # Dev feeders ONLY pull -dev binaries (never accidentally pull prod sleep firmware)
    assert _resolve_ota_url("1.0.1-dev", "https://avianlens-dev.onrender.com", battery_mv=0) is None
    (tmp_path / "avianlens-1.2.0-dev.bin").write_bytes(b"fake-bin-dev")
    assert (
        _resolve_ota_url("1.0.1-dev", "https://avianlens-dev.onrender.com", battery_mv=40)
        == "https://avianlens-dev.onrender.com/api/v1/ota/avianlens-1.2.0-dev.bin"
    )
    assert _resolve_ota_url("1.2.0-dev", "https://avianlens-dev.onrender.com", battery_mv=0) is None

    # Prerelease Dev tag matching (e.g. fw-v1.0.2-dev.1 -> FW_VERSION_FULL = 1.0.2-dev.1-dev)
    (tmp_path / "manifest.json").write_text(
        json.dumps({"version": "1.0.2-dev.1", "min_battery_mv": 3800}),
        encoding="utf-8",
    )
    (tmp_path / "avianlens-1.0.2-dev.1-dev.bin").write_bytes(b"fake-bin-dev-pre")
    (tmp_path / "avianlens-1.0.2-dev.1-prod.bin").write_bytes(b"fake-bin-prod-pre")
    assert (
        _resolve_ota_url("1.0.1-dev", "https://avianlens-dev.onrender.com", battery_mv=0)
        == "https://avianlens-dev.onrender.com/api/v1/ota/avianlens-1.0.2-dev.1-dev.bin"
    )
    assert _resolve_ota_url("1.0.2-dev.1-dev", "https://avianlens-dev.onrender.com", battery_mv=0) is None
    assert (
        _resolve_ota_url("1.0.2-dev.10-dev", "https://avianlens-dev.onrender.com", battery_mv=0)
        == "https://avianlens-dev.onrender.com/api/v1/ota/avianlens-1.0.2-dev.1-dev.bin"
    )
    assert (
        _resolve_ota_url("1.0.1-prod", "https://avianlens-prod.onrender.com", battery_mv=4100)
        == "https://avianlens-prod.onrender.com/api/v1/ota/avianlens-1.0.2-dev.1-prod.bin"
    )


def test_usb_snap_blocked_in_prod_and_returns_clean_json_in_dev(client: TestClient, monkeypatch: pytest.MonkeyPatch):
    monkeypatch.setattr(main_mod, "get_flag", lambda key, surface="web": False if key == "usb_snap_bench" else True)
    r_prod = client.post("/api/v1/usb-snap")
    assert r_prod.status_code == 403

    monkeypatch.setattr(main_mod, "get_flag", lambda key, surface="web": True)
    monkeypatch.setattr(
        main_mod,
        "_discover_esp32_usb_port",
        lambda preferred="": (_ for _ in ()).throw(
            main_mod.HTTPException(status_code=404, detail="ESP32-S3 USB port not found.")
        ),
    )
    r = client.post("/api/v1/usb-snap")
    assert r.status_code == 404
    body = r.json()
    assert "detail" in body
    assert "USB port not found" in body["detail"]


def test_usb_uart_bridge_detection(client: TestClient, monkeypatch: pytest.MonkeyPatch):
    import sys

    def _mock_ports(fake_list):
        fake_list_ports = types.SimpleNamespace(comports=lambda: fake_list)
        fake_tools = types.SimpleNamespace(list_ports=fake_list_ports)
        fake_serial = types.SimpleNamespace(tools=fake_tools)
        monkeypatch.setitem(sys.modules, "serial", fake_serial)
        monkeypatch.setitem(sys.modules, "serial.tools", fake_tools)
        monkeypatch.setitem(sys.modules, "serial.tools.list_ports", fake_list_ports)

    # 1. CP210x (0x10C4) alongside Apple iPhone (0x05AC) -> picks CP210x
    _mock_ports(
        [
            types.SimpleNamespace(device="/dev/cu.usbmodem-iphone", vid=0x05AC, description="iPhone", manufacturer="Apple"),
            types.SimpleNamespace(device="/dev/cu.usbserial-0001", vid=0x10C4, description="CP2102 USB to UART", manufacturer="Silicon Labs"),
        ]
    )
    assert main_mod._discover_esp32_usb_port() == "/dev/cu.usbserial-0001"

    # 2. CH340 (0x1A86), FTDI (0x0403), Prolific (0x067B) all recognized
    for vid, dev in ((0x1A86, "/dev/ttyUSB0"), (0x0403, "/dev/cu.usbserial-FT123"), (0x067B, "/dev/ttyUSB1")):
        _mock_ports([types.SimpleNamespace(device=dev, vid=vid, description="USB-UART", manufacturer="")])
        assert main_mod._discover_esp32_usb_port() == dev

    # 3. Native Espressif 0x303A takes priority when both are plugged in
    _mock_ports(
        [
            types.SimpleNamespace(device="/dev/cu.usbserial-0001", vid=0x10C4, description="CP2102", manufacturer="Silicon Labs"),
            types.SimpleNamespace(device="/dev/cu.usbmodem1101", vid=0x303A, description="USB JTAG/serial", manufacturer="Espressif"),
        ]
    )
    assert main_mod._discover_esp32_usb_port() == "/dev/cu.usbmodem1101"

    # 4. /api/v1/usb-ports reports bridge metadata cleanly in dev mode
    monkeypatch.setattr(main_mod, "get_flag", lambda key, surface="web": True)
    _mock_ports(
        [
            types.SimpleNamespace(device="/dev/cu.usbserial-0001", vid=0x10C4, description="CP2102", manufacturer="Silicon Labs"),
        ]
    )
    r = client.get("/api/v1/usb-ports")
    assert r.status_code == 200
    data = r.json()
    assert data["esp32_detected"] is True
    assert data["esp32_port"] == "/dev/cu.usbserial-0001"
    assert data["ports"][0]["is_uart_bridge"] is True
    assert data["ports"][0]["bridge_type"] == "Silicon Labs CP210x"


def test_apns_jwt_caching_and_client_reuse(monkeypatch: pytest.MonkeyPatch):
    import sys

    sign_calls = {"count": 0}

    def _fake_encode(payload, key, algorithm="ES256", headers=None):
        sign_calls["count"] += 1
        return f"jwt-{sign_calls['count']}"

    monkeypatch.setitem(sys.modules, "jwt", types.SimpleNamespace(encode=_fake_encode))
    push_mod._APNS_JWT_CACHE.update({"cache_key": "", "token": "", "issued_at": 0.0})

    cfg = {"key_id": "KID1", "team_id": "TEAM1", "bundle_id": "com.test", "private_key": "FAKE-KEY"}
    t1 = push_mod._build_apns_jwt(cfg)
    t2 = push_mod._build_apns_jwt(cfg)
    assert t1 == t2 == "jwt-1"
    assert sign_calls["count"] == 1

    # Client reuse returns same AsyncClient instance
    c1 = push_mod._get_apns_client()
    c2 = push_mod._get_apns_client()
    assert c1 is c2


def test_three_tier_classifier_decision_92_auto_pass_and_85_interpose():
    from app.classifier import BirdLLMAnalysis, ClassificationOutput, evaluate_bird_decision

    # 1. >= 92% high-confidence bird passes directly
    cls_high = ClassificationOutput(
        taxon_class="aves",
        is_bird=True,
        top_species="Northern Cardinal",
        confidence=0.94,
        top3=[{"species": "Northern Cardinal", "confidence": 0.94}],
        bbox_norm=None,
        dhash_hex="0" * 16,
    )
    llm_ok = BirdLLMAnalysis(
        is_bird=True,
        verified_species="Northern Cardinal",
        plumage_notes="Crimson male",
        behavior="Perching",
        field_note="Bright male cardinal.",
        seed_tray_low=False,
    )
    d1 = evaluate_bird_decision(cls_high, llm_ok, min_conf=0.85, auto_pass_conf=0.92)
    assert d1["accepted"] is True
    assert d1["status"] == "ok"
    assert d1["interposed"] is False
    assert "Northern Cardinal (94% match)" in d1["summary"]

    # 2. Human / non-bird photo misclassified by base model as Mourning Dove -> REJECTED cleanly
    cls_human = ClassificationOutput(
        taxon_class="aves",
        is_bird=True,
        top_species="Mourning Dove",
        confidence=0.79,
        top3=[{"species": "Mourning Dove", "confidence": 0.79}],
        bbox_norm=None,
        dhash_hex="0" * 16,
        suspected_non_bird=True,
        non_bird_reason="possible person or hand in frame",
    )
    llm_no_gemini = BirdLLMAnalysis(
        is_bird=False,
        verified_species="Mourning Dove",
        plumage_notes="",
        behavior="",
        field_note="",
        seed_tray_low=False,
        rejection_reason="human face detected",
    )
    d2 = evaluate_bird_decision(cls_human, llm_no_gemini, min_conf=0.85, auto_pass_conf=0.92)
    assert d2["accepted"] is False
    assert d2["status"] == "rejected_non_bird"
    assert "No bird confirmed" in d2["summary"]

    # 3. Borderline < 85% rescued ONLY when interposing verifier confirms real bird >= 85% with definition
    cls_border = ClassificationOutput(
        taxon_class="aves",
        is_bird=True,
        top_species="Carolina Wren",
        confidence=0.78,
        top3=[{"species": "Carolina Wren", "confidence": 0.78}],
        bbox_norm=None,
        dhash_hex="0" * 16,
    )
    llm_rescue = BirdLLMAnalysis(
        is_bird=True,
        verified_species="Carolina Wren",
        plumage_notes="Warm rufous brown with bold white supercilium",
        behavior="Inspecting perch",
        field_note="Loud teakettle singer.",
        seed_tray_low=False,
        verified_confidence=0.88,
        species_definition="Small rust-brown songbird with a crisp white eyebrow stripe and cocked tail.",
    )
    d3 = evaluate_bird_decision(cls_border, llm_rescue, min_conf=0.85, auto_pass_conf=0.92)
    assert d3["accepted"] is True
    assert d3["interposed"] is True
    assert "white eyebrow stripe" in d3["summary"]

    # 4. < 85% without interposing rescue -> rejected_low_confidence
    llm_unverified = BirdLLMAnalysis(
        is_bird=True,
        verified_species="Carolina Wren",
        plumage_notes="",
        behavior="",
        field_note="",
        seed_tray_low=False,
        verified_confidence=0.0,
    )
    d4 = evaluate_bird_decision(cls_border, llm_unverified, min_conf=0.85, auto_pass_conf=0.92)
    assert d4["accepted"] is False
    assert d4["status"] == "rejected_low_confidence"
    assert "below the 85% gate" in d4["summary"]


def test_manual_check_still_rejects_non_bird_instead_of_saving_mourning_dove(
    client: TestClient, monkeypatch: pytest.MonkeyPatch
):
    from app.classifier import ClassificationOutput, compute_dhash_and_thumbnail

    def _fake_human_as_dove(img_bytes, img_path, thumb_path, country="USA", admin1="NC"):
        dhash = compute_dhash_and_thumbnail(img_bytes, thumb_path, None)
        return ClassificationOutput(
            taxon_class="aves",
            is_bird=True,
            top_species="Mourning Dove",
            confidence=0.81,
            top3=[{"species": "Mourning Dove", "confidence": 0.81}],
            bbox_norm=None,
            dhash_hex=dhash,
            suspected_non_bird=True,
            non_bird_reason="possible person or hand in frame",
        )

    monkeypatch.setattr(main_mod.classifier, "predict", _fake_human_as_dove)
    r = client.post(
        "/api/v1/ingest",
        content=_make_dummy_jpeg(),
        headers={"X-Api-Key": API_KEY, "X-Device-Id": "test-feeder", "X-Trigger": "manual_check"},
    )
    assert r.status_code == 200
    body = r.json()
    assert body["accepted"] is False
    assert body["status"] == "rejected_non_bird"
    assert "No bird confirmed" in body["summary"]


def test_latest_feeder_frame_and_active_feeder_auto_discovery(client: TestClient):
    # Before any feeder checks in, /feeder/active gracefully returns offline fallback
    empty = client.get("/api/v1/feeder/active")
    assert empty.status_code == 200
    assert empty.json()["online"] is False
    assert empty.json()["has_latest_frame"] is False

    # Ingest a non-bird indoor frame under a MAC-derived device ID (rejected by 85% bird gate)
    jpg = _make_dummy_jpeg(color=(40, 140, 200))
    r = client.post(
        "/api/v1/ingest",
        content=jpg,
        headers={
            "X-Api-Key": API_KEY,
            "X-Device-Id": "feeder-4480",
            "X-Trigger": "boot_test",
            "X-Battery-Mv": "3980",
            "X-Rssi": "-58",
            "X-Fw-Version": "1.0.0",
        },
    )
    assert r.status_code == 200
    assert r.json()["accepted"] is False

    # Even though rejected as a bird sighting, latest camera frame MUST still be preserved!
    active = client.get("/api/v1/feeder/active")
    assert active.status_code == 200
    act = active.json()
    assert act["device_id"] == "feeder-4480"
    assert act["online"] is True
    assert act["has_latest_frame"] is True
    assert act["latest_image_url"] == "/api/v1/feeder/latest/feeder-4480.jpg"

    img_dev = client.get("/api/v1/feeder/latest/feeder-4480.jpg")
    assert img_dev.status_code == 200
    assert img_dev.content == jpg

    img_any = client.get("/api/v1/feeder/latest.jpg")
    assert img_any.status_code == 200
    assert img_any.content == jpg


def test_solar_and_battery_telemetry_roundtrip(client: TestClient):
    # 1. Solar charging heartbeat (4140 mV, D3 = 2070 mV)
    r_hb = client.post(
        "/api/v1/feeder/heartbeat",
        json={
            "device_id": "feeder-solar",
            "battery_mv": 4140,
            "battery_valid": True,
            "solar_charging": True,
            "raw_d3_mv": 2070,
            "rssi": -54,
            "fw_version": "1.1.1-dev",
            "boot_count": 3,
        },
        headers={"X-Api-Key": API_KEY},
    )
    assert r_hb.status_code == 200

    st = client.get("/api/v1/feeder/status/feeder-solar").json()
    assert st["battery_valid"] is True
    assert st["solar_charging"] is True
    assert st["raw_d3_mv"] == 2070
    assert st["power_state"] == "solar_charging"
    assert st["battery_pct"] >= 90

    # 2. USB / unpopulated divider heartbeat reports power_state='usb' + raw D3 mV diagnostic
    r_usb = client.post(
        "/api/v1/feeder/heartbeat",
        json={
            "device_id": "feeder-solar",
            "battery_mv": 0,
            "battery_valid": False,
            "solar_charging": False,
            "raw_d3_mv": 85,
            "rssi": -55,
            "fw_version": "1.1.1-dev",
            "boot_count": 4,
        },
        headers={"X-Api-Key": API_KEY},
    )
    assert r_usb.status_code == 200

    st_usb = client.get("/api/v1/feeder/status/feeder-solar").json()
    assert st_usb["battery_valid"] is False
    assert st_usb["solar_charging"] is False
    assert st_usb["raw_d3_mv"] == 85
    assert st_usb["power_state"] == "usb"
    assert st_usb["battery_pct"] == 0
