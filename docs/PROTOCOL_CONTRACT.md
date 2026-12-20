# AvianLens S3 — Frozen Wire & API Protocol Contract

> **Ticket:** `T-002` (Wave 0 Sequential Foundation)  
> **Purpose:** Single source of truth for all cross-stack communication between **iOS (`ios/`)**, **ESP32-S3 (`firmware/`)**, and **Backend (`backend/`)**. All Wave 1 parallel lanes MUST code to this exact contract.

---

## 1. Direct iOS ↔ ESP32-S3: BLE GATT Provisioning

| Property | Value |
|---|---|
| Advertised Local Name | `AvianLens-<4-HEX-MAC>` (e.g., `AvianLens-A1B2`, upper-case last 2 bytes of `ESP.getEfuseMac() >> 32`) |
| GATT Service UUID | `7a9c1000-4b2e-4f8a-9c31-1e2d3f4a5b60` |
| Config Characteristic (Write / Write-NR) | `7a9c1001-4b2e-4f8a-9c31-1e2d3f4a5b60` |
| Status Characteristic (Read / Notify) | `7a9c1002-4b2e-4f8a-9c31-1e2d3f4a5b60` |
| 2.4 GHz Wi-Fi Scan Characteristic (Read) | `7a9c1003-4b2e-4f8a-9c31-1e2d3f4a5b60` — compact JSON `[{"s":"<ssid>","r":<rssi>},...]` (deduplicated, strongest-first, <= 460 B) |
| Negotiated MTU | `256` bytes (iOS must check `maximumWriteValueLength(for: .withResponse)`) |
| Default PoP PIN | `BIRD-2026` |

### Ordering Rules (Fixes Race Conditions on Both Sides)
1. **iOS (`BLEProvisioningManager.swift`)** MUST call `setNotifyValue(true, for: statusChar)` and wait for `peripheral(_:didUpdateNotificationStateFor:error:)` BEFORE writing the JSON config payload to `configChar`.
2. **ESP32 (`firmware/src/main.cpp`)** MUST protect the written JSON buffer with a FreeRTOS mutex/spinlock in `ConfigCallbacks::onWrite`, send `CONNECTED:<local_ip>` on `statusChar`, and wait `>= 1200 ms` **BEFORE** calling `NimBLEDevice::deinit(true)` / `server.stop()`.

### Config Write JSON Payload (`7a9c1001-...`)
```json
{
  "pop": "BIRD-2026",
  "ssid": "<2.4 GHz Wi-Fi SSID>",
  "pass": "<Wi-Fi Password>",
  "api_url": "https://avianlens-prod.onrender.com",
  "api_key": "<Feeder API Key>",
  "device_id": "feeder-A1B2"
}
```
- `api_url`: Trailing `/` stripped by firmware. Supports both `https://` (cloud/Render via `WiFiClientSecure` + CA bundle) and `http://` (local RFC-1918 LAN hub).
- `device_id`: Optional; if omitted/empty, firmware defaults to `feeder-<4-HEX-MAC>`.

### Status Notify Values (`7a9c1002-...`)
- `WAITING` — Ready for config write
- `JSON_ERR` — Malformed JSON or missing required fields (`ssid`, `api_url`)
- `AUTH_FAIL` — `pop` mismatch
- `CONNECTING` — Attempting Wi-Fi association
- `CONNECTED:<local_ip>` — Wi-Fi joined and credentials persisted to NVS
- `WIFI_FAIL` — Failed to associate with AP within timeout

---

## 2. Direct iOS ↔ ESP32-S3: SoftAP Captive Portal Fallback

| Property | Value |
|---|---|
| SoftAP SSID | `AvianLens-Setup-<4-HEX-MAC>` |
| WPA2 Passphrase | `BIRD-2026` (`BLE_POP_PIN`) |
| Gateway IP / HTTP Port | `http://192.168.4.1` (port `80`, DNS wildcard port `53`) |
| `GET /` (and `onNotFound`) | HTML Wi-Fi & API setup form |
| `POST /save` | `application/x-www-form-urlencoded`: `ssid`, `pass`, `api_url`, `api_key`, `device_id` (default `feeder-<4-HEX-MAC>`) |

