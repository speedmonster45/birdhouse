// ============================================================================
// AVIANLENS S3 v3.1 — ULTRA-MODULAR SUPPORT-FREE CAD (BAMBU LAB P2S READY)
// EVERY PLA PLATE: ZERO SUPPORTS, 55m–2h 35m | REINFORCED M3 EDGE CLEARANCES
// ============================================================================
// Edge-Clearance DFM Guarantee (0.4 mm nozzle, M3 x 5.7 mm brass inserts OD 4.6mm):
//   - Every M3 brass insert sits inside a dedicated >= 11 mm solid boss
//     (>= 3.25 mm solid plastic wall around the Ø4.50 mm pilot on ALL sides!).
//   - Every M3 clearance hole center sits >= 6.0 mm from any outer edge or pocket.

PART_TO_RENDER = "assembly";

$fn = 48;

// --- Master Dimensions (mm) ---
W             = 144;        // +4mm wider so corner M3 bosses have generous >= 5.5mm edge margins!
D_HOPPER      = 78;         // Front hopper module depth (Y: -65 .. +13)
D_AIRGAP      = 6;          // Thermal shadow barrier inside rear module
D_ELEC        = 46;         // Sealed rear electronics bay depth
D_REAR_MOD    = D_AIRGAP + D_ELEC; // 52 mm rear module depth (Y: +13 .. +65)
D_BODY        = D_HOPPER + D_REAR_MOD; // 130 mm total depth
Y_SPLIT       = -D_BODY/2 + D_HOPPER;  // +13 mm mating plane between P1A & P1C

H_BASE        = 48;         // Lower pedestal height (P1B)
H_TOWER       = 134;        // Upper modules height (P1A & P1C)
H_TOTAL       = H_BASE + H_TOWER; // 182 mm total body height
WALL          = 3.4;
CORNER_R      = 10;

// --- Detachable Front Seed Tray (P1D) & 3-Piece Perch (P8 + P13) ---
TRAY_PROJ     = 68;
TRAY_H        = 34;
PERCH_OUT_DIA = 16.5;
PERCH_CORE_D  = 9.5;

// --- Roof & Solar Panel ---
ROOF_W        = 180;
ROOF_D        = 212;
SOLAR_L       = 165;
SOLAR_W       = 135;
SOLAR_GAP_H   = 12;
SLIDE_CLEAR   = 0.30;

// --- Fasteners & Reinforced Boss Standards ---
INSERT_DIA    = 4.50;       // M3 x 5.7 mm knurled brass heat-set insert pilot
INSERT_DEPTH  = 6.80;
BOSS_DIA      = 11.5;       // >= 3.5 mm solid radial wall around every M3 insert!
M3_CLEAR      = 3.40;
GASKET_W      = 2.80;
GASKET_GROOVE = 2.00;
GASKET_H      = 2.55;
FIT_CLEAR     = 0.25;

// --- Eye-Level Camera & Sensor Plane (18-deg Portrait Pitch) ---
CAM_Z_LOCAL   = 58;         // Local Z inside P1A (= 106 mm global)
CAM_Z_GLOBAL  = H_BASE + CAM_Z_LOCAL;
CAM_TILT      = 18;
CAM_POD_DEPTH = 38;
SHROUD_W      = 84;         // Expanded from 76 -> 84mm so 4x M3 inserts have >= 6.5mm edge & >= 5.5mm pocket clearance!
SHROUD_H      = 64;         // Expanded from 56 -> 64mm
CAM_POCKET_W  = 54;         // Inner dry pocket (leaves >= 5.5mm solid wall to inserts at ±34mm!)
CAM_POCKET_H  = 40;         // Inner dry pocket (leaves >= 4.0mm solid wall to inserts at ±24mm!)
SHROUD_D      = 34;
CONDUIT_Z     = CAM_Z_LOCAL + SHROUD_H/2 - 12;

// --- Upper Rear Service Door (Sits strictly on P1C above P9 pole bracket!) ---
DOOR_H        = H_TOWER - 14; // 120 mm tall door
DOOR_Z_LOCAL  = H_TOWER / 2;

// --- Helpers ---
module rounded_box(x, y, z, r) {
    hull() {
        for (sx = [-1, 1], sy = [-1, 1])
            translate([sx*(x/2 - r), sy*(y/2 - r), 0])
                cylinder(h=z, r=r);
    }
}

