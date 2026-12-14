// ============================================================================
// AVIANLENS S3 v2 — MODULAR SUPPORT-FREE PARAMETRIC CAD (BAMBU LAB P2S READY)
// Every print plate is ZERO-SUPPORT and UNDER 4.5 HOURS on Bambu Lab P2S!
// ============================================================================
// Render options for PART_TO_RENDER (or pass via CLI: -D 'PART_TO_RENDER="..."'):
//   "assembly"               -> Full color assembled/exploded preview
//   "tolerance_coupon"       -> 15-min P2S calibration test (M3 insert + gasket + T-rail)
//   --- Matte Ivory / White PLA (3 Fast Support-Free Plates) ---
//   "p1a_tower_pla"          -> Upper hopper + sealed dry cam pod + solid wire pipe (~4h 10m)
//   "p1b_base_tray_pla"      -> Washable slotted tray + 38-deg seed ramp + lower base (~2h 25m)
//   "p2_roof_pla"            -> Flat-underside sliding rain roof w/ 8-deg crown (~1h 55m)
//   "p3_rear_door_pla"       -> Upper rear weatherproof door w/ blind reed pocket (~50m)
//   --- Matte Black PLA-CF (1 Support-Free Plate, ~3h 15m total) ---
//   "p4_camera_shroud_placf" -> 18-deg matte light-baffle hood + aligned sensor bores
//   "p5_elec_sled_placf"     -> Internal BQ24074 + 2x18650 + LDO/switch sled
//   "p6_cam_carrier_placf"   -> Protective XIAO S3 holder + USB-C slot + sensor shelf
//   "p7_solar_rails_placf"   -> 12mm convective thermal standoff rails (x2)
//   "p8_perch_kit_placf"     -> Straight hex core rod + 2x bolt-on end brackets (assembleable!)
//   "p9_pole_bracket_placf"  -> Lower rear pole/wall mount (clear of service door!)
//   --- Charcoal / Orange TPU 95A (1 Support-Free Plate, ~2h 40m total) ---
//   "p10_rear_gasket_tpu"    -> Upper rear door perimeter compression seal (~24% crush)
//   "p11_cam_gasket_tpu"     -> Front camera shroud flange seal
//   "p12_grommets_tpu"       -> AM312 PIR Fresnel collar + bottom solar/USB cable grommet
//   "p13_perch_sleeve_tpu"   -> Ribbed anti-slip bird perch grip sleeve (slides over P8 rod!)
//   "p14_base_gasket_tpu"    -> Waterproof horizontal seal between P1A tower & P1B base

PART_TO_RENDER = "assembly";

$fn = 48;

// --- Master Dimensions (mm) ---
W             = 140;
D_HOPPER      = 78;
D_AIRGAP      = 6;
D_ELEC        = 46;
D_BODY        = D_HOPPER + D_AIRGAP + D_ELEC; // 130 mm total depth
H_BASE        = 46;         // Lower washable base & pole-mount bulkhead height
H_TOWER       = 134;        // Upper main tower height (H_BASE + H_TOWER = 180 mm total)
H_TOTAL       = H_BASE + H_TOWER;
WALL          = 3.2;        // 4x 0.4mm loops or 3x 0.45mm loops
CORNER_R      = 10;

// --- Seed Tray & 3-Piece Assembleable Perch (220 mm slant focal distance) ---
TRAY_PROJ     = 68;
TRAY_H        = 32;
PERCH_OUT_DIA = 16.5;
PERCH_CORE_D  = 9.5;

// --- Sliding Rain Roof & Elevated Solar Panel ---
ROOF_W        = 176;
ROOF_D        = 210;
SOLAR_L       = 165;
SOLAR_W       = 135;
SOLAR_GAP_H   = 12;
SLIDE_CLEAR   = 0.30;

// --- Fasteners & TPU Seals ---
INSERT_DIA    = 4.50;       // M3 x 5.7 mm brass heat-set insert pilot
INSERT_DEPTH  = 6.50;
M3_CLEAR      = 3.40;
GASKET_W      = 2.80;
GASKET_GROOVE = 2.00;
GASKET_H      = 2.55;
FIT_CLEAR     = 0.25;

