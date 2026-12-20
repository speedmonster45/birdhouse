# AvianLens S3 — Field Operations & Maintenance Manual

**Model:** AvianLens S3 (v3.3 Hardware / App v1.5.1)  
**Target Environment:** Outdoor North/East-facing pole mount (`1.5–1.8 m` height, squirrel baffle recommended)

---

## 1. Routine Maintenance Schedule

| Interval | Task | Parts Involved | Time |
|---|---|---|---|
| **Weekly** | Empty damp/clumped seed, rinse tray, check side seed-level windows | `P1D` Washable Tray, `OPT3` | 3 min |
| **Monthly** | Wipe solar panel & camera/ToF optical windows with damp microfiber cloth | `PV1`, `OPT1`, `OPT2` | 2 min |
| **Quarterly / Seasonal** | Inspect TPU gaskets, silicone window beads, and 100-mesh vent screen for debris | `P10`, `P11`, `P14`, `MSH1` | 10 min |
| **Annual** | Check M3 stainless fasteners, battery health (`VBAT` in app), and refresh Krylon UV matte clear coat if chalking | `SCR1`, `B1`, `SEAL2` | 20 min |

---

## 2. Refilling Seed & Washing the Tray

1. **Refill Seed (Top Dovetail Roof `P2`):**
   - Slide `P2` rain roof **backward** along the twin dovetail rails (`P1A`/`P1C`).
   - Pour dry black-oil sunflower or safflower seed into `P1A` hopper (check level through side acrylic windows `OPT3`).
   - Slide `P2` **forward** until it hits the built-in front stop.
2. **Deep-Clean Seed Tray (`P1D`):**
   - Unscrew the **2× front lower M3 bolts** (`tray_join_bolts`) from `P1D` and slide `P1D` forward off `P1B`'s dovetail locks.
   - Scrub with warm soapy water (or mild 1:10 vinegar/water rinse), dry completely, and reinstall.
   - *Never submerge `P1A`, `P1B`, or `P1C`.*

---

## 3. Optical & Solar Care

- **Camera Window (`OPT1`) & ToF Window (`OPT2`):** Clean gently with a **soft microfiber cloth and plain water or lens cleaner**. Never use acetone, isopropyl alcohol on cast acrylic (can craze PMMA), or abrasive paper towels.
- **Solar Panel (`PV1`):** Keep leaves, bird droppings, and pollen off the ETFE surface. Confirm the `12 mm` air-gap standoffs (`P7`) are clear of spiderwebs so airflow cools the roof.
- **Thermal Charging Protection (`RT1`):** The `10 kΩ NTC` wired to `BQ24074 THERM` automatically pauses charging below **2 °C (35.6 °F)** and above **45 °C (113 °F)** to protect the 18650 Li-Ion cells. This is normal winter behavior—the feeder will continue running on stored battery capacity (`7000 mAh` ≈ several weeks of deep sleep).

---

## 4. Wi-Fi Re-Provisioning & Firmware Service

### Re-Pairing Wi-Fi (Zero-Disassembly Magnet Swipe)
1. Hold the **N52 magnet** against the blind reed-switch pocket (`SW1`) on the upper-right of the rear service door (`P3`) for **3 seconds**.
2. The XIAO ESP32-S3 wakes into dual provisioning mode:
   - **SoftAP:** Join `AvianLens-Setup-XXXX` and open `http://192.168.4.1` in Safari.
   - **BLE:** Open the AvianLens iOS app (or Chrome Web Bluetooth at `/setup`) and select `AvianLens-XXXX`.
3. Enter the new Wi-Fi SSID/password and save.

### Opening the Rear Service Bay (`P1C` / `P3`)
1. Bring the feeder indoors to a dry bench.
2. Remove the **6× M3 screws** around `P3` rear door.
3. Lift `P3` straight back, keeping `P10` TPU perimeter gasket seated in its groove.
4. Slide `P5` electronics sled out for inspection, USB-C firmware flashing, or 18650 cell replacement.
5. **Reassembly Check:** Confirm the **2.4 GHz u.FL antenna** stays adhered to the **Matte White PLA sidewall** (`>= 15 mm` away from 18650 steel cans and `P5` PLA-CF sled) and that `P10` gasket sits flat with no pinched wires.

---

## 5. Troubleshooting Quick-Reference

| Symptom | Likely Cause | Fix |
|---|---|---|
| **No captures when birds perch** | Dirty `OPT2` ToF window or `VL53L1X` reading outside `120–320 mm` | Wipe `OPT2`; verify `220 mm ± 10 mm` perch distance in serial monitor |
| **Blurry bird photos** | Camera lens focus shifted | Run `pio run -e focus_cal -t upload`, remove silicone dot, focus at `220 mm`, re-lock |
| **Weak Wi-Fi / dropped uploads** | u.FL antenna touching `P5` PLA-CF sled or 18650 cells | Reposition flat antenna onto Matte White PLA sidewall (`>= 15 mm` clearance) |
| **Battery drains in < 3 days** | High sleep current (`> 45 µA`) or `TPS22860` stuck ON | Check `TP3 (+V_SENS_3V3)` = `0.00 V` in deep sleep; verify `100 kΩ` pull-down on `D2 (GPIO3)` |
| **Condensation inside camera pod** | Pinched `P11` gasket or unsealed `OPT1` acrylic | Dry indoors with silica packet; reseat `P11` and re-bead `OPT1` with **GE Silicone II Neutral-Cure** |
| **Battery won't charge in winter** | Ambient temp `< 2 °C` triggering `BQ24074` NTC cutoff | Normal Li-Ion safety cutoff; bring `B1` indoors to warm up or wait for sunny afternoon |