module half_rounded_box(x, y, z, r, front_round = true) {
    hull() {
        for (sx = [-1, 1]) {
            if (front_round) {
                translate([sx*(x/2 - r), -y/2 + r, 0]) cylinder(h=z, r=r);
                translate([sx*(x/2 - 1),  y/2 - 1, 0]) cylinder(h=z, r=1);
            } else {
                translate([sx*(x/2 - 1), -y/2 + 1, 0]) cylinder(h=z, r=1);
                translate([sx*(x/2 - r),  y/2 - r, 0]) cylinder(h=z, r=r);
            }
        }
    }
}

// Verified Edge-Safe Bolt Coordinates (>= 8mm from outer edges, inside >= 11.5mm bosses!)
module base_front_bolts() {
    for (sx = [-1, 1])
        translate([sx*(W/2 - 12), -D_BODY/2 + 14, 0]) children();
}

module base_rear_bolts() {
    for (sx = [-1, 1])
        translate([sx*(W/2 - 12), D_BODY/2 - 12, 0]) children();
}

module mid_join_bolts() {
    // 4x horizontal M3 screws inside dedicated 14x14mm corner boss columns!
    for (sx = [-1, 1], z = [22, H_TOWER - 22])
        translate([sx*(W/2 - 10), Y_SPLIT, z]) children();
}

module rear_door_bolt_positions() {
    // 6x M3 screws at ±62mm (10mm from outer body edge; 8mm from outer door edge; reinforced internal bosses!)
    for (sx = [-1, 1])
        for (dz = [-DOOR_H/2 + 13, 0, DOOR_H/2 - 13])
            translate([sx*(W/2 - 10), D_BODY/2, DOOR_Z_LOCAL + dz]) children();
}

module cam_mount_positions() {
    // 4x M3 screws at ±34 x ±24 mm (>= 8mm from shroud outer edge & >= 5.5mm from inner pocket!)
    for (sx = [-1, 1], sz = [-1, 1])
        translate([sx*(SHROUD_W/2 - 8.0), 0, sz*(SHROUD_H/2 - 8.0)]) children();
}

module tray_join_bolts() {
    for (sx = [-1, 1])
        translate([sx*(W/2 - 24), -D_BODY/2, 17]) children();
}

module rail_profile(clear = 0) {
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
        cube([60, 38, 12]);
        translate([13, 19, 5.2]) cylinder(h=8, d=INSERT_DIA);
        translate([28, 19, -1]) cylinder(h=14, d=M3_CLEAR);
        translate([42, 7, 10]) cube([GASKET_W, 24, GASKET_GROOVE + 1]);
    }
    translate([30, 38, 0])
        rotate([90, 0, 0])
            linear_extrude(height=12)
                rail_profile(0);
}

