# Bambu Lab P2S Print-Time Schedule & Assembly Guide (v3.2 — Verified `< 5h` per Part)

**Goal:** **ZERO supports** and **every single individual part strictly `< 5 hours`** on your **Bambu Lab P2S** (`0.4 mm` hardened steel nozzle, Textured PEI plate, `0.20 mm Standard` profile). Every volume below is measured directly from the exported STL meshes by `cad/export_plates.sh`, which also automatically moves older STLs & drawings into `cad/archive/<timestamp>/` so `cad/exports/` only ever contains the newest set!

---

## 1. Verified Single-Part Print Schedule (ZERO Supports — Strictly `< 5h` Each!)

| Plate | Part(s) | Filament | Layer / Walls / Infill | Supports | Measured STL Vol | Est. Mass | Conservative P2S Time |
|---|---|---|---|---|---|---|---|
| **0 (Test)** | `tolerance_coupon` | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | `27.0 cm³` | ~22 g | **~32 min** |
| **1A** | `p1a_hopper_front_pla` *(v3.2 stepped dry cam pod, 45° keel/deflector, top-load windows, proud dovetails)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | `295.1 cm³` | ~238 g | **~3h 25m–4h 40m** |
| **1B** | `p1b_base_pedestal_pla` *(Vaulted underside, continuous 38° gravity chute to Z=5 mm, lower pole bulkhead)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | `269.9 cm³` | ~218 g | **~3h 00m–4h 17m** |
| **1C** | `p1c_elec_shell_rear_pla` *(1-piece seamless rear electronics bay + 6 mm thermal air gap)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | `246.9 cm³` | ~199 g | **~2h 45m–3h 55m** |
| **1D** | `p1d_washable_tray_pla` *(Quick-detach slotted seed tray with 78 mm open-back gravity chute U-notch!)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | `89.0 cm³` | ~72 g | **~1h 05m–1h 29m** |
| **2A** | `p2_roof_pla` *(Slim-eave sliding rain roof with built-in front stop + top solar pocket)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | `210.9 cm³` | ~170 g | **~2h 25m–3h 25m** |
| **2B** | `p3_rear_door_pla` *(Upper rear weatherproof service door + blind reed-switch pocket)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | `90.2 cm³` | ~73 g | **~1h 05m–1h 30m** |
| **3A** | `p4` shroud (`1h 31m`) + `p6` cam holder (`47m`) + `p8` 3-pc perch (`30m`) | Matte Black **PLA-CF** | `0.20 mm` / 4 walls / 25% Gyroid | **NONE** | `112.7 cm³` | ~99 g | **~2h 45m** |
| **3B** | `p5` battery sled (`1h 07m`) + `p7` solar rails (`58m`) + `p9` pole bracket (`59m`) | Matte Black **PLA-CF** | `0.20 mm` / 4 walls / 25% Gyroid | **NONE** | `125.0 cm³` | ~110 g | **~3h 00m** |
| **4** | `p10` rear seal (`15m`) + `p11` cam seal (`25m`) + `p12` grommets (`10m`) + `p13` perch grip (`43m`) + `p14` base & conduit seals (`15m`) | **TPU 95A** (Charcoal / Orange) | `0.20 mm` / 100% gaskets, 20% perch / external spool | **NONE** | `25.9 cm³` | ~28 g | **~1h 50m** |

> **v3.2 Second-Pass Upgrades to `p1a_hopper_front_pla` (Upper-Front Hopper & Sealed Dry Camera Pod):**
> - **Stepped Dry Pod Geometry:** Front `84 × 64 × 10.5 mm` bulkhead holds all 4 M3 brass inserts with `>= 5.5 mm` solid plastic surround, then steps inward to a sleek `61.2 mm` dry camera housing — adding `+25 mm` wider seed flow channels on BOTH sides while cutting `> 215 cm³` of unnecessary mass.
> - **100% Support-Free Interior:** Both the top seed deflector AND the bottom keel pitch at `45°`; the interior vaulted ceiling stays behind the `54 × 40 mm` front gasket face so `p11_cam_gasket_tpu` seals completely flat; the `Ø12 mm` teardrop wire conduit sits dead-center on the dry pod back wall (`Z = 56 mm`) supported by a `45°` corbel arch.
> - **Top-Loading Side Acrylic Windows:** `25 × 86 × 2.0 mm` clear acrylic strips drop straight down from the top rim behind a solid `1.4 mm` outer PLA lip with `45°` diamond apertures — zero glue, zero outer breakout, zero supports.
> - **Proud Upward Dovetail Roof Rails:** Both `p1a` and `p1c` now project matching `+6 mm` upward dovetail rails that slide cleanly into `p2_roof_pla`'s rear-entry tracks up to a built-in front stop.

---

## 2. Re-Exporting & Automatic Archive Rotation
Run `./cad/export_plates.sh` any time you edit `cad/feeder_parametric.scad`:
- **Active newest files only:** `cad/exports/{PLA,PLA-CF,TPU,drawings}/`
- **Previous versions archived automatically:** `cad/archive/YYYY-MM-DD_HHMMSS/`
- **Automatic `< 5h` Gate:** Fails immediately if any exported STL exceeds 5 hours on Bambu Lab P2S.