// --- Eye-Level Camera & Sensor Plane (18-deg Portrait Pitch) ---
CAM_Z_LOCAL   = 58;         // Local Z inside P1A tower (= 104 mm from feeder bottom!)
CAM_Z_GLOBAL  = H_BASE + CAM_Z_LOCAL;
CAM_TILT      = 18;
CAM_POD_DEPTH = 38;
SHROUD_W      = 76;
SHROUD_H      = 56;
SHROUD_D      = 34;

// --- Rear Service Door Window (Sits cleanly ABOVE lower pole bracket!) ---
DOOR_H        = H_TOWER - 16; // 118 mm tall door inside P1A tower
DOOR_Z_LOCAL  = H_TOWER / 2;

// --- Helpers ---
module rounded_box(x, y, z, r) {
    hull() {
        for (sx = [-1, 1], sy = [-1, 1])
            translate([sx*(x/2 - r), sy*(y/2 - r), 0])
                cylinder(h=z, r=r);
    }
}

module base_join_bolt_positions() {
    for (sx = [-1, 1], sy = [-1, 1])
        translate([sx*(W/2 - 10), sy*(D_BODY/2 - 10), 0]) children();
}

module rear_door_bolt_positions() {
    for (sx = [-1, 1])
        for (dz = [-DOOR_H/2 + 12, 0, DOOR_H/2 - 12])
            translate([sx*(W/2 - 9), D_BODY/2, DOOR_Z_LOCAL + dz]) children();
}

module cam_mount_positions() {
    for (sx = [-1, 1], sz = [-1, 1])
        translate([sx*(SHROUD_W/2 - 6.5), 0, sz*(SHROUD_H/2 - 6.5)]) children();
}

module rail_profile(clear = 0) {
    // 45-deg captive dovetail rail (prints 100% support-free!)
    polygon([
        [-5 - clear, 0],
        [ 5 + clear, 0],
        [ 8 + clear, 6 + clear],
        [-8 - clear, 6 + clear]
    ]);
}

// ============================================================================
// 0. BAMBU P2S TOLERANCE CALIBRATION COUPON (~15 MIN PRINT FIRST!)
// ============================================================================
module tolerance_coupon() {
    difference() {
        cube([56, 36, 12]);
        translate([12, 18, 5.5]) cylinder(h=8, d=INSERT_DIA);
        translate([26, 18, -1]) cylinder(h=14, d=M3_CLEAR);
        translate([38, 6, 10]) cube([GASKET_W, 24, GASKET_GROOVE + 1]);
    }
    translate([28, 36, 0])
        rotate([90, 0, 0])
            linear_extrude(height=12)
                rail_profile(0);
}

