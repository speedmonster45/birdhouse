# AvianLens S3 — Weatherproof Smart Bird Feeder

Build-ready monorepo for a solar-powered, 3D-printed (Bambu Lab P2S), weatherproof smart bird feeder powered by a **Seeed Studio XIAO ESP32-S3 Sense**, dual-stage bird sensing (**AM312 PIR + VL53L1X/VL53L0X Time-of-Flight**), **Google SpeciesNet / AIY Birds V1** vision classification (+ optional Gemini 2.5 Flash field notes), **BLE + SoftAP + XIAO `D6`/`D7` UART-pin provisioning**, and a native **SwiftUI iOS / watchOS** app (`ios/`) with rich push notifications.

## Repository Layout

| Directory | Milestone | Contents |
|---|---|---|
| `docs/` | Architecture & QA | [ENGINEERING_DESIGN_DOCUMENT.md](docs/ENGINEERING_DESIGN_DOCUMENT.md), [VERIFICATION_CHECKLIST.md](docs/VERIFICATION_CHECKLIST.md) |
| `hardware/` | Phase 1 (Bench) | [BOM.csv](hardware/BOM.csv), [WIRING_AND_PINOUT.md](hardware/WIRING_AND_PINOUT.md) |
| `firmware/` | Phase 1–2 (Edge) | PlatformIO project for XIAO ESP32-S3 Sense, custom 8 MB dual-OTA partitions, deep-sleep camera SCCB standby, load-switched ToF, BLE + SoftAP provisioning, OTA with rollback |
| `backend/` | Phase 2 (Cloud/ML) | Dockerized FastAPI server, Google SpeciesNet / AIY Birds V1 LiteRT classifier, optional Gemini 2.5 Flash tie-breaker, dHash deduplication, rich push notifications, pytest suite |
| `cad/` | Phase 3–4 (3D Print) | Modular parametric OpenSCAD model (`P1`–`P13` + tolerance coupon), batch STL exporter, Bambu Lab P2S print settings & weatherproofing guide |
| `ios/` | Primary App | Native SwiftUI iOS, Control Center, watchOS & Watch Widgets app (`AvianLens S3`) — see [docs/PROTOCOL_CONTRACT.md](docs/PROTOCOL_CONTRACT.md) |
| `android/` | Companion (WIP) | Native Kotlin + Jetpack Compose companion app |
| `mobile/` | Legacy Prototype | Deprecated Expo React Native v1.0.0 prototype (superseded by `ios/`) |

## Quickstart (Zero-Xcode & Low-Storage Mode — < 250 MB Local Disk)

1. **Phase 1 — Flash Connected ESP32-S3 (`/dev/cu.usbmodem1101`)**
   - Review [hardware/WIRING_AND_PINOUT.md](hardware/WIRING_AND_PINOUT.md).
   - Flash firmware: `cd firmware && pio run -e seeed_xiao_esp32s3 -t upload` (or `-e seeed_xiao_esp32s3_vl53l0x` if using VL53L0X).
   - Focus lens at `220 mm`: `pio run -e focus_cal -t upload`.

2. **Phase 2 — Lightweight Native Python Backend (No Docker / No PyTorch Required)**
   - Download the 4.2 MB Google AIY Birds V1 model: `cd backend && ./download_models.sh`
   - Copy config: `cp backend/.env.example backend/.env` (add `GEMINI_API_KEY` for 0-MB cloud squirrel rejection & field notes).
   - Run natively (~120 MB venv):
     `cd backend && python3 -m venv .venv && source .venv/bin/activate && pip install -r requirements.txt && uvicorn app.main:app --host 0.0.0.0 --port 8000`

3. **Phase 3 — 3D Printing (Bambu Lab P2S)**
   - Export STL plates: `cd cad && ./export_plates.sh`
   - Slice in Bambu Studio following [cad/BAMBU_P2S_PRINT_GUIDE.md](cad/BAMBU_P2S_PRINT_GUIDE.md).

4. **Phase 4–5 — Mobile App (Zero Xcode via Expo Go) & Dual Wi-Fi Setup**
   - Install free **Expo Go** on your iPhone/Android, then run `cd mobile && npm install && npm start` and scan the QR code.
   - **Wi-Fi Provisioning (Zero Xcode):** On first boot or 3-sec magnet swipe, the feeder launches **both** SoftAP (`AvianLens-Setup-XXXX` → `http://192.168.4.1` in iPhone Safari) **and** BLE (`AvianLens-XXXX` → Chrome Web Bluetooth at `http://<your-mac-ip>:8000/setup`).
   - Complete sign-offs in [docs/VERIFICATION_CHECKLIST.md](docs/VERIFICATION_CHECKLIST.md).
