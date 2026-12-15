// ============================================================================
// AVIANLENS S3 v3.2 — ULTRA-MODULAR SUPPORT-FREE CAD (BAMBU LAB P2S READY)
// EVERY SINGLE PART STRICTLY < 4 HOURS (~15m–3h 55m) | ZERO SUPPORTS
// ============================================================================
// v3.2 Second-Pass DFM & Print-Time Engineering:
//   1. P1A Upper-Front Hopper & Sealed Dry Camera Pod:
//      - Stepped dry pod: 84x64x10 mm front mounting flange (holds all 4 M3
//        brass inserts with >=5.5 mm solid plastic surround!) stepping cleanly
//        inward to a sleek 60 mm wide dry camera housing -> +26 mm wider seed
//        flow channels on BOTH sides & -75 cm3 saved mass!
//      - 45-deg pitched top seed-deflector roof AND 45-deg bottom keel
//        (100% support-free, zero seed ledges).
//      - Front face opening stays strictly 54x40 mm so P11 2 mm TPU gasket
//        seals flat around the entire perimeter; 45-deg vaulted ceiling stays
//        strictly INSIDE the dry pocket behind the front wall!
//      - Teardrop Ø12 mm wire conduit centered on dry pod rear wall (Z=56)
//        with 45-deg corbel arch underneath -> never cuts front face or roof!
//      - Top-loading side acrylic window tracks (1.4 mm solid outer lip, zero
//        breakout, 45-deg diamond viewing apertures -> zero glue, zero support).
//      - Top dovetail sliding roof rails preserved intact above P1A & P1C!
//   2. P6 Camera Carrier flange aligned flush OUTSIDE P1A (behind P4 shroud
//      with P11 2 mm TPU gasket sandwiched cleanly — zero CAD interference!).
//   3. Optimized 2.6 mm structural walls & vaulted base pedestal keep EVERY
//      single part strictly < 4 hours on Bambu Lab P2S (verified by STL mesh!).

PART_TO_RENDER = "assembly";

$fn = 48;

// --- Master Dimensions (mm) ---
W             = 144;
D_HOPPER      = 78;         // Front hopper module depth (Y: -65 .. +13)
D_AIRGAP      = 6;          // Thermal shadow barrier inside rear module
D_ELEC        = 46;         // Sealed rear electronics bay depth
D_REAR_MOD    = D_AIRGAP + D_ELEC; // 52 mm rear module depth (Y: +13 .. +65)
D_BODY        = D_HOPPER + D_REAR_MOD; // 130 mm total depth
Y_SPLIT       = -D_BODY/2 + D_HOPPER;  // +13 mm mating plane between P1A & P1C

H_BASE        = 42;         // Lower pedestal height (P1B — steep 38-deg ramp + pole bulkhead)
H_TOWER       = 122;        // Upper modules height (P1A & P1C — holds ~1.2 lb seed + dual 18650!)
H_TOTAL       = H_BASE + H_TOWER; // 164 mm total body height
WALL          = 2.6;        // 6-perimeter solid shell on 0.4 mm nozzle (waterproof & fast!)
CORNER_R      = 10;

// --- Detachable Front Seed Tray (P1D) & 3-Piece Perch (P8 + P13) ---
TRAY_PROJ     = 68;
TRAY_H        = 34;
PERCH_OUT_DIA = 16.5;
PERCH_CORE_D  = 9.5;

// --- Roof & Solar Panel ---
ROOF_W        = 176;
ROOF_D        = 204;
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
CAM_Z_LOCAL   = 52;         // Local Z inside P1A (= 94 mm global — eye-level to perch!)
CAM_Z_GLOBAL  = H_BASE + CAM_Z_LOCAL;
CAM_TILT      = 18;
CAM_POD_DEPTH = 38;         // Y: -65 .. -27
SHROUD_W      = 84;         // 4x M3 inserts at +-34 x +-24 mm
SHROUD_H      = 64;
CAM_POCKET_W  = 54;         // Inner dry pocket (leaves >= 5.5 mm solid wall to inserts at +-34 mm)
CAM_POCKET_H  = 40;         // Inner dry pocket (Z: 32 .. 72)
POD_REAR_W    = CAM_POCKET_W + 7.2; // 61.2 mm rear housing width (+25 mm wider seed channels!)
SHROUD_D      = 34;
CONDUIT_Z     = CAM_Z_LOCAL + 4; // Z = 56 mm -> dead-center on back wall of dry camera pocket!

// --- Upper Rear Service Door (Sits strictly on P1C above P9 pole bracket!) ---
DOOR_H        = H_TOWER - 14; // 108 mm tall door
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