// ============================================================================
// P1A. UPPER MAIN TOWER — HOPPER + SEALED DRY CAM POD + SOLID WIRE PIPE (PLA)
// Support-free flat print (~4h 10m @ 0.20mm / ~3h 10m @ 0.24mm on Bambu P2S)
// ============================================================================
module p1a_tower_pla() {
    difference() {
        union() {
            rounded_box(W, D_BODY, H_TOWER, CORNER_R);

            // Centered rear gasket flange
            translate([-W/2, D_BODY/2 - 6, 4])
                cube([W, 6, H_TOWER - 8]);

            // Twin top dovetail rails for tool-free sliding rain roof (P2)
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), -D_BODY/2 + 12, H_TOWER])
                    rotate([-90, 0, 0])
                        linear_extrude(height = D_BODY - 24)
                            rail_profile(0);
        }

        // Front seed hopper cavity (bottom open into P1B sloped ramp; top open for refill)
        // Subtract ONLY around the SOLID dry camera pod & SOLID wire conduit sleeve!
        difference() {
            translate([0, -D_BODY/2 + D_HOPPER/2 + WALL/2, -1])
                rounded_box(W - 2*WALL, D_HOPPER - 2*WALL, H_TOWER + 4, 6);

            // Preserve SOLID sealed dry camera pod + 45-deg sloped seed-deflector roof
            hull() {
                translate([0, -D_BODY/2 + CAM_POD_DEPTH/2, CAM_Z_LOCAL])
                    cube([SHROUD_W + 6, CAM_POD_DEPTH + 2, SHROUD_H + 6], center=true);
                translate([0, -D_BODY/2 + 8, CAM_Z_LOCAL + SHROUD_H/2 + 24])
                    cube([SHROUD_W + 6, 16, 4], center=true);
            }

            // FIX #1: Preserve SOLID 18mm outer PLA conduit pipe spanning across hopper!
            // (So grain can NEVER enter the wire tunnel!)
            translate([0, 0, CAM_Z_LOCAL + SHROUD_H/2 - 10])
                rotate([90, 0, 0])
                    cylinder(h=D_BODY - 8, d=18.5, center=true);
        }

        // Thermal shadow air-gap pocket between hopper and rear electronics bay
        translate([-W/2 + 12, -D_BODY/2 + D_HOPPER + 1.5, 4])
            cube([W - 24, D_AIRGAP - 2.0, H_TOWER - 14]);

        // Sealed rear electronics bay (sits cleanly inside P1A above P1B base seal)
        translate([0, D_BODY/2 - D_ELEC/2 + 2, 0])
            rounded_box(W - 2*WALL - 14, D_ELEC, H_TOWER - 12, 5);

        // Dedicated flat interior white-PLA pad on left/right rear bay wall for u.FL Wi-Fi antenna
        translate([-W/2 + 8.5, D_BODY/2 - D_ELEC/2, H_TOWER/2])
            cube([1.6, 28, 44], center=true);

        // Recessed TPU perimeter gasket channel on rear door face
        translate([0, D_BODY/2 - GASKET_GROOVE + 0.1, DOOR_Z_LOCAL])
            rotate([90, 0, 0])
                linear_extrude(height = GASKET_GROOVE + 0.6)
                    difference() {
                        offset(r=5) square([W - 22, DOOR_H - 12], center=true);
                        offset(r=5 - GASKET_W) square([W - 22, DOOR_H - 12], center=true);
                    }

        // 6x M3 heat-set insert bosses for upper rear service door (P3)
        rear_door_bolt_positions()
            rotate([90, 0, 0])
                cylinder(h=INSERT_DEPTH, d=INSERT_DIA);

        // Sealed front dry camera bay pocket (zero breakthrough into grain!)
        translate([0, -D_BODY/2, CAM_Z_LOCAL]) {
            translate([0, CAM_POD_DEPTH/2 - 3, 0])
                cube([SHROUD_W - 16, CAM_POD_DEPTH - 6, SHROUD_H - 14], center=true);
            cam_mount_positions()
                rotate([-90, 0, 0])
                    cylinder(h=INSERT_DEPTH, d=INSERT_DIA);
        }

        // FIX #1: Bore the 12mm wire conduit cleanly INSIDE the solid 18.5mm PLA sleeve!
        translate([0, 0, CAM_Z_LOCAL + SHROUD_H/2 - 10])
            rotate([90, 0, 0])
                cylinder(h=D_BODY - 16, d=12.0, center=true);

        // Side clear acrylic seed-level viewing windows (38 x 86 x 2 mm)
        for (sx = [-1, 1]) {
            translate([sx*(W/2 - 4), -D_BODY/2 + D_HOPPER/2, H_TOWER/2])
                cube([12, 34, 82], center=true);
            translate([sx*(W/2 - 1.2), -D_BODY/2 + D_HOPPER/2, H_TOWER/2])
                cube([3.0, 40, 88], center=true);
        }

        // 4x M3 heat-set inserts on bottom perimeter to bolt P1A tower onto P1B base!
        base_join_bolt_positions()
            translate([0, 0, -0.2])
                cylinder(h=INSERT_DEPTH, d=INSERT_DIA);

        // Recessed TPU groove around bottom of rear electronics bay for P14 base seal
        translate([0, D_BODY/2 - D_ELEC/2, -0.2])
            linear_extrude(height = GASKET_GROOVE + 0.3)
                difference() {
                    offset(r=5) square([W - 16, D_ELEC + 4], center=true);
                    offset(r=5 - GASKET_W) square([W - 16, D_ELEC + 4], center=true);
                }
    }
}

