import io
from fastapi.testclient import TestClient
from PIL import Image

from app.main import API_KEY, app

client = TestClient(app)


def _make_dummy_jpeg(color=(180, 40, 40)) -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", (640, 480), color=color).save(buf, format="JPEG", quality=85)
    return buf.getvalue()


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