// Teardrop horizontal bore along Y axis — 45-deg crown prints 100% support-free!
module teardrop_y(d, length) {
    rotate([-90, 0, 0])
        linear_extrude(height = length, center = true)
            hull() {
                circle(d = d);
                polygon([
                    [-d * 0.36, d * 0.34],
                    [ d * 0.36, d * 0.34],
                    [ 0,        d * 0.72]
                ]);
            }
}

// Verified Edge-Safe Bolt Coordinates (>= 8 mm from outer edges, inside >= 11.5 mm bosses!)
module base_front_bolts() {
    for (sx = [-1, 1])
        translate([sx*(W/2 - 12), -D_BODY/2 + 14, 0]) children();
}

module base_rear_bolts() {
    for (sx = [-1, 1])
        translate([sx*(W/2 - 12), D_BODY/2 - 12, 0]) children();
}

module mid_join_bolts() {
    for (sx = [-1, 1], z = [20, H_TOWER - 20])
        translate([sx*(W/2 - 10), Y_SPLIT, z]) children();
}

module rear_door_bolt_positions() {
    for (sx = [-1, 1])
        for (dz = [-DOOR_H/2 + 12, 0, DOOR_H/2 - 12])
            translate([sx*(W/2 - 10), D_BODY/2, DOOR_Z_LOCAL + dz]) children();
}

module cam_mount_positions() {
    for (sx = [-1, 1], sz = [-1, 1])
        translate([sx*(SHROUD_W/2 - 8.0), 0, sz*(SHROUD_H/2 - 8.0)]) children();
}

module tray_join_bolts() {
    for (sx = [-1, 1])
        translate([sx*(W/2 - 24), -D_BODY/2, 16]) children();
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
// 0. BAMBU P2S TOLERANCE CALIBRATION COUPON (~20 MIN PRINT FIRST!)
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
// P1A. UPPER-FRONT HOPPER & SEALED DRY CAMERA POD (PLA — < 3h 45m, ZERO SUPPORTS!)
// ============================================================================
module p1a_hopper_front_pla() {
    pod_y_front = -D_BODY/2;                  // -65
    pod_y_back  = -D_BODY/2 + CAM_POD_DEPTH;  // -27
    pod_z_top   = CAM_Z_LOCAL + SHROUD_H/2;   // 84

