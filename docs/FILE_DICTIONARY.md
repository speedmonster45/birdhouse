# AvianLens S3 — Repository File & Format Dictionary

Complete reference of every file, directory, and file format in the AvianLens S3 monorepo, including what each file does and how to open or verify it.

---

## 1. Recommended Engineering File Formats & Verification Tools

| Domain | Best Printable / Verification Format | Native Authoring Format | What It Verifies |
|---|---|---|---|
| **Circuit Schematic & PCB** | **PDF / SVG Schematic Sheet** (`docs/diagrams/wiring_schematic.svg`) | **KiCad** (`.kicad_sch` / `.kicad_pcb`) | Electrical Rule Check (ERC), net connectivity, BOM export, test points (`TP1`–`TP4`) |
| **Point-to-Point Harness / Wiring** | **SVG / HTML Harness Diagram** | **QElectroTech** (`.qet`) or **WireViz** (`.yml`) | Wire gauges (`22 AWG`), colors, JST-PH/XH pinouts, panel-to-PCB cable routing |
| **System Architecture & RF Flow** | **SVG / Mermaid** (`docs/diagrams/system_and_rf_flow.svg` / `.dot` / `.mmd`) | **Graphviz** (`.dot`) / **Draw.io** (`.drawio`) / **Mermaid** (`.mmd`) | Wake-to-cloud data flow, `2.4 GHz` antenna keep-out (`>= 15 mm`), BLE/Wi-Fi/APNs paths |
| **RF Tech & Antenna Tuning** | **Touchstone S-Parameters** (`.s1p`) + **RF Keep-Out Diagram** | **NanoVNA Saver** (`.s1p` VSWR/S11 at `2412–2484 MHz`) + **KiCad RF** | Verifies return loss (`S11 <= -10 dB`) inside the White PLA enclosure away from `PLA-CF` & 18650 steel |
| **3D Enclosure & Mechanical** | **STL** (`cad/exports/`) + **PNG Cutaways** (`docs/cad_drawings/`) | **OpenSCAD** (`.scad`) -> **Bambu Studio** (`.3mf`) | Manifold check, support-free `45°` overhangs, `< 5h` P2S print-time budget, Layer 1 bed flatness |

---

## 2. Root & Documentation (`/` and `docs/`)

| Path | Format | Purpose |
|---|---|---|
| `README.md` | Markdown | Monorepo quickstart & architecture overview |
| `BOM.md` | Markdown | Consolidated purchasing checklist (electronics, power, optics, fasteners, filaments) |
| `render.yaml` | YAML | Cloud Blueprint deployment spec (`APP_ENV=prod` on `main`, `APP_ENV=dev` on `dev`) |
| `docs/README.md` | Markdown | Master presentation & documentation index |
| `docs/AvianLens_S3_Deliverable_Manual.html` | HTML5 + SVG | **Single-file printable deliverable** (schematic, RF flow, CAD renders, BOM, maintenance, file dictionary) |
| `docs/FILE_DICTIONARY.md` | Markdown | This file & format reference |
| `docs/MAINTENANCE_MANUAL.md` | Markdown | Field service, cleaning, solar/battery care, OTA recovery & troubleshooting |
| `docs/WIRING_AND_PINOUT.md` | Markdown | Power tree diagram, XIAO ESP32-S3 GPIO table, and RF/conformal coating rules |
| `docs/BAMBU_P2S_PRINT_GUIDE.md` | Markdown | Plate-by-plate Bambu Lab P2S print schedule & filament guide |
| `docs/VERIFICATION_CHECKLIST.md` | Markdown | Bench & field sign-off tests (lens focus, ToF gating, sleep current, weatherproofing) |
| `docs/APP_STORE_CONNECT_1_0.md` | Markdown | App Store Connect 1.0 metadata, privacy, GDPR/SEM & URLs |
| `docs/DEPLOYMENT_AND_CICD.md` | Markdown | Prod, Staging, and Local Home-Wi-Fi Hub deployment guide |
| `docs/diagrams/wiring_schematic.svg` | SVG | Printable engineering schematic & low-Iq harness sheet (`TP1`–`TP4`) |
| `docs/diagrams/system_and_rf_flow.dot` / `.svg` / `.mmd` | Graphviz / SVG / Mermaid | End-to-end system, power-gating, and `2.4 GHz` RF data flow diagram |
| `docs/cad_drawings/*.png` | PNG | Isometric & cutaway renders (`01`–`06`, including v3.3 `p6` cam carrier) |
| `docs/app_store_screenshots/*.png` | PNG | Verified iPhone (`1206×2622`) and 13-inch iPad (`2064×2752`) screenshots |

---

## 3. Hardware & CAD (`hardware/` and `cad/`)

