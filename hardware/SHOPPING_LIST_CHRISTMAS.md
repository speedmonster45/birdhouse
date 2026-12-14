# AvianLens S3 — Christmas Prototype Shopping List & Shipping Triage

**Order Date:** Dec 14, 2026  
**Target Cutoff:** **Dec 22, 2026** (8 days remaining)  
**Travel Note (FAA/TSA Rule):** Loose Li-Ion 18650 batteries & battery packs are **forbidden in checked airline luggage** — they MUST travel in **carry-on** (under 100 Wh; our pack is ~25 Wh so carry-on is legal) OR be shipped directly to your destination address!

---

## Decision Matrix: What to Ship Home vs. Ship to Destination

| Tier | Role | Critical for Christmas Demo? | Recommended Shipping |
|---|---|---|---|
| **Tier 1** | Mechanical assembly, optical glass, USB-C demo power | **YES (Must have by Dec 22)** | **Local Hardware Store (Same-Day)** + **Amazon Prime (1–2 Day)** |
| **Tier 2** | Smart Perch Triggers (VL53L1X + AM312 + Reed Switch) | **Nice-to-have** *(our `proto/v0-christmas-demo` branch works with Camera-Only motion detection even if delayed!)* | **Amazon Prime / Pololu Priority** (order today Dec 14 — arrives Dec 16–18) |
| **Tier 3** | Full Outdoor Solar + 18650 Battery System | **NOT needed for indoor/patio Christmas demo** (use USB-C wall adapter or USB power bank!) | **Ship to holiday destination OR wait until post-trip** (avoids airline battery hassle & holiday shipping crunch) |

---

## Tier 1 — CRITICAL for Christmas Demo (Order Today / Buy Locally)

| Item | Exact Spec | Qty | Est. Cost | Where to Buy (Fastest) |
|---|---|---|---|---|
| **2.4 GHz u.FL (IPEX) Wi-Fi Antenna** | 2.4 GHz FPC/dipole antenna with **IPEX / u.FL (MHF1)** connector (REQUIRED for XIAO ESP32-S3 Wi-Fi!) | 1–2 | \$6 | Amazon Prime (1–2 day): search `2.4GHz u.FL IPEX WiFi antenna ESP32` *(check original XIAO box too!)* |
| **M3 Heat-Set Inserts** | M3 × 5.7 mm (OD 4.6 mm) knurled brass inserts (Ruthex / CNC Kitchen / uxcell 100-pc) | 1 pack | \$10 | Amazon Prime (1–2 day): search `M3x5.7 brass heat set inserts` |
| **M3 Stainless Screw Kit** | M3 A4/316 (or 304) stainless socket cap screws (`M3×10`, `M3×16`, `M3×20` + washers) | 1 kit | \$11 | Amazon Prime (1–2 day): search `M3 stainless socket head cap screw assortment 10mm 16mm 20mm` |
| **Clear Cast Acrylic Sheet** | 2.0 mm (`0.080"`) clear cast acrylic (PMMA) — cut to `55×40 mm` lens + `2× 38×100 mm` seed windows | 1 sheet | \$8 | **Local Home Depot / Lowe's** (OPTIX 0.080" Acrylic Sheet — same-day!) or Amazon Prime |
| **Neutral-Cure Clear Silicone** | **GE Silicone II Clear (Window & Door)** — MUST be neutral cure (never acetic-acid RTV near PCB!) | 1 tube | \$7 | **Local Home Depot / Lowe's / Ace** (same-day) |
| **UV Matte Clear Spray Coat** | **Krylon UV-Resistant Clear Coating (Matte)** or Rust-Oleum Matte Clear Acrylic | 1 can | \$9 | **Local Home Depot / Lowe's / Michaels** (same-day) |
| **Demo Power Supply** | Any 5V/2A USB-C charger or USB power bank + 6 ft USB-C data/power cable | 1 | \$0–\$15 | Already owned / Amazon Prime (powers `proto/v0-christmas-demo`!) |

> **Tier 1 Subtotal:** **~\$45 USD** (all obtainable within 1–2 days!).

---

## Tier 2 — Perch Sensing Upgrade (`proto/v1-wired-sensors`, Order Today Dec 14)

