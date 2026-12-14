# Bambu Lab P2S Print-Time Budget & Assembly Guide (v2 Modular Split)

**Goal:** **ZERO supports** and **strictly `< 4.5 hours` per print plate** (well under your 6-hour cap!) on a **Bambu Lab P2S** (`0.4 mm` hardened steel nozzle, Textured PEI plate).

---

## 1. Plate-by-Plate Print-Time Schedule (All Support-Free!)

| Plate | Parts on Plate | Filament | Layer / Walls / Infill | Supports | Est. Mass | Est. P2S Print Time |
|---|---|---|---|---|---|---|
| **0 (Test)** | `tolerance_coupon` | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | ~14 g | **~15 min** |
| **1A** | `p1a_tower_pla` *(Upper hopper, sealed dry cam pod, solid wire pipe, rear bay)* | Matte Ivory PLA | `0.20 mm` *(or `0.24 mm`)* / 3 walls / 15% Gyroid | **NONE** | ~195 g | **~4h 10m** *(~3h 10m @ 0.24 mm)* |
| **1B** | `p1b_base_tray_pla` *(Washable slotted tray, 38° seed ramp, lower pole bulkhead)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | ~115 g | **~2h 25m** |
| **2** | `p2_roof_pla` + `p3_rear_door_pla` *(Flat-underside sliding roof + upper rear door)* | Matte Ivory PLA | `0.20 mm` / 3 walls / 15% Gyroid | **NONE** | ~135 g | **~2h 45m** |
| **3** | `p4_camera_shroud_placf` + `p5_elec_sled_placf` + `p6_cam_carrier_placf` + `p7_solar_rails_placf` + `p8_perch_kit_placf` + `p9_pole_bracket_placf` | Matte Black **PLA-CF** | `0.20 mm` / 4 walls / 20–30% Gyroid | **NONE** | ~125 g | **~3h 15m** |
| **4** | `p10_rear_gasket_tpu` + `p11_cam_gasket_tpu` + `p12_grommets_tpu` + `p13_perch_sleeve_tpu` + `p14_base_gasket_tpu` | **TPU 95A** (Charcoal / Orange) | `0.20 mm` / 3 walls / 100% gaskets, 20% perch | **NONE** | ~58 g | **~2h 40m** |

> **Why every plate stays under 4.5 hours with ZERO supports:**
> 1. Splitting the monolithic body into **Plate 1A (`p1a_tower_pla`)** and **Plate 1B (`p1b_base_tray_pla`)** eliminated 100% of the tall tree supports that previously blew up print time to 12 hours, AND lets you unbolt and wash the seed tray in the sink without touching the camera!
> 2. **TPU Seal Placement (`p14_base_gasket_tpu`)** sits in a recessed channel between Plate 1A and Plate 1B around the rear electronics bay, keeping the split completely IP65 watertight when clamped with 4× M3×16 mm stainless screws.
> 3. Giving `p2_roof_pla` a **flat horizontal underside** lets it print right-side-up with zero supports while keeping an `8°` watershed crown on top.
> 4. **Bambu Studio Speed Tip:** Use `0.20 mm Standard @BBL` with **3 walls** (`1.26 mm` wall width with `0.42 mm` line width) and **15% Gyroid** infill — plenty rigid outdoors without burning hours on unnecessary solid infill. For **Plate 1A**, switching to `0.24 mm Draft` cuts print time down to **~3h 10m** while Matte PLA hides layer lines cleanly.

---

## 2. Bambu Lab P2S Material Notes
- **PLA (Plates 0, 1A, 1B, 2):** Vent top glass / crack door (`chamber < 38°C`), `215°C` nozzle, `55°C` Textured PEI.
- **PLA-CF (Plate 3):** Uses P2S hardened steel `0.4 mm` nozzle natively; `220°C` nozzle, `55°C` bed.
- **TPU 95A (Plate 4):** Dry TPU at `55°C` for 6 h before printing. Feed via **external spool bypass** (do NOT put TPU 95A in AMS). Apply a thin glue-stick release layer on Textured PEI and cap max volumetric speed at `2.5 mm³/s`.

---

## 3. Assembly Sequence (After Printing & UV Clear-Coating Exterior PLA)
1. **Install M3×5.7 mm Brass Heat-Set Inserts (26 total):** `210°C` iron tip into `p1a` (6 rear door + 4 camera + 4 bottom base join), `p1b` (2 perch + 4 lower pole mount), and `p2` (4 solar standoff bosses).
2. **Join Base & Tower (`p1b` + `p14` + `p1a`):** Seat `p14_base_gasket_tpu` into `p1a`'s bottom electronics-bay groove, align `p1b_base_tray_pla` underneath, and tighten the 4× `M3×16 mm` stainless screws up from underneath.
3. **Assemble 3-Piece Perch (`p8` + `p13`):** Slide `p13_perch_sleeve_tpu` onto the straight `p8` PLA-CF hex core rod, press both `p8` end-clevis brackets onto the rod ends, and bolt onto the front tray with 2× `M3×20 mm` stainless screws.
4. **Mount Front Optics (`p6` + `p11` + `p4`):** Seat XIAO ESP32-S3 Sense into `p6` (routing USB-C cable through the bottom relief slot and solid `Ø12 mm` wire pipe to the rear bay!), seat `p11_cam_gasket_tpu`, bed the `55×40×2 mm` clear acrylic cover into `p4` with neutral-cure silicone, and bolt `p4 + p6` onto `p1a` with 4× `M3×16 mm` stainless screws.
5. **Rear Bay, Pole Bracket & Roof:** Bolt `p9` onto the lower `p1b` bulkhead (stays clear of the door!), install `p5` sled + `p10` TPU gasket + `p3` rear door (6× `M3×12 mm` screws), mount solar panel on `p7` standoffs atop `p2`, and slide `p2` onto `p1a`'s dovetail rails!