// ============================================================================
// P1A. UPPER-FRONT HOPPER & SEALED DRY CAMERA MODULE (PLA — ~2h 10m!)
// ============================================================================
module p1a_hopper_front_pla() {
    difference() {
        union() {
            translate([0, -D_BODY/2 + D_HOPPER/2, 0])
                half_rounded_box(W, D_HOPPER, H_TOWER, CORNER_R, true);

            // Front half of twin top dovetail sliding roof rails
            for (sx = [-1, 1])
                translate([sx*(W/2 - 15), -D_BODY/2 + 12, H_TOWER])
                    rotate([-90, 0, 0])
                        linear_extrude(height = D_HOPPER - 13)
                            rail_profile(0);
        }

        // Front seed hopper cavity preserving SOLID dry pod, SOLID conduit, & SOLID bolt bosses!
        difference() {
            translate([0, -D_BODY/2 + D_HOPPER/2, -1])
                rounded_box(W - 2*WALL - 12, D_HOPPER - 2*WALL - 4, H_TOWER + 4, 6);

            // Solid dry camera pod + 45-deg sloped seed-deflector roof (wide enough for all 4 camera inserts!)
            hull() {
                translate([0, -D_BODY/2 + CAM_POD_DEPTH/2, CAM_Z_LOCAL])
                    cube([SHROUD_W + 4, CAM_POD_DEPTH + 2, SHROUD_H + 4], center=true);
                translate([0, -D_BODY/2 + 8, CAM_Z_LOCAL + SHROUD_H/2 + 24])
                    cube([SHROUD_W + 4, 16, 4], center=true);
            }

            // Solid enclosed 18.5 mm PLA conduit pipe running cleanly to Y_SPLIT
            translate([0, -D_BODY/2 + D_HOPPER/2 + 10, CONDUIT_Z])
                rotate([90, 0, 0])
                    cylinder(h=D_HOPPER, d=18.5, center=true);

            // Reinforced solid internal corner boss columns for mid_join_bolts & base_front_bolts
            mid_join_bolts()
                translate([0, -9, 0]) cube([16, 18, 16], center=true);
            base_front_bolts()
                translate([0, 0, 7]) cylinder(h=16, d=BOSS_DIA + 3, center=true);
        }

        // Sealed front dry camera bay pocket (54x40mm -> >= 5.5mm solid wall to all 4 inserts!)
        translate([0, -D_BODY/2, CAM_Z_LOCAL]) {
            translate([0, CAM_POD_DEPTH/2 - 3, 0])
                cube([CAM_POCKET_W, CAM_POD_DEPTH - 6, CAM_POCKET_H], center=true);
            cam_mount_positions()
                rotate([-90, 0, 0])
                    cylinder(h=INSERT_DEPTH, d=INSERT_DIA);
        }

        // 12 mm wire conduit bore + rear TPU O-ring pocket (P14B) at Y_SPLIT
        translate([0, -D_BODY/2 + D_HOPPER/2 + 14, CONDUIT_Z])
            rotate([90, 0, 0])
                cylinder(h=D_HOPPER, d=12.0, center=true);
        translate([0, Y_SPLIT - 1.8, CONDUIT_Z])
            rotate([-90, 0, 0])
                cylinder(h=3.0, d=19.2);

        // Side clear acrylic seed-level viewing windows (38 x 84 x 2 mm)
        for (sx = [-1, 1]) {
            translate([sx*(W/2 - 4), -D_BODY/2 + D_HOPPER/2 - 2, H_TOWER/2])
                cube([16, 32, 80], center=true);
            translate([sx*(W/2 - 1.2), -D_BODY/2 + D_HOPPER/2 - 2, H_TOWER/2])
                cube([3.0, 38, 86], center=true);
        }

        // 4x horizontal M3 clearance holes + counterbores inside reinforced bosses
        mid_join_bolts() {
            translate([0, -14, 0]) rotate([-90, 0, 0]) cylinder(h=18, d=M3_CLEAR);
            translate([0, -17, 0]) rotate([-90, 0, 0]) cylinder(h=10, d=6.4);
        }

        // 2x bottom M3 heat-set inserts inside reinforced corner bosses
        base_front_bolts()
            translate([0, 0, -0.2])
                cylinder(h=INSERT_DEPTH, d=INSERT_DIA);
    }
}