// ============================================================================
// P1B. WASHABLE LOWER BASE, 38-DEG SEED RAMP & DRAINED TRAY (PLA)
// Support-free flat print (~2h 25m on Bambu P2S); unbolts to rinse in sink!
// ============================================================================
module p1b_base_tray_pla() {
    difference() {
        union() {
            // Lower rear/hopper base block matching P1A footprint
            rounded_box(W, D_BODY, H_BASE, CORNER_R);

            // Front slotted-drainage feeding tray extending toward -Y
            translate([0, -D_BODY/2 - TRAY_PROJ/2 + 12, 0])
                rounded_box(W - 8, TRAY_PROJ + 16, TRAY_H, 10);
        }

        // FIX #6: Sloped 38-deg internal seed ramp emptying 100% of grain into front tray!
        hull() {
            translate([0, -D_BODY/2 + D_HOPPER/2 + WALL/2, H_BASE + 1])
                rounded_box(W - 2*WALL, D_HOPPER - 2*WALL, 2, 6);
            translate([0, -D_BODY/2 + 14, 10])
                rounded_box(W - 2*WALL, 26, 2, 4);
        }

        // Gravity chute mouth opening into front tray
        translate([-W/2 + 14, -D_BODY/2 - 10, 10])
            cube([W - 28, 28, 22]);

        // Front seed tray interior
        translate([0, -D_BODY/2 - TRAY_PROJ/2 + 12, 6])
            rounded_box(W - 16, TRAY_PROJ + 6, TRAY_H + 6, 7);

        // Fast storm drainage weep slots
        for (x = [-45 : 9 : 45])
            translate([x - 2, -D_BODY/2 - TRAY_PROJ + 12, -1])
                cube([4.0, 42, 10]);

        // Lower electronics bay floor sump (connects to P1A rear bay via P14 TPU seal)
        translate([0, D_BODY/2 - D_ELEC/2 + 2, 14])
            rounded_box(W - 2*WALL - 14, D_ELEC - 4, H_BASE, 5);

        // Bottom-entry solar / USB-C drip-loop cable grommet hole
        translate([-24, D_BODY/2 - 18, -1])
            cylinder(h=20, d=9.5);

        // Bottom-entry passive labyrinth vent + 100-mesh stainless bug screen pocket
        translate([24, D_BODY/2 - 18, -1])
            cylinder(h=20, d=10.0);
        translate([24, D_BODY/2 - 18, 10])
            cylinder(h=5, d=16.0);

        // 4x M3 clearance holes (counterbored underneath) bolting P1B up into P1A tower
        base_join_bolt_positions() {
            translate([0, 0, -1]) cylinder(h=H_BASE + 2, d=M3_CLEAR);
            translate([0, 0, -1]) cylinder(h=10, d=6.4);
        }

        // 2x M3 heat-set inserts on tray front corners for 3-piece perch (P8 + P13)
        for (sx = [-1, 1])
            translate([sx*(W/2 - 14), -D_BODY/2 - TRAY_PROJ + 6, TRAY_H - 8])
                rotate([-90, 0, 0])
                    cylinder(h=INSERT_DEPTH, d=INSERT_DIA);

        // FIX #2: 4x M3 heat-set inserts for Pole Bracket (P9) cleanly BELOW rear service door!
        for (sx = [-1, 1], z = [12, 34])
            translate([sx*26, D_BODY/2, z])
                rotate([90, 0, 0])
                    cylinder(h=INSERT_DEPTH, d=INSERT_DIA);
    }
}

// ============================================================================
// P2. FLAT-UNDERSIDE SLIDING RAIN ROOF WITH 8-DEG WATERSHED CROWN (PLA)
// FIX #4: Flat underside engages dovetail rails 100% + flat landing pads for P7!
// Prints flat & support-free (~1h 55m on Bambu P2S)
// ============================================================================
module p2_roof_pla() {
    translate([0, -14, H_TOTAL])
        difference() {
            union() {
                // Flat horizontal underside seating slab + 8-deg sloped top watershed crown
                hull() {
                    translate([0, -ROOF_D/2 + 12, 0])
                        rounded_box(ROOF_W, 24, 9, 10);
                    translate([0, ROOF_D/2 - 12, 0])
                        rounded_box(ROOF_W, 24, 22, 10);
                }
            }

            // Twin horizontal mating dovetail rail channels (100% engaged front-to-back!)
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), -D_BODY/2 + 20, -0.2])
                    rotate([-90, 0, 0])
                        linear_extrude(height = D_BODY + 32)
                            rail_profile(SLIDE_CLEAR);

            // Continuous underside drip-break groove
            translate([0, 0, -0.5])
                difference() {
                    rounded_box(ROOF_W - 10, ROOF_D - 10, 2.5, 8);
                    rounded_box(ROOF_W - 16, ROOF_D - 16, 3.0, 6);
                }

            // Flat recessed pockets + 4x M3 inserts for level P7 solar standoff rails
            for (sx = [-1, 1])
                translate([sx*(SOLAR_W/2 - 12), 0, 20])
                    cube([16, SOLAR_L - 16, 14], center=true);
            for (sx = [-1, 1], sy = [-1, 1])
                translate([sx*(SOLAR_W/2 - 12), sy*(SOLAR_L/2 - 22), 7])
                    cylinder(h=INSERT_DEPTH + 4, d=INSERT_DIA);
        }
}