- Firmware MUST validate non-empty `ssid` and `api_url` server-side, send HTTP `200` confirmation, pump/delay `>= 1200 ms`, and only then tear down SoftAP / connect STA.

---

## 2.5. Direct Wired USB Traffic via XIAO ESP32-S3 Header Pins (`D6` / `D7`)

Because the XIAO ESP32-S3 native USB-C `D-`/`D+` lines (`GPIO19`/`GPIO20`) are internal to the USB-C receptacle, wired USB serial traffic routed through the XIAO header pins uses **Hardware `UART0` (`Serial0`)** via an external USB-to-TTL/UART bridge (CP2102 / CH340 / FTDI):

| XIAO Header Pin | ESP32-S3 GPIO | Signal | Connection to USB-UART Adapter |
|---|---|---|---|
| **D6** | `GPIO43` (`U0TXD`) | `PIN_UART_TX` | Adapter `RXD` |
| **D7** | `GPIO44` (`U0RXD`) | `PIN_UART_RX` | Adapter `TXD` |
| **GND** | `GND` | Common Ground | Adapter `GND` |

- **Baud / Framing:** `115200 8N1` (no hardware flow control; `DTR=False`, `RTS=False`).
- **Dual-Port Support:** Firmware initializes `Serial0` on `GPIO43`/`GPIO44` (`USB_ROUTE_VIA_PINS=1`) and serves identical commands + logs on both `Serial0` (header pins `D6`/`D7`) and `Serial` (USB-C CDC when `ARDUINO_USB_CDC_ON_BOOT=1`). A dedicated `seeed_xiao_esp32s3_uart_pins` PlatformIO environment sets `ARDUINO_USB_CDC_ON_BOOT=0` so `Serial` maps directly to `D6`/`D7` UART0.
- **Line Commands (newline-terminated `\n`):**
  - `PING` → responds `<<PONG:AvianLens-<4-HEX-MAC>>>`
  - `PROV:<json>` → same 6-key JSON schema as BLE GATT (`pop`, `ssid`, `pass`, `api_url`, `api_key`, `device_id`); responds with status lines (`CONNECTING`, `CONNECTED:<ip>`, `WIFI_FAIL`, `AUTH_FAIL`, `JSON_ERR`).
  - `SNAP_USB` → captures XGA JPEG and streams `<<JPG_START:<len>>>` + raw JPEG bytes + `<<JPG_END>>` (or `<<JPG_ERR:<reason>>>`).
- **Backend Port Discovery (`backend/app/main.py`):** Recognizes both native Espressif USB-C (`VID 0x303A`) AND USB-to-UART bridges wired to `D6`/`D7`: Silicon Labs CP210x (`0x10C4`), WCH CH340/CH341 (`0x1A86`), FTDI (`0x0403`), Prolific (`0x067B`), and `/dev/cu.usbserial*` / `/dev/ttyUSB*` / `/dev/cu.usbmodem*` / `/dev/ttyACM*`.

---

## 3. ESP32-S3 → Backend HTTP/HTTPS Contract

### 3.1 Image Ingest
- **Endpoint:** `POST {api_url}/api/v1/ingest`
- **Headers:**
  - `Content-Type: image/jpeg`
  - `X-Device-Id: <device_id>`
  - `X-Api-Key: <api_key>` (required)
  - `X-Trigger: bird_perch | boot_test | manual_check`
  - `X-Distance-Mm: <int>` (always included, `0` if N/A in bench mode)
  - `X-Battery-Mv: <int>`
  - `X-Rssi: <int>`
  - `X-Fw-Version: <semver>`
- **Body:** Raw JPEG bytes (`1024×768` XGA)
- **Response (`2xx` JSON):**
  ```json
  {
    "cooldown_sec": 30,
    "ota_url": "https://avianlens-prod.onrender.com/api/v1/ota/firmware.bin"
  }
  ```
- **OTA Rollback Rule:** Firmware calls `confirmOtaImageIfPending()` ONLY after receiving HTTP `2xx` from `/api/v1/ingest` or `/api/v1/feeder/heartbeat`.