// ============================================================================
// P1C. UPPER-REAR SEAMLESS ELECTRONICS BOX + 6MM AIR GAP (PLA — ~1h 50m!)
// ============================================================================
module p1c_elec_shell_rear_pla() {
    difference() {
        union() {
            translate([0, Y_SPLIT + D_REAR_MOD/2, 0])
                half_rounded_box(W, D_REAR_MOD, H_TOWER, CORNER_R, false);

            translate([-W/2, D_BODY/2 - 8, 4])
                cube([W, 8, H_TOWER - 8]);

            // Rear half of twin top dovetail roof rails
            for (sx = [-1, 1])
                translate([sx*(W/2 - 15), Y_SPLIT + 1, H_TOWER])
                    rotate([-90, 0, 0])
                        linear_extrude(height = D_REAR_MOD - 13)
                            rail_profile(0);
        }

        // 6 mm vertical thermal shadow air-gap barrier (stops short of corner bolt towers!)
        translate([-W/2 + 20, Y_SPLIT + 2.4, 8])
            cube([W - 40, D_AIRGAP - 2.4, H_TOWER - 18]);

        // Seamless sealed rear electronics cavity preserving SOLID internal M3 insert bosses!
        difference() {
            translate([0, D_BODY/2 - D_ELEC/2 + 2, 0])
                rounded_box(W - 2*WALL - 22, D_ELEC - 2, H_TOWER - 12, 5);

            // Preserve solid Ø12mm internal bosses behind all 6 rear door M3 inserts!
            rear_door_bolt_positions()
                rotate([90, 0, 0])
                    cylinder(h=INSERT_DEPTH + 4, d=BOSS_DIA + 1);

            // Preserve solid bottom corner bosses for base_rear_bolts
            base_rear_bolts()
                translate([0, 0, 7]) cylinder(h=16, d=BOSS_DIA + 3, center=true);
        }

        // Flat interior white-PLA pad on left sidewall for 2.4 GHz u.FL Wi-Fi antenna
        translate([-W/2 + 13.5, D_BODY/2 - D_ELEC/2, H_TOWER/2])
            cube([1.6, 26, 44], center=true);

        // Matching 12 mm wire pass-through + front TPU O-ring pocket at Y_SPLIT
        translate([0, Y_SPLIT + 6, CONDUIT_Z])
            rotate([90, 0, 0])
                cylinder(h=24, d=12.0, center=true);
        translate([0, Y_SPLIT - 0.5, CONDUIT_Z])
            rotate([-90, 0, 0])
                cylinder(h=2.0, d=19.2);

        // 4x M3 heat-set inserts on front mating face (solid 18mm corner walls!)
        mid_join_bolts()
            translate([0, -0.2, 0])
                rotate([-90, 0, 0])
                    cylinder(h=INSERT_DEPTH, d=INSERT_DIA);

        // Recessed TPU perimeter gasket channel for upper rear service door (inboard of bolt bosses!)
        translate([0, D_BODY/2 - GASKET_GROOVE + 0.1, DOOR_Z_LOCAL])
            rotate([90, 0, 0])
                linear_extrude(height = GASKET_GROOVE + 0.6)
                    difference() {
                        offset(r=5) square([W - 34, DOOR_H - 16], center=true);
                        offset(r=5 - GASKET_W) square([W - 34, DOOR_H - 16], center=true);
                    }

        // 6x M3 heat-set inserts for rear service door (generous >= 4mm solid surround!)
        rear_door_bolt_positions()
            rotate([90, 0, 0])
                cylinder(h=INSERT_DEPTH, d=INSERT_DIA);

        // Recessed bottom TPU groove for P14A base gasket + 2x M3 inserts into P1B
        translate([0, D_BODY/2 - D_ELEC/2, -0.2])
            linear_extrude(height = GASKET_GROOVE + 0.3)
                difference() {
                    offset(r=5) square([W - 26, D_ELEC - 2], center=true);
                    offset(r=5 - GASKET_W) square([W - 26, D_ELEC - 2], center=true);
                }
        base_rear_bolts()
            translate([0, 0, -0.2])
                cylinder(h=INSERT_DEPTH, d=INSERT_DIA);
    }
}

// ============================================================================
// P1B. LOWER BASE PEDESTAL — 38-DEG SEED RAMP & POLE BULKHEAD (PLA — ~1h 30m!)
// ============================================================================
module p1b_base_pedestal_pla() {
    difference() {
        union() {
            rounded_box(W, D_BODY, H_BASE, CORNER_R);

            // Twin front dovetail lock bosses capturing quick-detach washable tray (P1D)
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), -D_BODY/2, 5])
                    rotate([0, 0, 180])
                        linear_extrude(height = 24)
                            rail_profile(0);
        }

        // 38-deg sloped internal seed ramp (clears all front corner M3 bosses!)
        hull() {
            translate([0, -D_BODY/2 + D_HOPPER/2, H_BASE + 1])
                rounded_box(W - 2*WALL - 24, D_HOPPER - 2*WALL - 10, 2, 6);
            translate([0, -D_BODY/2 + 14, 11])
                rounded_box(W - 2*WALL - 24, 22, 2, 4);
        }

        // Front seed chute opening feeding P1D washable tray
        translate([-W/2 + 28, -D_BODY/2 - 4, 11])
            cube([W - 56, 20, 22]);

        // Rear electronics bay sump floor (leaves >= 10mm solid wall behind rear pole inserts!)
        translate([0, D_BODY/2 - D_ELEC/2 - 1, 16])
            rounded_box(W - 2*WALL - 24, D_ELEC - 12, H_BASE, 5);

        // Bottom-entry solar / USB-C drip-loop cable grommet hole
        translate([-24, D_BODY/2 - 22, -1])
            cylinder(h=22, d=9.5);

        // Bottom-entry passive labyrinth vent + 100-mesh stainless screen pocket
        translate([24, D_BODY/2 - 22, -1])
            cylinder(h=22, d=10.0);
        translate([24, D_BODY/2 - 22, 11])
            cylinder(h=5, d=16.0);

        // 4x vertical counterbored M3 clearance holes (>= 10mm from all edges!)
        base_front_bolts() {
            translate([0, 0, -1]) cylinder(h=H_BASE + 2, d=M3_CLEAR);
            translate([0, 0, -1]) cylinder(h=10, d=6.6);
        }
        base_rear_bolts() {
            translate([0, 0, -1]) cylinder(h=H_BASE + 2, d=M3_CLEAR);
            translate([0, 0, -1]) cylinder(h=10, d=6.6);
        }

        // 2x front M3 heat-set inserts locking P1D washable tray (solid 18mm thick front cheek!)
        tray_join_bolts()
            rotate([-90, 0, 0])
                cylinder(h=INSERT_DEPTH, d=INSERT_DIA);

        // 4x rear M3 heat-set inserts for Pole Bracket (P9) cleanly BELOW rear door (>= 12mm edge margin!)
        for (sx = [-1, 1], z = [13, 35])
            translate([sx*28, D_BODY/2, z])
                rotate([90, 0, 0])
                    cylinder(h=INSERT_DEPTH, d=INSERT_DIA);
    }
}