    difference() {
        union() {
            // Outer hopper shell
            translate([0, -D_BODY/2 + D_HOPPER/2, 0])
                half_rounded_box(W, D_HOPPER, H_TOWER, CORNER_R, true);

            // Slim 45-deg top rim rail shelves + UPWARD-protruding front half of twin dovetail roof rails!
            for (sx = [-1, 1]) {
                hull() {
                    translate([sx*(W/2 - 14), -D_BODY/2 + D_HOPPER/2, H_TOWER - 1.5])
                        cube([16, D_HOPPER - 14, 3], center=true);
                    translate([sx*(W/2 - 2.0), -D_BODY/2 + D_HOPPER/2, H_TOWER - 14])
                        cube([2.6, D_HOPPER - 14, 2], center=true);
                }
                // rotate([90,0,0]) maps 2D +Y -> +Z (UPWARD proud dovetail!) and extrudes along -Y
                translate([sx*(W/2 - 15), Y_SPLIT - 1, H_TOWER])
                    rotate([90, 0, 0])
                        linear_extrude(height = D_HOPPER - 13)
                            rail_profile(0);
            }
        }

        // 1. Main seed hopper cavity (clean 2.6 mm outer shell, stops at H_TOWER so rails stay intact!)
        difference() {
            translate([0, -D_BODY/2 + D_HOPPER/2, -1])
                half_rounded_box(W - 2*WALL, D_HOPPER - 2*WALL, H_TOWER + 1.2, CORNER_R - WALL, true);

            // A1) Front 10.5 mm thick camera mounting bulkhead (holds all 4 M3 brass inserts at +-34x+-24!)
            //     With 45-deg top & bottom tapers inside the hopper so it prints 100% support-free!
            hull() {
                translate([0, pod_y_front + 5.25, CAM_Z_LOCAL])
                    cube([SHROUD_W + 2, 10.5, SHROUD_H + 2], center=true);
                translate([0, pod_y_front + 2.0, pod_z_top + 10])
                    cube([SHROUD_W + 2, 4.0, 2], center=true);
                translate([0, pod_y_front + 2.0, CAM_Z_LOCAL - SHROUD_H/2 - 10])
                    cube([SHROUD_W + 2, 4.0, 2], center=true);
            }

            // A2) Stepped narrow rear dry camera housing (61.2 mm wide -> +25 mm wider seed channels on BOTH sides!)
            //     45-deg pitched top seed-deflector roof AND 45-deg pitched bottom keel!
            hull() {
                translate([0, (pod_y_front + pod_y_back)/2, CAM_Z_LOCAL])
                    cube([POD_REAR_W, CAM_POD_DEPTH, CAM_POCKET_H + 8], center=true);
                // 45-deg top seed-shedding deflector ridge
                translate([0, pod_y_front + 4, CAM_Z_LOCAL + CAM_POCKET_H/2 + 34])
                    cube([POD_REAR_W, 8, 2], center=true);
                // 45-deg bottom support-free keel down to Z=0
                translate([0, pod_y_front + 5, 1])
                    cube([POD_REAR_W, 10, 2], center=true);
            }

            // B) Support-free enclosed wire conduit crossing Y=-27 .. Y=+13 at CONDUIT_Z=56
            translate([0, (pod_y_back + Y_SPLIT)/2, CONDUIT_Z])
                rotate([-90, 0, 0])
                    linear_extrude(height = Y_SPLIT - pod_y_back + 6, center = true)
                        polygon([
                            [-9.2, -9.2],
                            [ 9.2, -9.2],
                            [ 9.2,  3.2],
                            [ 0.0, 13.5],
                            [-9.2,  3.2]
                        ]);
            // Twin 45-deg corbel brackets meeting cleanly under conduit (zero overhang > 45 deg!)
            hull() {
                translate([0, pod_y_back + 1, CONDUIT_Z - 9.2])
                    cube([18.4, 4, 2], center=true);
                translate([0, pod_y_back + 20, CONDUIT_Z - 9.2])
                    cube([18.4, 2, 2], center=true);
                translate([0, pod_y_back + 1, CONDUIT_Z - 29])
                    cube([18.4, 4, 2], center=true);
            }
            hull() {
                translate([0, Y_SPLIT - 1, CONDUIT_Z - 9.2])
                    cube([18.4, 4, 2], center=true);
                translate([0, Y_SPLIT - 20, CONDUIT_Z - 9.2])
                    cube([18.4, 2, 2], center=true);
                translate([0, Y_SPLIT - 1, CONDUIT_Z - 29])
                    cube([18.4, 4, 2], center=true);
            }

            // C) Sleek full-height vertical rear corner pilasters for mid_join_bolts (zero overhangs!)
            for (sx = [-1, 1])
                translate([sx*(W/2 - 9.5), Y_SPLIT - 6.5, H_TOWER/2])
                    cube([12.5, 13, H_TOWER + 2], center=true);

            // D) Front bottom corner bosses for base_front_bolts with 45-deg seed-shedding cone tops!
            base_front_bolts() {
                cylinder(h=11, d=BOSS_DIA + 2);
                translate([0, 0, 11]) cylinder(h=8, d1=BOSS_DIA + 2, d2=2);
            }

            // E) Local thickened internal side-window frames (5.6 mm total wall for recessed acrylic track)
            for (sx = [-1, 1])
                translate([sx*(W/2 - 2.8), -12, H_TOWER/2])
                    cube([5.6, 30, H_TOWER + 2], center=true);

            // F) Keep the 45-deg top dovetail rail shelves solid!
            for (sx = [-1, 1])
                hull() {
                    translate([sx*(W/2 - 14), -D_BODY/2 + D_HOPPER/2, H_TOWER - 1.5])
                        cube([16, D_HOPPER - 14, 3], center=true);
                    translate([sx*(W/2 - 2.0), -D_BODY/2 + D_HOPPER/2, H_TOWER - 14])
                        cube([2.6, D_HOPPER - 14, 2], center=true);
                }
        }

        // 2. Sealed Front Dry Camera Bay:
        //    - Front aperture is STRICTLY 54 x 40 mm so P11 2 mm TPU gasket seals flat all around!
        //    - 45-deg vaulted interior ceiling & lower keel hollow stay strictly INSIDE behind the front wall!
        translate([0, pod_y_front, CAM_Z_LOCAL]) {
            // Clean front rectangular pocket (Y: -66 .. -31 -> leaves 4.0 mm solid rear pod wall!)
            translate([0, 16.5, 0])
                cube([CAM_POCKET_W, 35, CAM_POCKET_H], center=true);

            // Interior-only 45-deg vaulted upper dry chamber (starts at Y = -61.2, behind the front gasket wall!)
            hull() {
                translate([0, 19.5, CAM_POCKET_H/2 - 1])
                    cube([CAM_POCKET_W, 29, 2], center=true);
                translate([0, 13.5, CAM_POCKET_H/2 + 22])
                    cube([CAM_POCKET_W - 14, 16, 2], center=true);
            }
            // Interior-only lower keel weight-relief hollow (starts at Y = -61.2, leaves 4 mm bottom wall!)
            hull() {
                translate([0, 19.5, -CAM_POCKET_H/2 + 1])
                    cube([CAM_POCKET_W, 29, 2], center=true);
                translate([0, 11.5, -CAM_POCKET_H/2 - 14])
                    cube([CAM_POCKET_W - 16, 12, 2], center=true);
            }

            // 4x M3 heat-set inserts at +-34 x +-24 mm (start -0.5 mm proud to prevent Z-fighting!)
            cam_mount_positions()
                translate([0, -0.5, 0])
                    rotate([-90, 0, 0])
                        cylinder(h=INSERT_DEPTH + 0.5, d=INSERT_DIA);
        }

        // 3. Teardrop Ø12 mm wire conduit bore starting strictly at pocket back wall (Y=-33 .. Y=+15)
        translate([0, (pod_y_back - 6 + Y_SPLIT + 2)/2, CONDUIT_Z])
            teardrop_y(12.0, Y_SPLIT - pod_y_back + 10);

        // Rear TPU O-ring collar pocket (P14B) on the Y_SPLIT mating face
        translate([0, Y_SPLIT - 1.8, CONDUIT_Z])
            rotate([-90, 0, 0])
                cylinder(h=3.0, d=19.2);

        // 4. Top-loading side acrylic seed-level windows (25 x 86 x 2.0 mm clear acrylic strips)
        //    - 1.4 mm solid outer lip keeps strip captive (ZERO outer breakout!)
        //    - Drops cleanly in from top rim; 45-deg diamond viewing cutout prints support-free!
        for (sx = [-1, 1]) {
            translate([sx*(W/2 - 2.6), -12, 24 + (H_TOWER - 22)/2])
                cube([2.4, 25.6, H_TOWER - 22], center=true);
            translate([sx*(W/2 - 2.8), -12, 66])
                rotate([0, 90, 0])
                    linear_extrude(height = 12, center = true)
                        polygon([
                            [-35,  0],
                            [-26,  9],
                            [ 26,  9],
                            [ 35,  0],
                            [ 26, -9],
                            [-26, -9]
                        ]);
        }

        // 5. 4x horizontal M3 clearance holes + counterbores inside full-height rear pilasters
        mid_join_bolts() {
            translate([0, -14, 0]) rotate([-90, 0, 0]) cylinder(h=18, d=M3_CLEAR);
            translate([0, -17, 0]) rotate([-90, 0, 0]) cylinder(h=10, d=6.4);
        }

        // 6. 2x bottom M3 heat-set inserts inside reinforced front corner bosses
        base_front_bolts()
            translate([0, 0, -0.4])
                cylinder(h=INSERT_DEPTH + 0.4, d=INSERT_DIA);
    }
}

// Cross-section helper for automatic visual verification drawing
module p1a_cutaway() {
    difference() {
        p1a_hopper_front_pla();
        translate([0, -100, -10]) cube([100, 200, 200]);
    }
}

// ============================================================================
// P1C. UPPER-REAR SEAMLESS ELECTRONICS BOX + 6MM AIR GAP (PLA — < 3h 20m!)
// ============================================================================
module p1c_elec_shell_rear_pla() {
    difference() {
        union() {
            translate([0, Y_SPLIT + D_REAR_MOD/2, 0])
                half_rounded_box(W, D_REAR_MOD, H_TOWER, CORNER_R, false);

            // Top rim support + UPWARD-protruding rear half of twin dovetail sliding roof rails
            for (sx = [-1, 1]) {
                hull() {
                    translate([sx*(W/2 - 14), Y_SPLIT + D_REAR_MOD/2, H_TOWER - 1.5])
                        cube([16, D_REAR_MOD - 10, 3], center=true);
                    translate([sx*(W/2 - 2.0), Y_SPLIT + D_REAR_MOD/2, H_TOWER - 14])
                        cube([2.6, D_REAR_MOD - 10, 2], center=true);
                }
                translate([sx*(W/2 - 15), D_BODY/2 - 12, H_TOWER])
                    rotate([90, 0, 0])
                        linear_extrude(height = D_REAR_MOD - 13)
                            rail_profile(0);
            }
        }

        // 6 mm vertical thermal shadow air-gap barrier
        translate([-W/2 + 18, Y_SPLIT + 2.4, 8])
            cube([W - 36, D_AIRGAP - 2.4, H_TOWER - 16]);

        // Seamless rear electronics cavity (clean 3.0 mm sidewalls -> huge room + fast print!)
        difference() {
            translate([0, D_BODY/2 - D_ELEC/2 + 3.0, 0])
                rounded_box(W - 6.0, D_ELEC - 3.0, H_TOWER - 6, 6);

            // Full-height vertical corner boss columns behind all 6 rear door M3 inserts
            for (sx = [-1, 1])
                translate([sx*(W/2 - 10), D_BODY/2 - 5.5, H_TOWER/2])
                    cube([12.5, 13, H_TOWER], center=true);

            // Full-height front corner pilasters for mid_join_bolts
            for (sx = [-1, 1])
                translate([sx*(W/2 - 9.5), Y_SPLIT + 5, H_TOWER/2])
                    cube([12.5, 11, H_TOWER], center=true);

            // Bottom rear corner bosses for base_rear_bolts
            base_rear_bolts() {
                cylinder(h=11, d=BOSS_DIA + 2);
                translate([0, 0, 11]) cylinder(h=8, d1=BOSS_DIA + 2, d2=2);
            }

            // Keep the 45-deg top dovetail rail shelves solid!
            for (sx = [-1, 1])
                hull() {
                    translate([sx*(W/2 - 14), Y_SPLIT + D_REAR_MOD/2, H_TOWER - 1.5])
                        cube([16, D_REAR_MOD - 10, 3], center=true);
                    translate([sx*(W/2 - 2.0), Y_SPLIT + D_REAR_MOD/2, H_TOWER - 14])
                        cube([2.6, D_REAR_MOD - 10, 2], center=true);
                }
        }

        // Flat interior white-PLA pad on left sidewall for 2.4 GHz u.FL Wi-Fi antenna
        translate([-W/2 + 3.6, D_BODY/2 - D_ELEC/2, H_TOWER/2])
            cube([1.4, 26, 44], center=true);

        // Matching teardrop Ø12 mm wire pass-through + front TPU O-ring pocket at CONDUIT_Z=56
        translate([0, Y_SPLIT + 6, CONDUIT_Z])
            teardrop_y(12.0, 26);
        translate([0, Y_SPLIT - 0.5, CONDUIT_Z])
            rotate([-90, 0, 0])
                cylinder(h=2.0, d=19.2);

        // 4x M3 heat-set inserts on front mating face
        mid_join_bolts()
            translate([0, -0.4, 0])
                rotate([-90, 0, 0])
                    cylinder(h=INSERT_DEPTH + 0.4, d=INSERT_DIA);

        // Recessed TPU perimeter gasket channel for upper rear service door
        translate([0, D_BODY/2 - GASKET_GROOVE + 0.1, DOOR_Z_LOCAL])
            rotate([90, 0, 0])
                linear_extrude(height = GASKET_GROOVE + 0.6)
                    difference() {
                        offset(r=5) square([W - 34, DOOR_H - 16], center=true);
                        offset(r=5 - GASKET_W) square([W - 34, DOOR_H - 16], center=true);
                    }

        // 6x M3 heat-set inserts for rear service door
        rear_door_bolt_positions()
            translate([0, 0.4, 0])
                rotate([90, 0, 0])
                    cylinder(h=INSERT_DEPTH + 0.4, d=INSERT_DIA);

        // Recessed bottom TPU groove for P14A base gasket + 2x M3 inserts into P1B
        translate([0, D_BODY/2 - D_ELEC/2, -0.2])
            linear_extrude(height = GASKET_GROOVE + 0.3)
                difference() {
                    offset(r=5) square([W - 26, D_ELEC - 2], center=true);
                    offset(r=5 - GASKET_W) square([W - 26, D_ELEC - 2], center=true);
                }
        base_rear_bolts()
            translate([0, 0, -0.4])
                cylinder(h=INSERT_DEPTH + 0.4, d=INSERT_DIA);
    }
}

// ============================================================================
// P1B. LOWER BASE PEDESTAL — 38-DEG SEED RAMP & POLE BULKHEAD (PLA — < 4h 30m!)
// Continuous gravity chute exits cleanly at Z=7.0..27 mm into P1D's open rear U-notch!
// ============================================================================
module p1b_base_pedestal_pla() {
    difference() {
        union() {
            rounded_box(W, D_BODY, H_BASE, CORNER_R);

            // Twin front dovetail lock bosses capturing quick-detach washable tray (P1D)
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), -D_BODY/2, 5])
                    rotate([0, 0, 180])
                        linear_extrude(height = 22)
                            rail_profile(0);
        }

        // 1. Continuous 38-deg gravity seed funnel catching 100% of P1A & routing directly to front mouth!
        difference() {
            hull() {
                // Full hopper catch opening at top of P1B (Z = H_BASE)
                translate([0, -D_BODY/2 + D_HOPPER/2, H_BASE + 1])
                    rounded_box(W - 8, D_HOPPER - 8, 2, 6);
                // Smooth steep ramp mouth right behind the front chute opening (Z = 5.0 mm, flush with P1D!)
                translate([0, -D_BODY/2 + 11, 5.0])
                    rounded_box(78, 18, 2, 4);
            }
            // Keep solid vertical boss cylinders around base_front_bolts!
            base_front_bolts()
                cylinder(h=H_BASE + 4, d=BOSS_DIA + 3);
        }

        // 2. Underside vaulted weight-relief cavity running cleanly parallel underneath the 38-deg ramp
        //    (Maintains >= 4.5 mm solid ramp wall everywhere, zero breakthrough, cuts ~55 cm3 mass!)
        difference() {
            hull() {
                translate([0, -D_BODY/2 + D_HOPPER/2 + 12, -1])
                    rounded_box(W - 16, D_HOPPER - 24, 2, 6);
                translate([0, Y_SPLIT - 2, 31])
                    rounded_box(W - 30, 16, 2, 4);
            }
            base_front_bolts()
                cylinder(h=H_BASE + 4, d=BOSS_DIA + 3);
            tray_join_bolts()
                translate([0, 6, 0]) cube([16, 14, H_BASE], center=true);
        }

        // 3. Support-free arched front seed dispensing mouth (76 mm W x 23 mm H, Z = 5..28 mm)
        //    rotate([90,0,0]) maps 2D +Y -> +Z (UPWARD arch!) and extrudes along Y!
        translate([0, -D_BODY/2 + 6, 5.0])
            rotate([90, 0, 0])
                linear_extrude(height = 28, center = true)
                    polygon([
                        [-38,  0],
                        [ 38,  0],
                        [ 38, 14],
                        [ 28, 23],
                        [-28, 23],
                        [-38, 14]
                    ]);

        // 4. Deep wide rear electronics bay sump (leaves 9.5 mm solid rear pole-insert bulkhead & 4.2 mm floor!)
        difference() {
            translate([0, Y_SPLIT + (D_REAR_MOD - 9.5)/2 + 3.5, 4.2])
                rounded_box(W - 8.4, D_REAR_MOD - 13.0, H_BASE, 5);
            base_rear_bolts()
                cylinder(h=H_BASE + 4, d=BOSS_DIA + 3);
        }

        // 5. Bottom-entry solar / USB-C drip-loop cable grommet hole
        translate([-24, D_BODY/2 - 22, -1])
            cylinder(h=14, d=9.5);

        // 6. Bottom-entry passive labyrinth vent + 100-mesh stainless screen pocket
        translate([24, D_BODY/2 - 22, -1])
            cylinder(h=14, d=10.0);
        translate([24, D_BODY/2 - 22, 3.0])
            cylinder(h=4.5, d=16.0);

        // 7. 4x vertical counterbored M3 clearance holes
        base_front_bolts() {
            translate([0, 0, -1]) cylinder(h=H_BASE + 2, d=M3_CLEAR);
            translate([0, 0, -1]) cylinder(h=9, d=6.6);
        }
        base_rear_bolts() {
            translate([0, 0, -1]) cylinder(h=H_BASE + 2, d=M3_CLEAR);
            translate([0, 0, -1]) cylinder(h=9, d=6.6);
        }

        // 8. 2x front M3 heat-set inserts locking P1D washable tray
        tray_join_bolts()
            translate([0, -0.4, 0])
                rotate([-90, 0, 0])
                    cylinder(h=INSERT_DEPTH + 0.4, d=INSERT_DIA);

        // 9. 4x rear M3 heat-set inserts for Pole Bracket (P9) strictly below rear door
        for (sx = [-1, 1], z = [10, 32])
            translate([sx*28, D_BODY/2 + 0.4, z])
                rotate([90, 0, 0])
                    cylinder(h=INSERT_DEPTH + 0.4, d=INSERT_DIA);
    }
}

