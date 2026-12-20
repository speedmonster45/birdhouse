# Phased Build & Verification Checklist (AvianLens S3)

Sign off every pass criterion before moving to the next phase.

---

## Phase 1: Breadboard Bench & Power Validation
- [ ] **Pinout Continuity:** Verify zero shorts between `3V3`, `GND`, `+V_SENS_3V3`, and `BATT+` before inserting 18650 cells.
- [ ] **Battery Polarity & NTC Check:** Confirm `2× Protected 18650` cells are voltage-matched within `±0.05 V` before placing in parallel holder. Verify `10 kΩ` NTC reads `~10 kΩ` at room temp on BQ24074 `THERM` pin.
- [ ] **Lens Refocus @ 220 mm:** Flash `pio run -e focus_cal -t upload`, open local camera preview, loosen factory glue dot on OV2640/OV3660 M7 lens barrel, and rotate counter-clockwise until fine text at **220 mm** is razor-sharp. Confirm acceptable focus from `145–370 mm`. Lock threads with neutral-cure silicone.
- [ ] **Sensor Gating Test:** Hold hand at `200 mm` in front of AM312 + VL53L1X; verify serial monitor reports `EXT1 wake -> median ~200 mm -> capture`. Hold hand at `600 mm`; verify `dist > 320 mm -> immediate sleep (< 250 ms)`.
- [ ] **Current Measurement (CRITICAL):** Measure total battery rail current with PPK2 / multimeter:
  - Deep Sleep (camera in SCCB standby, `GPIO3` held LOW): **`< 0.50 mA`** (target `0.38–0.45 mA`).
  - Wi-Fi TX burst: zero brownout resets (`3V3` droop `< 120 mV`).
- [ ] **Sub-Zero Charge Cutoff:** Press an ice cube (in plastic bag) onto the NTC thermistor while solar/USB input is connected; confirm BQ24074 `CHG` LED turns OFF below `~2°C`.

---

## Phase 2: BLE Provisioning, Cloud ML & OTA Integration
- [ ] **Magnet Wakeup Test:** While feeder is in deep sleep, hold N52 magnet over reed switch for `3 s`; verify `EXT0` wake enters `AvianLens-XXXX` BLE advertising mode.
- [ ] **BLE Provisioning:** Use the native iOS **AvianLens S3** app (`ios/`) on a physical iPhone to pair with `AvianLens-XXXX`, transmit PoP + 2.4 GHz SSID/password + HTTPS API URL, and confirm ESP32 saves NVS, emits `CONNECTED:<ip>`, and joins Wi-Fi.
- [ ] **Concurrent SoftAP Provisioning:** While in provisioning mode (SoftAP runs concurrently with BLE — no timeout wait), join `AvianLens-Setup-XXXX` (`BIRD-2026`), open `http://192.168.4.1`, submit form, and verify HTTP 200 confirmation renders before reboot.
- [ ] **Wired XIAO Header-Pin USB/UART Traffic (`D6`/`D7`):** Connect USB-to-UART adapter (`RXD <- D6/GPIO43`, `TXD -> D7/GPIO44`, `GND <-> GND`) at `115200 8N1`; send `PING` (`<<PONG:...>>`), `SNAP_USB` (`<<JPG_START:...>>...<<JPG_END>>`), and `PROV:{...}`.
- [ ] **Backend Test Suite:** Run `cd backend && pytest` — verify all API tests pass.
- [ ] **ML Benchmark (30 Images):** Submit 15 local bird photos, 5 squirrel photos, 5 empty perches, and 5 dark frames:
  - Bird top-1 accuracy `>= 90%`.
  - Squirrel & empty-perch false push alerts: **`0%`**.
  - End-to-end trigger-to-push latency: **`< 6 s`**.
- [ ] **OTA & Automatic Rollback:** Upload a bumped `v1.0.1` binary to backend OTA endpoint; verify feeder flashes `ota_1` on heartbeat and boots cleanly. Test a deliberately broken Wi-Fi build and confirm bootloader rolls back to `ota_0`.

---

## Phase 3: Bambu Lab P2S Printing & Mechanical Fitment
- [ ] **Tolerance Coupon First:** Print `PART_TO_RENDER = "tolerance_coupon"` on Bambu Lab P2S. Verify:
  - M3 brass insert presses cleanly at `210°C` (PLA) / `225°C` (PLA-CF) without bulging walls.
  - TPU 95A gasket seats snugly into the `2.80 × 2.00 mm` groove and compresses smoothly.
  - Roof T-rail slides smoothly with `0.30 mm` clearance.
- [ ] **Full Part Set:** Print all 13 parts (`P1–P13`) per `cad/BAMBU_P2S_PRINT_GUIDE.md`.
- [ ] **UV Clear Coat:** Mask gasket grooves, threaded holes, and sliding rails; apply 3 thin coats of **Krylon UV-Resistant Matte Clear** to exterior PLA (`P1, P2, P3`) and cure 24 h.
- [ ] **Optical Windows & Mesh:** Bed side seed windows (`OPT3`) and front lens window (`OPT1`) with **GE Silicone II Neutral-Cure**. Glue 316 stainless 100-mesh screen over rear bottom labyrinth vent. Verify VL53L1X reads `220 mm ± 10 mm` through the `0.5 mm` cover window (`OPT2`) with zero crosstalk.

---

## Phase 4: IP54–IP65 Water Ingress, Thermal & RF Stress Test
- [ ] **10-Minute Hose-Spray Test (NO ELECTRONICS INSTALLED!):** Pack dry blue shop towels inside rear electronics bay and camera shroud. Bolt rear door with TPU gasket (`M3` screws tightened evenly in star pattern). Spray feeder from top, sides, and 45° upward angles for 10 min.
  - Pass criteria: **0 drops of moisture** inside rear bay or camera shroud; seed tray drains completely within `30 s`.
- [ ] **Solar Heat Soak:** Place assembled empty feeder in direct afternoon sun for 4 hours with a thermometer probe inside the rear bay. Verify rear bay `< 50°C` and zero PLA roof sagging beneath the 12 mm air-gapped solar panel.
- [ ] **Yard Wi-Fi RSSI Check:** Hold assembled feeder at the target yard mounting pole; verify telemetry dashboard shows RSSI **`> -78 dBm`**.

---

## Phase 5: Field Deployment & 14-Day Tuning
- [ ] Mount facing **North or East** (`1.5–1.8 m` height, squirrel-baffled pole) to avoid afternoon lens glare and direct midday PLA heating.
- [ ] Monitor 7-day battery voltage curve (`3.95–4.20 V` steady state).
- [ ] Review sightings feed for false triggers (`< 5%` target) and tune `MIN_PERCH_MM` / `MAX_PERCH_MM` or `species_cooldown_sec` if needed.