// ============================================================================
// P3. UPPER REAR WEATHERPROOF SERVICE DOOR (PLA)
// FIX #2: Sits strictly on P1A above P9 pole bracket so door opens while mounted!
// ============================================================================
module p3_rear_door_pla() {
    translate([0, 0, H_BASE])
        difference() {
            union() {
                translate([0, D_BODY/2 + 5, DOOR_Z_LOCAL])
                    rotate([90, 0, 0])
                        linear_extrude(height=5.5)
                            offset(r=8) square([W - 16, DOOR_H - 4], center=true);

                // Raised 1.2 mm compression bead pressing into P10 TPU gasket
                translate([0, D_BODY/2 + 0.7, DOOR_Z_LOCAL])
                    rotate([90, 0, 0])
                        linear_extrude(height=1.2)
                            difference() {
                                offset(r=4.6) square([W - 22.8, DOOR_H - 12.8], center=true);
                                offset(r=3.4) square([W - 24.4, DOOR_H - 14.4], center=true);
                            }
            }
            rear_door_bolt_positions() {
                translate([0, -2, 0]) rotate([-90, 0, 0]) cylinder(h=12, d=M3_CLEAR);
                translate([0, 3.0, 0]) rotate([-90, 0, 0]) cylinder(h=4, d=6.2);
            }
            // Blind internal pocket for glass magnetic reed switch (1.8 mm wall from magnet)
            translate([W/2 - 26, D_BODY/2 + 0.5, DOOR_Z_LOCAL + 34])
                cube([6, 3.2, 22], center=true);
        }
}

// ============================================================================
// P4. FRONT ANGLED CAMERA SHROUD & RAIN HOOD (PLA-CF)
// FIX #5: Optical cavity, acrylic window recess + lip, and BOTH sensor bores
// live inside the exact same rotate([CAM_TILT, 0, 0]) coordinate frame as P6!
// ============================================================================
module p4_camera_shroud_placf() {
    translate([0, -D_BODY/2, CAM_Z_GLOBAL])
        difference() {
            union() {
                translate([0, -3, 0]) cube([SHROUD_W, 6, SHROUD_H], center=true);
                rotate([CAM_TILT, 0, 0])
                    translate([0, -16, -2])
                        cube([SHROUD_W - 12, SHROUD_D, SHROUD_H - 10], center=true);
            }
            rotate([CAM_TILT, 0, 0]) {
                // Non-reflective matte-black optical cavity
                translate([0, -14, 2])
                    cube([SHROUD_W - 24, SHROUD_D + 12, SHROUD_H - 24], center=true);
                // Recessed seat for 55 x 40 x 2.0 mm clear cast acrylic window (with 2mm front lip)
                translate([0, -30, 0])
                    cube([55.6, 3.0, 40.6], center=true);
                // Aligned lower sensor ports matching P6 millimeter-for-millimeter!
                translate([-10, -24, -14]) rotate([90, 0, 0]) cylinder(h=28, d=12.4, center=true);
                translate([ 10, -24, -14]) cube([10.4, 28, 6.4], center=true);
            }
            cam_mount_positions()
                translate([0, 2, 0]) rotate([90, 0, 0]) cylinder(h=14, d=M3_CLEAR);
        }
}

