# Bambu Lab P2S Print-Time Schedule & Assembly Guide (v3 Ultra-Modular)

**Goal:** **ZERO supports** and **every single print plate between `55 min` and `2h 55m`** on your **Bambu Lab P2S** (`0.4 mm` hardened steel nozzle, Textured PEI plate) — easy to print one short plate per evening without risking a long overnight print!

---

## 1. Ultra-Fast Plate Schedule (ZERO Supports — Max Plate `~2h 55m`!)

| Plate | Parts on Plate | Filament | Layer / Walls / Infill | Supports | Est. Mass | Est. P2S Time |
|---|---|---|---|---|---|---|
| **0 (Test)** | `tolerance_coupon` | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | ~14 g | **~15 min** |
| **1A** | `p1a_hopper_front_pla` *(Front hopper + sealed dry cam pod + side windows)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | ~105 g | **~2h 10m** |
| **1B** | `p1c_elec_shell_rear_pla` *(Seamless 1-piece rear electronics bay + 6 mm air gap)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | ~88 g | **~1h 50m** |
| **1C** | `p1b_base_pedestal_pla` *(38° sloped seed ramp + lower pole bulkhead)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | ~72 g | **~1h 30m** |
| **1D** | `p1d_washable_tray_pla` *(Quick-detach slotted seed tray — slides off to wash!)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | ~44 g | **~55 min** |
| **2** | `p2_roof_pla` + `p3_rear_door_pla` *(Flat-underside sliding roof + upper rear door)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | ~130 g | **~2h 35m** |
| **3A** *(or 3)* | `p4` shroud + `p6` cam holder + `p8` 3-pc perch kit | Matte Black **PLA-CF** | `0.20 mm` / 4 walls / 25% Gyroid | **NONE** | ~62 g | **~1h 30m** |
| **3B** *(or 3)* | `p5` battery sled + `p7` solar standoffs + `p9` pole bracket | Matte Black **PLA-CF** | `0.20 mm` / 4 walls / 25% Gyroid | **NONE** | ~63 g | **~1h 25m** |
| **4** | `p10` rear door seal + `p11` cam seal + `p12` grommets + `p13` perch sleeve + `p14` base & conduit seals | **TPU 95A** (Charcoal / Orange) | `0.20 mm` / 100% gaskets, 20% perch / external spool | **NONE** | ~60 g | **~2h 35m** |

> **Why this 4-way split keeps waterproofing rock-solid while slashing print times:**
> - **Seamless Electronics Bay:** Splitting the tower front-to-back (`p1a` hopper vs `p1c` electronics box) keeps the rear electronics cavity as a **1-piece seamless shell** — zero new seams inside the electronics walls! Only the `Ø12 mm` wire pipe crosses `Y_SPLIT`, sealed tightly by TPU O-ring collar **`p14b`**.
> - **Roof Acts as a Structural Bridge:** Sliding `p2_roof_pla` onto the continuous dovetail rails locks `p1a` and `p1c` together at the top while 4× M3 stainless bolts lock them across the middle and `p1b_base_pedestal_pla` locks them across the bottom!
> - **55-Minute Replaceable Tray:** `p1d_washable_tray_pla` hooks onto front dovetails on `p1b` with 2× M3 screws so you can detach it in seconds to rinse wet hulls in the sink (or reprint in 55 min if chewed).

---

## 2. Fastener & Insert Tally (v3 Ultra-Modular)
- **M3 × 5.7 mm Brass Heat-Set Inserts (32 total):**
  - `p1a`: 4 camera shroud + 2 bottom base = `6`
  - `p1c`: 4 front mid-join + 6 rear door + 2 bottom base = `12`
  - `p1b`: 2 front tray lock + 4 lower pole bracket = `6`
  - `p1d`: 2 front perch mount = `2`
  - `p2`: 4 top solar standoff mounts = `4`
  - *(+2 spare from a standard 50-pc / 100-pc pack)*
- **M3 316 Stainless Screws:** `12× M3×10/12 mm` + `14× M3×16 mm` + `6× M3×20 mm`.