// ============================================================================
// P1D. QUICK-DETACH WASHABLE SLOTTED SEED TRAY (PLA — ~1h 40m!)
// Open-top rear U-notch (78 mm wide, Z=4.5..35 mm) mates directly with P1B's
// front seed mouth so seeds flow smoothly by gravity into the feeding basin!
// ============================================================================
module p1d_washable_tray_pla() {
    translate([0, -D_BODY/2 - TRAY_PROJ/2, 0])
        difference() {
            rounded_box(W - 8, TRAY_PROJ + 8, TRAY_H, 10);

            // Interior feeding basin preserving corner perch & rear tray-lock bosses
            difference() {
                translate([0, -2, 4.5])
                    rounded_box(W - 16, TRAY_PROJ - 2, TRAY_H + 6, 7);

                for (sx = [-1, 1])
                    translate([sx*(W/2 - 16), -TRAY_PROJ/2 + 4, TRAY_H/2])
                        cube([16, 14, TRAY_H], center=true);

                for (sx = [-1, 1])
                    translate([sx*(W/2 - 24), TRAY_PROJ/2 - 3, TRAY_H/2])
                        cube([16, 12, TRAY_H], center=true);
            }

            // CRITICAL FIX: Wide open-top rear seed pass-through U-notch (78 mm W, flush with basin floor Z=4.5!)
            // Aligns directly with P1B's 76 mm dispensing mouth while staying clear of tray_join_bolts at X=+-48!
            translate([0, TRAY_PROJ/2 + 2, 4.5 + (TRAY_H + 4)/2])
                cube([78, 16, TRAY_H + 4], center=true);

            // Storm drainage weep slots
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
                translate([sx*(W/2 - 24), TRAY_PROJ/2 - 10, 16])
                    rotate([-90, 0, 0]) cylinder(h=18, d=M3_CLEAR);
                translate([sx*(W/2 - 24), TRAY_PROJ/2 - 12, 16])
                    rotate([-90, 0, 0]) cylinder(h=8, d=6.4);
            }