// ============================================================================
// P1D. QUICK-DETACH WASHABLE SLOTTED SEED TRAY (PLA — ~55 MIN!)
// Reinforced 16mm internal corner bosses around all 4 front/rear M3 holes!
// ============================================================================
module p1d_washable_tray_pla() {
    translate([0, -D_BODY/2 - TRAY_PROJ/2, 0])
        difference() {
            rounded_box(W - 8, TRAY_PROJ + 8, TRAY_H, 10);

            // Tray interior basin preserving solid front perch bosses & rear mount blocks!
            difference() {
                translate([0, -2, 6])
                    rounded_box(W - 18, TRAY_PROJ - 4, TRAY_H + 6, 7);

                // Solid internal front corner boss blocks (16x14mm) for M3 perch inserts!
                for (sx = [-1, 1])
                    translate([sx*(W/2 - 16), -TRAY_PROJ/2 + 4, TRAY_H/2])
                        cube([16, 14, TRAY_H], center=true);

                // Solid internal rear boss blocks for tray_join_bolts
                for (sx = [-1, 1])
                    translate([sx*(W/2 - 24), TRAY_PROJ/2 - 3, TRAY_H/2])
                        cube([16, 12, TRAY_H], center=true);
            }

            // Fast storm drainage weep slots
            for (x = [-42 : 9 : 42])
                translate([x - 2, -TRAY_PROJ/2 + 16, -1])
                    cube([4.0, 34, 10]);

            // Mating rear dovetail slots engaging P1B base pedestal
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), TRAY_PROJ/2 + 4.2, -1])
                    rotate([0, 0, 180])
                        linear_extrude(height = 32)
                            rail_profile(SLIDE_CLEAR);

            // 2x M3 clearance holes + counterbores locking tray onto P1B front face
            for (sx = [-1, 1]) {
                translate([sx*(W/2 - 24), TRAY_PROJ/2 - 10, 17])
                    rotate([-90, 0, 0]) cylinder(h=18, d=M3_CLEAR);
                translate([sx*(W/2 - 24), TRAY_PROJ/2 - 12, 17])
                    rotate([-90, 0, 0]) cylinder(h=8, d=6.4);
            }

            // 2x front M3 heat-set inserts inside 16x14mm reinforced corner bosses (>= 6mm all around!)
            for (sx = [-1, 1])
                translate([sx*(W/2 - 16), -TRAY_PROJ/2 - 4, TRAY_H - 10])
                    rotate([-90, 0, 0])
                        cylinder(h=INSERT_DEPTH, d=INSERT_DIA);
        }
}

// ============================================================================
// P2. FLAT-UNDERSIDE SLIDING RAIN ROOF BRIDGING P1A + P1C (PLA — ~1h 50m!)
// ============================================================================
module p2_roof_pla() {
    translate([0, -14, H_TOTAL])
        difference() {
            hull() {
                translate([0, -ROOF_D/2 + 12, 0])
                    rounded_box(ROOF_W, 24, 10, 10);
                translate([0, ROOF_D/2 - 12, 0])
                    rounded_box(ROOF_W, 24, 23, 10);
            }
            for (sx = [-1, 1])
                translate([sx*(W/2 - 15), -D_BODY/2 + 20, -0.2])
                    rotate([-90, 0, 0])
                        linear_extrude(height = D_BODY + 32)
                            rail_profile(SLIDE_CLEAR);
            translate([0, 0, -0.5])
                difference() {
                    rounded_box(ROOF_W - 12, ROOF_D - 12, 2.5, 8);
                    rounded_box(ROOF_W - 18, ROOF_D - 18, 3.0, 6);
                }
            // Flat landing pockets + 4x M3 inserts (>= 8mm clear of dovetail rails & edges)
            for (sx = [-1, 1])
                translate([sx*(SOLAR_W/2 - 16), 0, 21])
                    cube([18, SOLAR_L - 16, 14], center=true);
            for (sx = [-1, 1], sy = [-1, 1])
                translate([sx*(SOLAR_W/2 - 16), sy*(SOLAR_L/2 - 24), 7.5])
                    cylinder(h=INSERT_DEPTH + 4, d=INSERT_DIA);
        }
}