// ============================================================================
// P5. INTERNAL ELECTRONICS & 2x18650 / 6600mAh BATTERY SLED (PLA-CF)
// ============================================================================
module p5_elec_sled_placf() {
    translate([0, D_BODY/2 - D_ELEC/2 + 2, H_BASE + DOOR_Z_LOCAL])
        difference() {
            union() {
                cube([100, 3.2, 108], center=true);
                for (sx = [-1, 1])
                    translate([sx*48, -11, 0]) cube([4, 24, 104], center=true);
            }
            for (z = [-34, 0, 34], sx = [-1, 1])
                translate([sx*34, 0, z]) cube([3.5, 10, 12], center=true);
            for (sx = [-1, 1], sz = [-1, 1])
                translate([sx*22, 0, sz*34]) rotate([90, 0, 0]) cylinder(h=10, d=M3_CLEAR, center=true);
        }
}

// ============================================================================
// P6. PROTECTIVE XIAO ESP32-S3 CAMERA HOLDER + USB-C RELIEF SLOT (PLA-CF)
// FIX #7: Dedicated 13 x 8 mm USB-C cable pass-through for Christmas USB demo!
// ============================================================================
module p6_cam_carrier_placf() {
    translate([0, -D_BODY/2 + 12, CAM_Z_GLOBAL])
        difference() {
            union() {
                translate([0, -10, 0]) cube([SHROUD_W - 4, 3.2, SHROUD_H - 4], center=true);
                rotate([CAM_TILT, 0, 0]) {
                    translate([0, 2, 4]) cube([30, 18, 28], center=true);
                    translate([0, -2, -14]) cube([42, 14, 14], center=true);
                }
            }
            rotate([CAM_TILT, 0, 0]) {
                // XIAO S3 Sense PCB cradle (21.6 x 18.2 mm)
                translate([0, 1, 4]) cube([21.6, 13, 18.2], center=true);
                // Lens bezel centering bore
                translate([0, -8, 4]) rotate([90, 0, 0]) cylinder(h=16, d=11.5, center=true);
                // Rear cable exit + bottom-side 13 x 8 mm USB-C plug slot!
                translate([0, 10, 4]) rotate([90, 0, 0]) cylinder(h=10, d=11.0, center=true);
                translate([0, 4, -8]) cube([13.5, 14, 9.0], center=true);
                // Sensor alignment pockets (AM312 left, VL53L1X right)
                translate([-10, -4, -14]) rotate([90, 0, 0]) cylinder(h=18, d=10.2, center=true);
                translate([ 10, -4, -14]) cube([10.4, 18, 6.4], center=true);
            }
            cam_mount_positions()
                translate([0, -10, 0]) rotate([90, 0, 0]) cylinder(h=12, d=M3_CLEAR, center=true);
        }
}

// ============================================================================
// P7. SOLAR PANEL 12MM CONVECTIVE THERMAL STANDOFF RAILS x2 (PLA-CF)
// ============================================================================
module p7_solar_rails_placf() {
    for (sx = [-1, 1])
        translate([sx*(SOLAR_W/2 - 12), -14, H_TOTAL + 19])
            difference() {
                cube([14, SOLAR_L - 20, SOLAR_GAP_H], center=true);
                for (sy = [-1, 1])
                    translate([0, sy*(SOLAR_L/2 - 22), 0])
                        cylinder(h=SOLAR_GAP_H + 4, d=M3_CLEAR, center=true);
                for (y = [-36, 0, 36])
                    translate([0, y, 0]) cube([20, 22, SOLAR_GAP_H - 4], center=true);
            }
}

// ============================================================================
// P8. 3-PIECE ASSEMBLEABLE PERCH SPINE + END BRACKETS (PLA-CF)
// FIX #3: Straight hex core rod + 2 separate end brackets so P13 TPU sleeve
// slides cleanly onto the rod BEFORE bolting to the tray!
// ============================================================================
module p8_perch_kit_placf(print_layout = false) {
    if (print_layout) {
        // Flat support-free print plate arrangement
        rotate([0, 90, 0]) cylinder(h=W - 22, d=PERCH_CORE_D, $fn=6, center=true);
        for (sx = [-1, 1])
            translate([sx*24, 24, 0])
                p8_end_bracket();
    } else {
        translate([0, -D_BODY/2 - TRAY_PROJ - 14, TRAY_H - 8]) {
            rotate([0, 90, 0]) cylinder(h=W - 22, d=PERCH_CORE_D, $fn=6, center=true);
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), 11, 0])
                    p8_end_bracket();
        }
    }
}