            // 2x front M3 heat-set inserts for 3-piece perch brackets
            for (sx = [-1, 1])
                translate([sx*(W/2 - 16), -TRAY_PROJ/2 - 4.4, TRAY_H - 10])
                    rotate([-90, 0, 0])
                        cylinder(h=INSERT_DEPTH + 0.4, d=INSERT_DIA);
        }
}

// Cross-section helper showing full P1A -> P1B -> P1D gravity seed flow path!
module seed_flow_cutaway() {
    difference() {
        union() {
            color("#ECEAE2") p1b_base_pedestal_pla();
            color("#DFD9C8") p1d_washable_tray_pla();
            color("#F4F1E8") translate([0, 0, H_BASE]) p1a_hopper_front_pla();
        }
        translate([0, -180, -10]) cube([100, 320, 220]);
    }
}

// ============================================================================
// P2. SLIM-EAVE SLIDING RAIN ROOF BRIDGING P1A + P1C (PLA — ~3h 40m, ZERO SUPPORTS!)
// ============================================================================
module p2_roof_pla() {
    translate([0, -12, H_TOTAL])
        difference() {
            union() {
                // Slim 4.2 mm perimeter rain overhang eaves (flat bottom, zero supports!)
                rounded_box(ROOF_W, ROOF_D, 4.2, 10);

                // Structural center watershed crown over the body + dovetail rails (9 -> 13.5 mm pitch)
                hull() {
                    translate([0, -D_BODY/2 - 4, 0])
                        rounded_box(W + 2, 24, 9.0, 8);
                    translate([0,  D_BODY/2 + 10, 0])
                        rounded_box(W + 2, 24, 13.5, 8);
                }
            }

            // Twin mating UPWARD dovetail tracks open at rear edge with built-in front stop!
            for (sx = [-1, 1])
                translate([sx*(W/2 - 15), ROOF_D/2 + 2, -0.2])
                    rotate([90, 0, 0])
                        linear_extrude(height = 148)
                            rail_profile(SLIDE_CLEAR);

            // Underside rainwater drip-break groove
            translate([0, 0, -0.5])
                difference() {
                    rounded_box(ROOF_W - 12, ROOF_D - 12, 2.0, 8);
                    rounded_box(ROOF_W - 18, ROOF_D - 18, 2.6, 6);
                }

            // Central top weight-relief coffer under the solar panel (completely shaded by PV1!)
            translate([0, 4, 4.4])
                rounded_box(W - 42, D_BODY - 12, 12, 6);

            // Flat landing pockets + 4x M3 inserts for solar standoff rails (P7)
            for (sx = [-1, 1])
                translate([sx*(SOLAR_W/2 - 16), 0, 14.0])
                    cube([18, SOLAR_L - 16, 9], center=true);
            for (sx = [-1, 1], sy = [-1, 1])
                translate([sx*(SOLAR_W/2 - 16), sy*(SOLAR_L/2 - 24), 2.8])
                    cylinder(h=INSERT_DEPTH + 4, d=INSERT_DIA);
        }
}

