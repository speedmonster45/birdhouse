# Bambu Lab P2S Print & Weatherproofing Assembly Guide

**Printer:** Bambu Lab P2S (256 × 256 × 256 mm, 0.4 mm hardened steel nozzle, Textured PEI plate)

## 1. Print Plates & Slicer Profiles (Bambu Studio)

| Plate | Parts | Filament | Layer | Wall Loops | Infill | Supports | Special P2S Notes |
|---|---|---|---|---|---|---|---|
| **0 (Test)** | `tolerance_coupon` | Matte White PLA | `0.20 mm` | 4 | 20% Gyroid | None | **Print first (15 min)** to verify M3 insert & T-rail clearance |
| **1** | `p1_body_pla` | Matte White/Ivory PLA | `0.20 mm` | **4** | 20% Gyroid | Tree Auto (build plate only) | Door/top glass vented (`chamber < 38°C`) |
| **2** | `p2_roof_pla`, `p3_rear_door_pla` | Matte White/Ivory PLA | `0.20 mm` | **4** | 20–25% Gyroid | None | Place roof upside-down (top surface flat on plate) |
| **3** | `p4_camera_shroud_placf`, `p5_elec_sled_placf`, `p6_cam_carrier_placf`, `p7_solar_rails_placf`, `p8_perch_spine_placf`, `p9_pole_bracket_placf` | Matte Black **PLA-CF** | `0.16 mm` (shroud/carrier) / `0.20 mm` (structural) | **4–5** | 25–40% Gyroid | Minimal Tree on `p4` front overhang | Use hardened steel 0.4 mm nozzle; `220°C` nozzle / `55°C` bed |
| **4** | `p10_rear_gasket_tpu`, `p11_cam_gasket_tpu`, `p12_grommets_tpu`, `p13_perch_sleeve_tpu` | **TPU 95A** (Charcoal / Orange) | `0.16–0.20 mm` | 2–3 | 100% Concentric (gaskets) / 25% Gyroid (perch) | None | **Dry TPU 6h @ 55°C.** Bypass AMS (external spool!). Apply glue stick release layer on Textured PEI; max volumetric speed `2.5 mm³/s` |

## 2. Post-Processing & Outdoor Sealing Steps

1. **Heat-Set Inserts:** Press all 22× `M3 × 5.7 mm` brass inserts flush into `p1_body_pla` and `p2_roof_pla` using a soldering iron at `210°C` (PLA) or `225°C` (PLA-CF). Let cool 60 s before threading screws.
2. **UV Clear Coat (Critical for PLA Survival):** Tape off gasket channels, T-rails, and M3 threads. Apply **3 light coats** of Krylon UV-Resistant Matte Clear to exterior PLA (`P1, P2, P3`), waiting 20 min between coats and curing 24 h.
3. **Optical Windows:** Bed side seed windows (`38×100×2 mm`) and front optical window (`55×40×2 mm`) with **GE Silicone II Neutral-Cure Clear** (never acetic-acid RTV). Glue `316` stainless `100-mesh` screen over the rear bottom vent pocket.
4. **Perch Assembly:** Slide `p13_perch_sleeve_tpu` over `p8_perch_spine_placf`, then bolt onto tray front with `2× M3×20 mm` 316 stainless screws.
5. **Final Torque:** Seat `p10_rear_gasket_tpu` dry into the rear groove, align `p3_rear_door_pla`, and tighten the 6× `M3×16 mm` stainless screws in a star pattern until snug (`~0.6 N·m` — do not crush PLA bosses).