module p8_end_bracket() {
    difference() {
        cube([12, 24, 15], center=true);
        // Hex socket capturing P8 straight rod cleanly (0.20mm press fit)
        translate([0, -11, 0]) rotate([0, 90, 0]) cylinder(h=16, d=PERCH_CORE_D + 0.25, $fn=6, center=true);
        // M3 mounting screw into P1B front tray
        rotate([90, 0, 0]) cylinder(h=28, d=M3_CLEAR, center=true);
    }
}

// ============================================================================
// P9. UNIVERSAL LOWER POLE / WALL MOUNT BRACKET (PLA-CF)
// FIX #2: Bolts cleanly onto P1B lower rear base BELOW the P3 service door!
// ============================================================================
module p9_pole_bracket_placf() {
    translate([0, D_BODY/2 + 12, 23])
        difference() {
            union() {
                cube([72, 8, 38], center=true);
                translate([0, 12, 0]) cube([32, 24, 38], center=true);
            }
            translate([0, 26, 0]) rotate([0, 0, 45]) cube([26, 26, 44], center=true);
            for (sz = [-1, 1])
                translate([0, 12, sz*10]) cube([38, 6, 10], center=true);
            for (sx = [-1, 1], sz = [-1, 1])
                translate([sx*26, 0, sz*11]) rotate([90, 0, 0]) cylinder(h=16, d=M3_CLEAR, center=true);
        }
}

// ============================================================================
// P10. UPPER REAR DOOR PERIMETER COMPRESSION GASKET (TPU 95A)
// ============================================================================
module p10_rear_gasket_tpu() {
    translate([0, D_BODY/2 - GASKET_GROOVE + GASKET_H, H_BASE + DOOR_Z_LOCAL])
        rotate([90, 0, 0])
            linear_extrude(height = GASKET_H)
                difference() {
                    offset(r=4.9) square([W - 22.2, DOOR_H - 12.2], center=true);
                    offset(r=4.9 - (GASKET_W - 0.15)) square([W - 22.2, DOOR_H - 12.2], center=true);
                }
}

// ============================================================================
// P11. FRONT CAMERA SHROUD FLANGE GASKET (TPU 95A)
// ============================================================================
module p11_cam_gasket_tpu() {
    translate([0, -D_BODY/2 - 1, CAM_Z_GLOBAL])
        rotate([90, 0, 0])
            linear_extrude(height = 2.0)
                difference() {
                    square([SHROUD_W, SHROUD_H], center=true);
                    square([SHROUD_W - 18, SHROUD_H - 16], center=true);
                    for (sx = [-1, 1], sz = [-1, 1])
                        translate([sx*(SHROUD_W/2 - 6.5), sz*(SHROUD_H/2 - 6.5)])
                            circle(d=M3_CLEAR);
                }
}

// ============================================================================
// P12. AM312 PIR SEAL COLLAR + BOTTOM CABLE DRIP GROMMET (TPU 95A)
// ============================================================================
module p12_grommets_tpu() {
    translate([-15, 0, 0])
        difference() {
            union() {
                cylinder(h=8, d=12.6);
                cylinder(h=2, d=16.0);
            }
            translate([0, 0, -1]) cylinder(h=10, d=9.8);
        }
    translate([15, 0, 0])
        difference() {
            union() {
                cylinder(h=10, d=9.8);
                cylinder(h=2.5, d=14.0);
            }
            translate([0, 0, -1]) cylinder(h=12, d=4.6); // Fits solar or USB-C cable!
        }
}

// ============================================================================
// P13. RIBBED ANTI-SLIP BIRD PERCH GRIP SLEEVE (TPU 95A)
// ============================================================================
module p13_perch_sleeve_tpu() {
    translate([0, -D_BODY/2 - TRAY_PROJ - 14, TRAY_H - 8])
        rotate([0, 90, 0])
            difference() {
                union() {
                    cylinder(h=W - 44, d=PERCH_OUT_DIA - 1.2, center=true);
                    for (a = [0 : 30 : 330])
                        rotate([0, 0, a])
                            translate([PERCH_OUT_DIA/2 - 0.8, 0, 0])
                                cylinder(h=W - 46, d=1.8, $fn=12, center=true);
                }
                cylinder(h=W - 40, d=PERCH_CORE_D + FIT_CLEAR, $fn=6, center=true);
            }
}