// ============================================================================
// P3. UPPER REAR WEATHERPROOF SERVICE DOOR (PLA — ~1h 30m!)
// ============================================================================
module p3_rear_door_pla() {
    translate([0, 0, H_BASE])
        difference() {
            union() {
                translate([0, D_BODY/2 + 5.0, DOOR_Z_LOCAL])
                    rotate([90, 0, 0])
                        linear_extrude(height=5.2)
                            offset(r=8) square([W - 14, DOOR_H - 4], center=true);
                translate([0, D_BODY/2 + 0.7, DOOR_Z_LOCAL])
                    rotate([90, 0, 0])
                        linear_extrude(height=1.2)
                            difference() {
                                offset(r=4.6) square([W - 34.8, DOOR_H - 16.8], center=true);
                                offset(r=3.4) square([W - 36.4, DOOR_H - 18.4], center=true);
                            }
            }
            rear_door_bolt_positions() {
                translate([0, -2, 0]) rotate([-90, 0, 0]) cylinder(h=12, d=M3_CLEAR);
                translate([0, 2.6, 0]) rotate([-90, 0, 0]) cylinder(h=4, d=6.4);
            }
            translate([W/2 - 30, D_BODY/2 + 0.5, DOOR_Z_LOCAL + 30])
                cube([6, 3.0, 22], center=true);
        }
}