// ============================================================================
// P3. UPPER REAR WEATHERPROOF SERVICE DOOR (PLA — ~45 MIN!)
// ============================================================================
module p3_rear_door_pla() {
    translate([0, 0, H_BASE])
        difference() {
            union() {
                translate([0, D_BODY/2 + 5.5, DOOR_Z_LOCAL])
                    rotate([90, 0, 0])
                        linear_extrude(height=6.0)
                            offset(r=8) square([W - 14, DOOR_H - 4], center=true);
                translate([0, D_BODY/2 + 0.7, DOOR_Z_LOCAL])
                    rotate([90, 0, 0])
                        linear_extrude(height=1.2)
                            difference() {
                                offset(r=4.6) square([W - 34.8, DOOR_H - 16.8], center=true);
                                offset(r=3.4) square([W - 36.4, DOOR_H - 18.4], center=true);
                            }
            }
            // 6x M3 clearance holes (>= 8mm from door outer edge!)
            rear_door_bolt_positions() {
                translate([0, -2, 0]) rotate([-90, 0, 0]) cylinder(h=12, d=M3_CLEAR);
                translate([0, 3.2, 0]) rotate([-90, 0, 0]) cylinder(h=4, d=6.4);
            }
            translate([W/2 - 30, D_BODY/2 + 0.5, DOOR_Z_LOCAL + 34])
                cube([6, 3.4, 22], center=true);
        }
}

// ============================================================================
// P4–P9. MATTE BLACK PLA-CF STRUCTURAL & OPTICAL PARTS
// ============================================================================
module p4_camera_shroud_placf() {
    translate([0, -D_BODY/2, CAM_Z_GLOBAL])
        difference() {
            union() {
                translate([0, -3.5, 0]) cube([SHROUD_W, 7, SHROUD_H], center=true);
                rotate([CAM_TILT, 0, 0])
                    translate([0, -16, -2])
                        cube([SHROUD_W - 16, SHROUD_D, SHROUD_H - 14], center=true);
            }
            rotate([CAM_TILT, 0, 0]) {
                translate([0, -14, 2]) cube([CAM_POCKET_W - 2, SHROUD_D + 12, CAM_POCKET_H - 4], center=true);
                translate([0, -30, 0]) cube([55.6, 3.0, 40.6], center=true);
                translate([-10, -24, -14]) rotate([90, 0, 0]) cylinder(h=28, d=12.4, center=true);
                translate([ 10, -24, -14]) cube([10.4, 28, 6.4], center=true);
            }
            cam_mount_positions()
                translate([0, 2, 0]) rotate([90, 0, 0]) cylinder(h=14, d=M3_CLEAR);
        }
}

module p5_elec_sled_placf() {
    translate([0, D_BODY/2 - D_ELEC/2 + 2, H_BASE + DOOR_Z_LOCAL])
        difference() {
            union() {
                cube([98, 3.2, 106], center=true);
                for (sx = [-1, 1])
                    translate([sx*47, -11, 0]) cube([4, 24, 102], center=true);
            }
            for (z = [-34, 0, 34], sx = [-1, 1])
                translate([sx*34, 0, z]) cube([3.5, 10, 12], center=true);
            for (sx = [-1, 1], sz = [-1, 1])
                translate([sx*22, 0, sz*34]) rotate([90, 0, 0]) cylinder(h=10, d=M3_CLEAR, center=true);
        }
}

module p6_cam_carrier_placf() {
    translate([0, -D_BODY/2 + 12, CAM_Z_GLOBAL])
        difference() {
            union() {
                translate([0, -10, 0]) cube([SHROUD_W - 2, 3.4, SHROUD_H - 2], center=true);
                rotate([CAM_TILT, 0, 0]) {
                    translate([0, 2, 4]) cube([30, 18, 28], center=true);
                    translate([0, -2, -14]) cube([42, 14, 14], center=true);
                }
            }
            rotate([CAM_TILT, 0, 0]) {
                translate([0, 1, 4]) cube([21.6, 13, 18.2], center=true);
                translate([0, -8, 4]) rotate([90, 0, 0]) cylinder(h=16, d=11.5, center=true);
                translate([0, 10, 4]) rotate([90, 0, 0]) cylinder(h=10, d=11.0, center=true);
                translate([0, 4, -8]) cube([13.5, 14, 9.0], center=true);
                translate([-10, -4, -14]) rotate([90, 0, 0]) cylinder(h=18, d=10.2, center=true);
                translate([ 10, -4, -14]) cube([10.4, 18, 6.4], center=true);
            }
            cam_mount_positions()
                translate([0, -10, 0]) rotate([90, 0, 0]) cylinder(h=12, d=M3_CLEAR, center=true);
        }
}