| Item | Exact Spec | Qty | Est. Cost | Where to Buy |
|---|---|---|---|---|
| **VL53L1X ToF Breakout** | **Pololu #3415** (VL53L1X Carrier w/ 2.8V reg + level shifters) *OR* Adafruit #3967 *OR* Amazon VL53L1X breakout | 1 | \$14.95 | [Pololu #3415](https://www.pololu.com/product/3415) / [DigiKey](https://www.digikey.com/) / Amazon Prime (`VL53L1X breakout`) |
| **AM312 Mini PIR Sensor** | AM312 DC 2.7–12V Mini Pyroelectric PIR (`~15 µA`) — usually sold in 3–5 packs | 1 pack | \$7 | Amazon Prime (1–2 day): search `AM312 mini PIR motion sensor` |
| **Glass Reed Switch + N52 Magnet** | Normally-Open 2×14 mm magnetic reed switches + 10×3 mm N52 neodymium magnets | 1 pack | \$8 | Amazon Prime (1–2 day): search `2x14mm normally open glass reed switch` |
| **Dupont / Silicone Wire + Resistors** | 22 AWG silicone wire + resistor kit (`4.7 kΩ`, `100 kΩ`) + mini breadboard | 1 kit | \$10 | Amazon Prime (1–2 day) |

> **Tier 2 Subtotal:** **~\$40 USD** (if ordered Dec 14 via Prime/Pololu Priority Mail, arrives Dec 16–19).

---

## Tier 3 — Full Outdoor Solar & Deep-Sleep Kit (`proto/v2-solar-production`)

*If standard shipping slips past Dec 20, ship directly to your holiday destination or hold until you return so you don't carry loose Li-Ion cells through airport security:*

| Item | Exact Spec | Qty | Est. Cost | Recommended Vendor (Single-Order Consolidation!) |
|---|---|---|---|---|
| **Solar Charger** | **Adafruit Universal USB / DC / Solar Li-Ion Charger (bq24074) — Product #4755** | 1 | \$14.95 | [Adafruit #4755](https://www.adafruit.com/product/4755) or **DigiKey** (ships FedEx 2-Day!) |
| **Battery Pack (Easiest — Zero Soldering!)** | **Adafruit 3.7V 6600 mAh Protected Li-Ion Pack — Product #353** (pre-wired JST-PH plugs directly into #4755!) *OR* 2× Protected Button-Top Samsung 35E 18650 (69.8 mm!) + 70 mm parallel holder | 1 | \$29.50 *(or \$14 for 2×35E)* | [Adafruit #353](https://www.adafruit.com/product/353) (ships w/ #4755) OR [18650 Battery Store](https://www.18650batterystore.com/) |
| **6V 5W Waterproof Solar Panel** | 6V 5W Monocrystalline ETFE IP65 Panel (~165×135 mm, DC 5.5×2.1 mm plug) | 1 | \$13–\$25 | Amazon Prime (`6V 5W solar panel ETFE`) or [Adafruit #5366](https://www.adafruit.com/product/5366) |
| **Ultra-Low-Iq 3.3V Regulator** | **Pololu S7V8F3** (3.3V buck-boost) *OR* **XC6220B331MR** 3.3V 1A LDO (`8 µA` Iq) + **470 µF 6.3V low-ESR cap** | 1 | \$5 | [Pololu](https://www.pololu.com/) / **DigiKey** |
| **High-Side Sensor Load Switch** | **Pololu #2808** Mini MOSFET Switch (or TI TPS22860 breakout) | 1 | \$3.95 | [Pololu #2808](https://www.pololu.com/product/2808) (ships w/ VL53L1X!) |
| **10 kΩ NTC Thermistor** | 10 kΩ B=3950 NTC (wired to BQ24074 `THERM` for <2°C freeze protection) | 1 | \$1 | [Adafruit #372](https://www.adafruit.com/product/372) / DigiKey |
| **316 Stainless 100-Mesh Screen + Conformal Coat** | 100-mesh stainless wire cloth (vent bug screen) + MG Chemicals 422C Silicone Conformal Coat | 1 ea | \$18 | Amazon Prime |

### Pro Tip for Fast Pre-Dec-22 Consolidation
- **Order #1 (Amazon Prime + Local Home Depot):** All Tier 1 + AM312 + Reed Switch + 6V 5W Solar Panel.
- **Order #2 (DigiKey FedEx 2-Day — One Box!):** DigiKey stocks **Adafruit #4755 (BQ24074)**, **Pololu #3415 (VL53L1X)**, **Pololu #2808 (Load Switch)**, **10 kΩ NTC**, and **470 µF low-ESR caps** all in one warehouse — usually ships same day and arrives in 2 business days!