| Path | Format | Purpose |
|---|---|---|
| `hardware/BOM.csv` | CSV | Spreadsheet-ready Bill of Materials (`U1`–`FIL`) |
| `hardware/SHOPPING_LIST_CHRISTMAS.md` | Markdown | Tiered prototype shopping & shipping triage |
| `hardware/WIRING_AND_PINOUT.md` | Markdown | Source hardware wiring & GPIO specification |
| `cad/feeder_parametric.scad` | OpenSCAD | Master parametric 3D model (`P1A`–`P1D`, `P2`–`P14`, `tolerance_coupon`) |
| `cad/export_plates.sh` | Bash + Python | Exports all STLs & PNGs, archives older builds to `cad/archive/`, enforces `< 5h` P2S gate |
| `cad/exports/PLA/*.stl` | STL | Matte Ivory/White PLA parts (`p1a`, `p1b`, `p1c`, `p1d`, `p2`, `p3`, `tolerance_coupon`) |
| `cad/exports/PLA-CF/*.stl` | STL | Matte Black PLA-CF parts (`p4` shroud, `p5` sled, `p6` v3.3 cam carrier, `p7`–`p9`) |
| `cad/exports/TPU/*.stl` | STL | TPU 95A seals & perch sleeve (`p10`–`p14`) |
| `cad/slices/*.gcode.3mf` | Bambu 3MF | Pre-sliced Bambu Lab P2S plates |

---

## 4. Firmware (`firmware/`)

| Path | Format | Purpose |
|---|---|---|
| `firmware/platformio.ini` | INI | Build environments (`seeed_xiao_esp32s3`, `seeed_xiao_esp32s3_uart_pins`, `seeed_xiao_esp32s3_vl53l0x`, `bench_cam_test`, `focus_cal`) |
| `firmware/include/pins.h` | C/C++ Header | Hardware GPIO mapping (`GPIO1`–`GPIO6`, `D6/D7` `GPIO43/44` UART0 USB pins, camera DVP, PDM mic, SD SPI) |
| `firmware/include/config.h` | C/C++ Header | Feature toggles, ToF gating bounds (`120–320 mm`), Wi-Fi/BLE/UART settings |
| `firmware/partitions_8mb_ota.csv` | CSV | Custom 8 MB Flash dual-OTA partition table with rollback support |
| `firmware/src/main.cpp` | C++ | Deep sleep, AM312 EXT1 wake, VL53L1X gating, JPEG capture, BLE/SoftAP provisioning, HTTPS upload |

---

## 5. Backend (`backend/`)

| Path | Format | Purpose |
|---|---|---|
| `backend/app/main.py` | Python (FastAPI) | API routes (`/api/v1/sightings`, `/privacy`, `/terms`, `/support`, `/marketing`, GDPR export/delete) |
| `backend/app/classifier.py` | Python | Google AIY Birds V1 LiteRT inference + optional Gemini 2.5 Flash tie-breaker |
| `backend/app/db.py` | Python | SQLite / Postgres persistence (sightings, user preferences, life list, dHash dedup) |
| `backend/app/auth.py` | Python | Google SSO, Sign in with Apple, and session token handling |
| `backend/app/push.py` | Python | APNs rich push notification dispatcher |
| `backend/app/feature_flags.py` / `experiments.py` | Python | Prod vs Dev feature flags and A/B experiment definitions |
| `backend/models/birds_v1.tflite` / `_labels.csv` | TFLite / CSV | Bundled 4.2 MB bird species classifier & label map |
| `backend/tests/test_api.py` | Python (pytest) | Automated API, auth, GDPR, and classifier verification tests |

---

## 6. Native Apple Apps & Scripts (`ios/` and `scripts/`)

| Path | Format | Purpose |
|---|---|---|
| `ios/project.yml` | XcodeGen YAML | Multi-target Xcode project definition (iOS/iPadOS, Controls, Watch, WatchWidgets) |
| `ios/AvianLens/` | Swift / SwiftUI | Main iPhone & iPad app (Day/Night feed, Audio Scanner, Live Camera, Biome Themes, Legal/Privacy) |
| `ios/AvianLensControls/` | Swift (WidgetKit) | iOS Control Center & Siri `OpenBirdSongScannerIntent` extension |
| `ios/AvianLensWatch/` | Swift (watchOS 10+) | Apple Watch Series 4+ companion app + `WatchSessionManager` |
| `ios/AvianLensWatchWidgets/` | Swift (WidgetKit) | Watch face complications synced via `group.com.nathangillespie.avianlens.s3` |
| `ios/Shared/` | Swift | Shared version (`1.5.1`), Biome Theme Engine, and Bird Activity Schedule Engine |
| `scripts/bump_version.py` | Python | Semantic version & build-number bumper across `ios/` and `mobile/` |
| `scripts/run_dev.sh` / `run_prod.sh` / `install_local_hub.sh` | Bash | Local dev, prod, and Raspberry Pi / Linux local hub launchers |