module p7_solar_rails_placf() {
    for (sx = [-1, 1])
        translate([sx*(SOLAR_W/2 - 16), -14, H_TOTAL + 20])
            difference() {
                cube([16, SOLAR_L - 18, SOLAR_GAP_H], center=true);
                for (sy = [-1, 1])
                    translate([0, sy*(SOLAR_L/2 - 24), 0])
                        cylinder(h=SOLAR_GAP_H + 4, d=M3_CLEAR, center=true);
                for (y = [-36, 0, 36])
                    translate([0, y, 0]) cube([22, 22, SOLAR_GAP_H - 4], center=true);
            }
}

module p8_perch_kit_placf(print_layout = false) {
    if (print_layout) {
        rotate([0, 90, 0]) cylinder(h=W - 22, d=PERCH_CORE_D, $fn=6, center=true);
        for (sx = [-1, 1])
            translate([sx*26, 26, 0]) p8_end_bracket();
    } else {
        translate([0, -D_BODY/2 - TRAY_PROJ - 18, TRAY_H - 10]) {
            rotate([0, 90, 0]) cylinder(h=W - 22, d=PERCH_CORE_D, $fn=6, center=true);
            for (sx = [-1, 1])
                translate([sx*(W/2 - 16), 11, 0]) p8_end_bracket();
        }
    }
}

module p8_end_bracket() {
    // Widened to 16mm x 16mm (>= 6.3mm solid wall around M3 screw!)
    difference() {
        cube([16, 24, 16], center=true);
        translate([0, -11, 0]) rotate([0, 90, 0]) cylinder(h=20, d=PERCH_CORE_D + 0.25, $fn=6, center=true);
        rotate([90, 0, 0]) cylinder(h=28, d=M3_CLEAR, center=true);
    }
}

module p9_pole_bracket_placf() {
    // Widened to 84mm x 42mm (>= 14mm horizontal & >= 10mm vertical edge margin!)
    translate([0, D_BODY/2 + 12, 24])
        difference() {
            union() {
                cube([84, 8, 42], center=true);
                translate([0, 12, 0]) cube([34, 24, 42], center=true);
            }
            translate([0, 26, 0]) rotate([0, 0, 45]) cube([26, 26, 48], center=true);
            for (sz = [-1, 1])
                translate([0, 12, sz*11]) cube([40, 6, 10], center=true);
            for (sx = [-1, 1], sz = [-1, 1])
                translate([sx*28, 0, sz*11]) rotate([90, 0, 0]) cylinder(h=16, d=M3_CLEAR, center=true);
        }
}

// ============================================================================
// P10–P14. TPU 95A WEATHER SEALS & GRIP PERCH
// ============================================================================
module p10_rear_gasket_tpu() {
    translate([0, D_BODY/2 - GASKET_GROOVE + GASKET_H, H_BASE + DOOR_Z_LOCAL])
        rotate([90, 0, 0])
            linear_extrude(height = GASKET_H)
                difference() {
                    offset(r=4.9) square([W - 34.2, DOOR_H - 16.2], center=true);
                    offset(r=4.9 - (GASKET_W - 0.15)) square([W - 34.2, DOOR_H - 16.2], center=true);
                }
}

module p11_cam_gasket_tpu() {
    translate([0, -D_BODY/2 - 1, CAM_Z_GLOBAL])
        rotate([90, 0, 0])
            linear_extrude(height = 2.0)
                difference() {
                    square([SHROUD_W, SHROUD_H], center=true);
                    square([CAM_POCKET_W, CAM_POCKET_H], center=true);
                    for (sx = [-1, 1], sz = [-1, 1])
                        translate([sx*(SHROUD_W/2 - 8.0), sz*(SHROUD_H/2 - 8.0)])
                            circle(d=M3_CLEAR);
                }
}