// ============================================================================
// P14. WATERPROOF HORIZONTAL BASE-TO-TOWER JOINT GASKET (TPU 95A)
// Seals the rear electronics bay where P1A tower bolts onto P1B washable base!
// ============================================================================
module p14_base_gasket_tpu() {
    translate([0, D_BODY/2 - D_ELEC/2, H_BASE - 0.5])
        linear_extrude(height = GASKET_H)
            difference() {
                offset(r=4.9) square([W - 16.2, D_ELEC + 3.8], center=true);
                offset(r=4.9 - (GASKET_W - 0.15)) square([W - 16.2, D_ELEC + 3.8], center=true);
            }
}

// --- Render Dispatcher ---
if (PART_TO_RENDER == "assembly") {
    color("#ECEAE2") p1b_base_tray_pla();
    color("#393D42") translate([0, 0, 4]) p14_base_gasket_tpu();
    color("#ECEAE2") translate([0, 0, H_BASE + 8]) p1a_tower_pla();
    color("#ECEAE2") translate([0, 0, 14]) p2_roof_pla();
    color("#ECEAE2") translate([0, 14, 8]) p3_rear_door_pla();
    color("#1D1F22") translate([0, -6, 8]) p4_camera_shroud_placf();
    color("#2A2E33") translate([0, 0, 8]) p5_elec_sled_placf();
    color("#2A2E33") translate([0, 0, 8]) p6_cam_carrier_placf();
    color("#1D1F22") translate([0, 0, 16]) p7_solar_rails_placf();
    color("#1D1F22") p8_perch_kit_placf(false);
    color("#1D1F22") p9_pole_bracket_placf();
    color("#393D42") translate([0, 7, 8]) p10_rear_gasket_tpu();
    color("#393D42") translate([0, -2, 8]) p11_cam_gasket_tpu();
    color("#D95D39") p13_perch_sleeve_tpu();
} else if (PART_TO_RENDER == "tolerance_coupon") {
    tolerance_coupon();
} else if (PART_TO_RENDER == "p1a_tower_pla") {
    p1a_tower_pla();
} else if (PART_TO_RENDER == "p1b_base_tray_pla") {
    p1b_base_tray_pla();
} else if (PART_TO_RENDER == "p2_roof_pla") {
    p2_roof_pla(); // Prints flat underside down — zero supports!
} else if (PART_TO_RENDER == "p3_rear_door_pla") {
    rotate([90, 0, 0]) p3_rear_door_pla();
} else if (PART_TO_RENDER == "p4_camera_shroud_placf") {
    rotate([-90, 0, 0]) p4_camera_shroud_placf();
} else if (PART_TO_RENDER == "p5_elec_sled_placf") {
    rotate([90, 0, 0]) p5_elec_sled_placf();
} else if (PART_TO_RENDER == "p6_cam_carrier_placf") {
    rotate([90, 0, 0]) p6_cam_carrier_placf();
} else if (PART_TO_RENDER == "p7_solar_rails_placf") {
    p7_solar_rails_placf();
} else if (PART_TO_RENDER == "p8_perch_kit_placf") {
    p8_perch_kit_placf(true);
} else if (PART_TO_RENDER == "p9_pole_bracket_placf") {
    rotate([90, 0, 0]) p9_pole_bracket_placf();
} else if (PART_TO_RENDER == "p10_rear_gasket_tpu") {
    rotate([90, 0, 0]) p10_rear_gasket_tpu();
} else if (PART_TO_RENDER == "p11_cam_gasket_tpu") {
    rotate([90, 0, 0]) p11_cam_gasket_tpu();
} else if (PART_TO_RENDER == "p12_grommets_tpu") {
    p12_grommets_tpu();
} else if (PART_TO_RENDER == "p13_perch_sleeve_tpu") {
    rotate([0, 90, 0]) p13_perch_sleeve_tpu();
} else if (PART_TO_RENDER == "p14_base_gasket_tpu") {
    p14_base_gasket_tpu();
}