### 3.2 Heartbeat
- **Endpoint:** `POST {api_url}/api/v1/feeder/heartbeat`
- **Headers:** `Content-Type: application/json`, `X-Api-Key: <api_key>`
- **Request JSON:**
  ```json
  {
    "device_id": "feeder-A1B2",
    "battery_mv": 4100,
    "rssi": -65,
    "fw_version": "1.0.0",
    "boot_count": 12
  }
  ```
- **Response (`200` JSON):**
  ```json
  {
    "snapshot_requested": false,
    "cooldown_sec": 30,
    "ota_url": ""
  }
  ```

### 3.3 OTA Binary Download
- **Endpoint:** `GET {ota_url}` (resolved against `api_url` if relative; follows `301/302` redirects)
- **Headers:** `X-Api-Key: <api_key>` ONLY when `ota_url` shares origin with `api_url`
- **Response:** `200`, `Content-Length > 0`, raw ESP32 `.bin` image (optional `X-Firmware-SHA256` header verified if present)

---

## 4. iOS ↔ Cloud Backend (`https://avianlens-prod.onrender.com`)

### 4.1 Auth & Account Lifecycle (App Store Guideline 5.1.1(v))
- `GET /api/v1/auth/config` -> `{ "google_enabled": bool, "apple_enabled": bool }`
  - iOS MUST hide "Continue with Google" when `google_enabled == false`.
- `POST /api/v1/auth/signup` / `POST /api/v1/auth/login` / `POST /api/v1/auth/apple` / `POST /api/v1/auth/logout`
- `GET /api/v1/auth/google/start?platform=ios&redirect_scheme=avianlens`
  - Backend allowlists `redirect_scheme` to `{"avianlens"}` only.
- `GET /api/v1/auth/me` (`Authorization: Bearer <token>`)
- `GET /api/v1/user/export` (`Authorization: Bearer <token>`)
- `DELETE /api/v1/user/account` (`Authorization: Bearer <token>`) -> `200 OK`
  - Backend deletes user, sessions, preferences, `user_life_list`, `push_tokens` (NOT `user_push_tokens`), and owned `sightings`.
  - iOS immediately clears `cloudSyncedSightings`, auth tokens, and signed-in state from both `AccountSheet` and `LegalPrivacySheet`.

### 4.2 User Preferences & Life List Sync
- `GET /api/v1/user/preferences` & `PATCH /api/v1/user/preferences`
- `GET /api/v1/user/life-list` -> returns array of user's synced life-list entries.
- `POST /api/v1/user/life-list` -> upserts entries scoped strictly to authenticated `user_id` (IDOR-protected).
- `DELETE /api/v1/user/life-list/{entry_id}` -> deletes entry belonging to authenticated `user_id` (wired from `AvianLensStore.deleteSighting`).

### 4.3 Push Notifications & Experiments
- `POST /api/v1/push/register` (`Authorization: Bearer <token>` optional for anonymous local hub; required to bind `user_id`)
- `POST /api/v1/push/test` — **Requires** authenticated user OR valid `X-Api-Key` (never broadcasts to all users unauthenticated).
- `GET /api/v1/experiments?visitor_id=<uuid>` — Backend reads `visitor_id` query param first, falling back to `avianlens_vid` cookie, returning deterministic variant assignments.
- `GET /api/v1/flags?surface=app` — Polled on launch/foreground (not every 12 s).

---

## 5. iOS ↔ Local Hub (`http://avianlens.local:8000` or RFC-1918 LAN IP)
- `GET /api/v1/sightings?limit=50` -> raw JSON array `[Sighting, ...]`
- `GET /api/v1/lifelist` -> SQLite & PostgreSQL-compatible species rollup
- `GET /api/v1/analytics?device_id=<id>`
- `GET /api/v1/feeder/status/{device_id}`
- `POST /api/v1/feeder/check/{device_id}` (requires `X-Api-Key`)
- `PATCH /api/v1/feeder/settings/{device_id}` (requires `X-Api-Key`)
- `PATCH /api/v1/sightings/{id}` & `DELETE /api/v1/sightings/{id}` (requires auth or `X-Api-Key`)
- `POST /api/v1/mobile/photo` (`Content-Type: image/jpeg`, max 10 MB)
- `POST /api/v1/audio/identify` & `POST /api/v1/audio/sightings` (`Content-Type: audio/mp4`, max 10 MB)