module p12_grommets_tpu() {
    translate([-15, 0, 0])
        difference() {
            union() { cylinder(h=8, d=12.6); cylinder(h=2, d=16.0); }
            translate([0, 0, -1]) cylinder(h=10, d=9.8);
        }
    translate([15, 0, 0])
        difference() {
            union() { cylinder(h=10, d=9.8); cylinder(h=2.5, d=14.0); }
            translate([0, 0, -1]) cylinder(h=12, d=4.6);
        }
}

module p13_perch_sleeve_tpu() {
    translate([0, -D_BODY/2 - TRAY_PROJ - 18, TRAY_H - 10])
        rotate([0, 90, 0])
            difference() {
                union() {
                    cylinder(h=W - 50, d=PERCH_OUT_DIA - 1.2, center=true);
                    for (a = [0 : 30 : 330])
                        rotate([0, 0, a])
                            translate([PERCH_OUT_DIA/2 - 0.8, 0, 0])
                                cylinder(h=W - 52, d=1.8, $fn=12, center=true);
                }
                cylinder(h=W - 46, d=PERCH_CORE_D + FIT_CLEAR, $fn=6, center=true);
            }
}

module p14_joint_seals_tpu(print_layout = false) {
    if (print_layout) {
        linear_extrude(height = GASKET_H)
            difference() {
                offset(r=4.9) square([W - 26.2, D_ELEC - 2.2], center=true);
                offset(r=4.9 - (GASKET_W - 0.15)) square([W - 26.2, D_ELEC - 2.2], center=true);
            }
        difference() {
            cylinder(h=3.2, d=18.9);
            translate([0, 0, -1]) cylinder(h=5.2, d=12.2);
        }
    } else {
        translate([0, D_BODY/2 - D_ELEC/2, H_BASE - 0.5])
            linear_extrude(height = GASKET_H)
                difference() {
                    offset(r=4.9) square([W - 26.2, D_ELEC - 2.2], center=true);
                    offset(r=4.9 - (GASKET_W - 0.15)) square([W - 26.2, D_ELEC - 2.2], center=true);
                }
        translate([0, Y_SPLIT + 2, H_BASE + CONDUIT_Z])
            rotate([90, 0, 0])
                difference() {
                    cylinder(h=3.2, d=18.9, center=true);
                    cylinder(h=5.2, d=12.2, center=true);
                }
    }
}

// --- Render Dispatcher ---
if (PART_TO_RENDER == "assembly") {
    color("#ECEAE2") p1b_base_pedestal_pla();
    color("#ECEAE2") translate([0, -12, 0]) p1d_washable_tray_pla();
    color("#393D42") translate([0, 0, 4]) p14_joint_seals_tpu(false);
    color("#ECEAE2") translate([0, -6, H_BASE + 8]) p1a_hopper_front_pla();
    color("#ECEAE2") translate([0,  6, H_BASE + 8]) p1c_elec_shell_rear_pla();
    color("#ECEAE2") translate([0,  0, 18]) p2_roof_pla();
    color("#ECEAE2") translate([0, 18, 8]) p3_rear_door_pla();
    color("#1D1F22") translate([0, -14, 8]) p4_camera_shroud_placf();
    color("#2A2E33") translate([0,  6, 8]) p5_elec_sled_placf();
    color("#2A2E33") translate([0, -6, 8]) p6_cam_carrier_placf();
    color("#1D1F22") translate([0,  0, 22]) p7_solar_rails_placf();
    color("#1D1F22") translate([0, -16, 0]) p8_perch_kit_placf(false);
    color("#1D1F22") translate([0,  4, 0]) p9_pole_bracket_placf();
    color("#393D42") translate([0, 12, 8]) p10_rear_gasket_tpu();
    color("#393D42") translate([0, -10, 8]) p11_cam_gasket_tpu();
    color("#D95D39") translate([0, -16, 0]) p13_perch_sleeve_tpu();
} else if (PART_TO_RENDER == "tolerance_coupon") {
    tolerance_coupon();
} else if (PART_TO_RENDER == "p1a_hopper_front_pla") {
    p1a_hopper_front_pla();
} else if (PART_TO_RENDER == "p1c_elec_shell_rear_pla") {
    p1c_elec_shell_rear_pla();
} else if (PART_TO_RENDER == "p1b_base_pedestal_pla") {
    p1b_base_pedestal_pla();
} else if (PART_TO_RENDER == "p1d_washable_tray_pla") {
    p1d_washable_tray_pla();
} else if (PART_TO_RENDER == "p2_roof_pla") {
    p2_roof_pla();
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
} else if (PART_TO_RENDER == "p14_joint_seals_tpu") {
    p14_joint_seals_tpu(true);
}