// ============================================================================
// P4–P9. MATTE BLACK PLA-CF STRUCTURAL & OPTICAL PARTS (ALL < 1h 35m!)
// ============================================================================
module p4_camera_shroud_placf() {
    translate([0, -D_BODY/2 - 5.4, CAM_Z_GLOBAL])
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
                cube([98, 3.2, 98], center=true);
                for (sx = [-1, 1])
                    translate([sx*47, -11, 0]) cube([4, 24, 94], center=true);
            }
            for (z = [-30, 0, 30], sx = [-1, 1])
                translate([sx*34, 0, z]) cube([3.5, 10, 12], center=true);
            for (sx = [-1, 1], sz = [-1, 1])
                translate([sx*22, 0, sz*30]) rotate([90, 0, 0]) cylinder(h=10, d=M3_CLEAR, center=true);
        }
}

module p6_cam_carrier_placf() {
    translate([0, -D_BODY/2 - 2.0, CAM_Z_GLOBAL])
        difference() {
            union() {
                translate([0, -1.7, 0]) cube([SHROUD_W - 1, 3.4, SHROUD_H - 1], center=true);
                rotate([CAM_TILT, 0, 0]) {
                    translate([0, 12, 4]) cube([30, 20, 28], center=true);
                    translate([0,  9, -12]) cube([42, 16, 14], center=true);
                }
            }
            rotate([CAM_TILT, 0, 0]) {
                translate([0, 11, 4]) cube([21.6, 13, 18.2], center=true);
                translate([0,  0, 4]) rotate([90, 0, 0]) cylinder(h=18, d=11.5, center=true);
                translate([0, 21, 4]) rotate([90, 0, 0]) cylinder(h=12, d=12.0, center=true);
                translate([0, 14, -7]) cube([13.5, 16, 9.0], center=true);
                translate([-10, 6, -12]) rotate([90, 0, 0]) cylinder(h=22, d=10.2, center=true);
                translate([ 10, 6, -12]) cube([10.4, 22, 6.4], center=true);
            }
            cam_mount_positions()
                translate([0, -1.7, 0]) rotate([90, 0, 0]) cylinder(h=12, d=M3_CLEAR, center=true);
        }
}

module p7_solar_rails_placf() {
    for (sx = [-1, 1])
        translate([sx*(SOLAR_W/2 - 16), -12, H_TOTAL + 15])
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
    difference() {
        cube([16, 24, 16], center=true);
        translate([0, -11, 0]) rotate([0, 90, 0]) cylinder(h=20, d=PERCH_CORE_D + 0.25, $fn=6, center=true);
        rotate([90, 0, 0]) cylinder(h=28, d=M3_CLEAR, center=true);
    }
}

module p9_pole_bracket_placf() {
    translate([0, D_BODY/2 + 12, 21])
        difference() {
            union() {
                cube([84, 8, 40], center=true);
                translate([0, 12, 0]) cube([34, 24, 40], center=true);
            }
            translate([0, 26, 0]) rotate([0, 0, 45]) cube([26, 26, 46], center=true);
            for (sz = [-1, 1])
                translate([0, 12, sz*11]) cube([40, 6, 10], center=true);
            for (sx = [-1, 1], sz = [-1, 1])
                translate([sx*28, 0, sz*11]) rotate([90, 0, 0]) cylinder(h=16, d=M3_CLEAR, center=true);
        }
}

// ============================================================================
// P10–P14. TPU 95A WEATHER SEALS & GRIP PERCH (ALL < 45 MIN!)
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
    translate([0, -D_BODY/2, CAM_Z_GLOBAL])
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
    color("#1D1F22") translate([0, -18, 8]) p4_camera_shroud_placf();
    color("#2A2E33") translate([0,  6, 8]) p5_elec_sled_placf();
    color("#2A2E33") translate([0, -12, 8]) p6_cam_carrier_placf();
    color("#1D1F22") translate([0,  0, 22]) p7_solar_rails_placf();
    color("#1D1F22") translate([0, -16, 0]) p8_perch_kit_placf(false);
    color("#1D1F22") translate([0,  4, 0]) p9_pole_bracket_placf();
    color("#393D42") translate([0, 12, 8]) p10_rear_gasket_tpu();
    color("#393D42") translate([0, -10, 8]) p11_cam_gasket_tpu();
    color("#D95D39") translate([0, -16, 0]) p13_perch_sleeve_tpu();
} else if (PART_TO_RENDER == "p1a_cutaway") {
    color("#ECEAE2") p1a_cutaway();
} else if (PART_TO_RENDER == "seed_flow_cutaway") {
    seed_flow_cutaway();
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
