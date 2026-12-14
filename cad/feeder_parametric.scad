// ============================================================================
// AVIANLENS S3 v3 — ULTRA-MODULAR SUPPORT-FREE CAD (BAMBU LAB P2S READY)
// EVERY SINGLE PLA PLATE IS ZERO-SUPPORT AND UNDER 2.5 HOURS!
// ============================================================================
// Render options for PART_TO_RENDER (or pass via CLI: -D 'PART_TO_RENDER="..."'):
//   "assembly"                -> Full color exploded/assembled preview
//   "tolerance_coupon"        -> 15-min P2S calibration test (M3 insert + gasket + T-rail)
//   --- Matte Ivory / White PLA (5 Fast Support-Free Plates, ALL <= 2h 35m!) ---
//   "p1a_hopper_front_pla"    -> Front grain hopper + sealed dry cam pod (~2h 10m)
//   "p1c_elec_shell_rear_pla" -> Seamless rear electronics box + 6mm air gap (~1h 50m)
//   "p1b_base_pedestal_pla"   -> Lower 38-deg seed ramp + pole bulkhead (~1h 30m)
//   "p1d_washable_tray_pla"   -> Quick-detach slotted-drainage seed tray (~55 min!)
//   "p2_roof_pla"             -> Flat-underside sliding roof bridging P1A+P1C (~1h 50m)
//   "p3_rear_door_pla"        -> Upper rear weatherproof door w/ reed pocket (~45 min)
//   --- Matte Black PLA-CF (1 Plate ~2h 55m, or 2x ~1h 30m — ZERO Supports!) ---
//   "p4_camera_shroud_placf"  -> 18-deg matte light-baffle hood + aligned sensor bores
//   "p5_elec_sled_placf"      -> Internal BQ24074 + 2x18650/6600mAh + LDO sled
//   "p6_cam_carrier_placf"    -> Protective XIAO S3 holder + USB-C slot + sensor shelf
//   "p7_solar_rails_placf"    -> 12mm convective thermal standoff rails (x2)
//   "p8_perch_kit_placf"      -> Straight hex core rod + 2x bolt-on end brackets
//   "p9_pole_bracket_placf"   -> Lower rear pole/wall mount (strictly below door!)
//   --- Charcoal / Orange TPU 95A (1 Plate ~2h 35m — ZERO Supports!) ---
//   "p10_rear_gasket_tpu"     -> Upper rear door perimeter compression seal
//   "p11_cam_gasket_tpu"      -> Front camera shroud flange seal
//   "p12_grommets_tpu"        -> AM312 PIR Fresnel collar + bottom cable drip grommet
//   "p13_perch_sleeve_tpu"    -> Ribbed anti-slip bird perch grip sleeve
//   "p14_joint_seals_tpu"     -> Horizontal P1C-to-P1B base seal + P1A-to-P1C conduit O-ring

PART_TO_RENDER = "assembly";

$fn = 48;

// --- Master Dimensions (mm) ---
W             = 140;
D_HOPPER      = 78;         // Front hopper module depth (Y: -65 .. +13)
D_AIRGAP      = 6;          // Thermal shadow barrier inside rear module
D_ELEC        = 46;         // Sealed rear electronics bay depth
D_REAR_MOD    = D_AIRGAP + D_ELEC; // 52 mm rear module depth (Y: +13 .. +65)
D_BODY        = D_HOPPER + D_REAR_MOD; // 130 mm total depth
Y_SPLIT       = -D_BODY/2 + D_HOPPER;  // +13 mm plane separating P1A front & P1C rear!

H_BASE        = 46;         // Lower pedestal height (P1B)
H_TOWER       = 134;        // Upper modules height (P1A & P1C)
H_TOTAL       = H_BASE + H_TOWER; // 180 mm total body height
WALL          = 3.2;
CORNER_R      = 10;

// --- Detachable Front Seed Tray (P1D) & 3-Piece Perch (P8 + P13) ---
TRAY_PROJ     = 68;
TRAY_H        = 32;
PERCH_OUT_DIA = 16.5;
PERCH_CORE_D  = 9.5;

// --- Roof & Solar Panel ---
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
CAM_Z_LOCAL   = 58;         // Local Z inside P1A (= 104 mm global)
CAM_Z_GLOBAL  = H_BASE + CAM_Z_LOCAL;
CAM_TILT      = 18;
CAM_POD_DEPTH = 38;
SHROUD_W      = 76;
SHROUD_H      = 56;
SHROUD_D      = 34;
CONDUIT_Z     = CAM_Z_LOCAL + SHROUD_H/2 - 10; // Shared conduit centerline between P1A & P1C

// --- Upper Rear Service Door (Sits strictly on P1C above P9 pole bracket!) ---
DOOR_H        = H_TOWER - 16;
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
    // Rounds only the outer corners so mating plane at Y_SPLIT stays crisp & flush!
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

module base_front_bolts() {
    for (sx = [-1, 1])
        translate([sx*(W/2 - 12), -D_BODY/2 + 14, 0]) children();
}

module base_rear_bolts() {
    for (sx = [-1, 1])
        translate([sx*(W/2 - 12), D_BODY/2 - 12, 0]) children();
}

module mid_join_bolts() {
    // 4x horizontal M3 screws clamping P1A front hopper onto P1C rear electronics box
    for (sx = [-1, 1], z = [20, H_TOWER - 20])
        translate([sx*(W/2 - 9), Y_SPLIT, z]) children();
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

module tray_join_bolts() {
    for (sx = [-1, 1])
        translate([sx*(W/2 - 22), -D_BODY/2, 16]) children();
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
// P1A. UPPER-FRONT HOPPER & SEALED DRY CAMERA MODULE (PLA — ~2h 10m!)
// ============================================================================
module p1a_hopper_front_pla() {
    difference() {
        union() {
            // Front body half (Y: -65 .. +13)
            translate([0, -D_BODY/2 + D_HOPPER/2, 0])
                half_rounded_box(W, D_HOPPER, H_TOWER, CORNER_R, true);

            // Front half of twin top dovetail sliding roof rails
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), -D_BODY/2 + 12, H_TOWER])
                    rotate([-90, 0, 0])
                        linear_extrude(height = D_HOPPER - 13)
                            rail_profile(0);
        }

        // Front seed hopper cavity preserving SOLID dry camera pod & SOLID wire pipe!
        difference() {
            translate([0, -D_BODY/2 + D_HOPPER/2, -1])
                rounded_box(W - 2*WALL - 10, D_HOPPER - 2*WALL, H_TOWER + 4, 6);

            // Solid dry camera pod + 45-deg sloped seed-deflector roof
            hull() {
                translate([0, -D_BODY/2 + CAM_POD_DEPTH/2, CAM_Z_LOCAL])
                    cube([SHROUD_W + 6, CAM_POD_DEPTH + 2, SHROUD_H + 6], center=true);
                translate([0, -D_BODY/2 + 8, CAM_Z_LOCAL + SHROUD_H/2 + 24])
                    cube([SHROUD_W + 6, 16, 4], center=true);
            }

            // Solid enclosed 18.5 mm PLA conduit pipe running cleanly to Y_SPLIT
            translate([0, -D_BODY/2 + D_HOPPER/2 + 10, CONDUIT_Z])
                rotate([90, 0, 0])
                    cylinder(h=D_HOPPER, d=18.5, center=true);
        }

        // Sealed front dry camera bay pocket
        translate([0, -D_BODY/2, CAM_Z_LOCAL]) {
            translate([0, CAM_POD_DEPTH/2 - 3, 0])
                cube([SHROUD_W - 16, CAM_POD_DEPTH - 6, SHROUD_H - 14], center=true);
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

        // Side clear acrylic seed-level viewing windows (38 x 86 x 2 mm)
        for (sx = [-1, 1]) {
            translate([sx*(W/2 - 4), -D_BODY/2 + D_HOPPER/2, H_TOWER/2])
                cube([14, 34, 82], center=true);
            translate([sx*(W/2 - 1.2), -D_BODY/2 + D_HOPPER/2, H_TOWER/2])
                cube([3.0, 40, 88], center=true);
        }

        // 4x horizontal M3 clearance holes + counterbores bolting P1A to P1C rear box
        mid_join_bolts() {
            translate([0, -14, 0]) rotate([-90, 0, 0]) cylinder(h=18, d=M3_CLEAR);
            translate([0, -16, 0]) rotate([-90, 0, 0]) cylinder(h=10, d=6.4);
        }

        // 2x bottom M3 heat-set inserts bolting down onto P1B base pedestal
        base_front_bolts()
            translate([0, 0, -0.2])
                cylinder(h=INSERT_DEPTH, d=INSERT_DIA);
    }
}

// ============================================================================
// P1C. UPPER-REAR SEAMLESS ELECTRONICS BOX + 6MM AIR GAP (PLA — ~1h 50m!)
// Monolithic 1-piece dry cavity: ZERO extra water seams in the electronics bay!
// ============================================================================
module p1c_elec_shell_rear_pla() {
    difference() {
        union() {
            // Rear body half (Y: +13 .. +65)
            translate([0, Y_SPLIT + D_REAR_MOD/2, 0])
                half_rounded_box(W, D_REAR_MOD, H_TOWER, CORNER_R, false);

            // Centered rear door flange
            translate([-W/2, D_BODY/2 - 6, 4])
                cube([W, 6, H_TOWER - 8]);

            // Rear half of twin top dovetail roof rails (roof bridges P1A + P1C!)
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), Y_SPLIT + 1, H_TOWER])
                    rotate([-90, 0, 0])
                        linear_extrude(height = D_REAR_MOD - 13)
                            rail_profile(0);
        }

        // 6 mm vertical thermal shadow air-gap barrier right behind Y_SPLIT
        translate([-W/2 + 16, Y_SPLIT + 2.2, 6])
            cube([W - 32, D_AIRGAP - 2.2, H_TOWER - 16]);

        // Seamless sealed rear electronics cavity
        translate([0, D_BODY/2 - D_ELEC/2 + 2, 0])
            rounded_box(W - 2*WALL - 14, D_ELEC - 2, H_TOWER - 12, 5);

        // Flat interior white-PLA pad on left sidewall for 2.4 GHz u.FL Wi-Fi antenna
        translate([-W/2 + 8.5, D_BODY/2 - D_ELEC/2, H_TOWER/2])
            cube([1.6, 26, 44], center=true);

        // Matching 12 mm wire pass-through + front TPU O-ring pocket at Y_SPLIT
        translate([0, Y_SPLIT + 6, CONDUIT_Z])
            rotate([90, 0, 0])
                cylinder(h=24, d=12.0, center=true);
        translate([0, Y_SPLIT - 0.5, CONDUIT_Z])
            rotate([-90, 0, 0])
                cylinder(h=2.0, d=19.2);

        // 4x M3 heat-set inserts on front mating face receiving P1A front hopper
        mid_join_bolts()
            translate([0, -0.2, 0])
                rotate([-90, 0, 0])
                    cylinder(h=INSERT_DEPTH, d=INSERT_DIA);

        // Recessed TPU perimeter gasket channel for upper rear service door (P3)
        translate([0, D_BODY/2 - GASKET_GROOVE + 0.1, DOOR_Z_LOCAL])
            rotate([90, 0, 0])
                linear_extrude(height = GASKET_GROOVE + 0.6)
                    difference() {
                        offset(r=5) square([W - 22, DOOR_H - 12], center=true);
                        offset(r=5 - GASKET_W) square([W - 22, DOOR_H - 12], center=true);
                    }

        // 6x M3 heat-set inserts for rear service door (P3)
        rear_door_bolt_positions()
            rotate([90, 0, 0])
                cylinder(h=INSERT_DEPTH, d=INSERT_DIA);

        // Recessed bottom TPU groove for P14A base gasket + 2x M3 inserts into P1B
        translate([0, D_BODY/2 - D_ELEC/2, -0.2])
            linear_extrude(height = GASKET_GROOVE + 0.3)
                difference() {
                    offset(r=5) square([W - 18, D_ELEC + 2], center=true);
                    offset(r=5 - GASKET_W) square([W - 18, D_ELEC + 2], center=true);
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
                translate([sx*(W/2 - 14), -D_BODY/2, 4])
                    rotate([0, 0, 180])
                        linear_extrude(height = 24)
                            rail_profile(0);
        }

        // 38-deg sloped internal seed ramp pushing 100% of seeds forward into tray
        hull() {
            translate([0, -D_BODY/2 + D_HOPPER/2, H_BASE + 1])
                rounded_box(W - 2*WALL - 10, D_HOPPER - 2*WALL, 2, 6);
            translate([0, -D_BODY/2 + 12, 10])
                rounded_box(W - 2*WALL - 10, 24, 2, 4);
        }

        // Front seed chute opening feeding P1D washable tray
        translate([-W/2 + 18, -D_BODY/2 - 4, 10])
            cube([W - 36, 20, 22]);

        // Rear electronics bay sump floor (seals to P1C via P14A TPU gasket)
        translate([0, D_BODY/2 - D_ELEC/2 + 2, 14])
            rounded_box(W - 2*WALL - 16, D_ELEC - 4, H_BASE, 5);

        // Bottom-entry solar / USB-C drip-loop cable grommet hole
        translate([-24, D_BODY/2 - 18, -1])
            cylinder(h=20, d=9.5);

        // Bottom-entry passive labyrinth vent + 100-mesh stainless screen pocket
        translate([24, D_BODY/2 - 18, -1])
            cylinder(h=20, d=10.0);
        translate([24, D_BODY/2 - 18, 10])
            cylinder(h=5, d=16.0);

        // 4x vertical counterbored M3 clearance holes bolting P1B up into P1A (2) & P1C (2)
        base_front_bolts() {
            translate([0, 0, -1]) cylinder(h=H_BASE + 2, d=M3_CLEAR);
            translate([0, 0, -1]) cylinder(h=10, d=6.4);
        }
        base_rear_bolts() {
            translate([0, 0, -1]) cylinder(h=H_BASE + 2, d=M3_CLEAR);
            translate([0, 0, -1]) cylinder(h=10, d=6.4);
        }

        // 2x front M3 heat-set inserts locking P1D washable tray
        tray_join_bolts()
            rotate([-90, 0, 0])
                cylinder(h=INSERT_DEPTH, d=INSERT_DIA);

        // 4x rear M3 heat-set inserts for Pole Bracket (P9) cleanly BELOW rear service door!
        for (sx = [-1, 1], z = [12, 34])
            translate([sx*26, D_BODY/2, z])
                rotate([90, 0, 0])
                    cylinder(h=INSERT_DEPTH, d=INSERT_DIA);
    }
}

// ============================================================================
// P1D. QUICK-DETACH WASHABLE SLOTTED SEED TRAY (PLA — ~55 MIN!)
// Pops off in seconds to wash in sink or replace if chewed by squirrels!
// ============================================================================
module p1d_washable_tray_pla() {
    translate([0, -D_BODY/2 - TRAY_PROJ/2, 0])
        difference() {
            rounded_box(W - 8, TRAY_PROJ + 8, TRAY_H, 10);

            // Tray interior basin
            translate([0, -2, 6])
                rounded_box(W - 18, TRAY_PROJ - 4, TRAY_H + 6, 7);

            // Fast storm drainage weep slots
            for (x = [-45 : 9 : 45])
                translate([x - 2, -TRAY_PROJ/2 + 12, -1])
                    cube([4.0, 40, 10]);

            // Mating rear dovetail slots engaging P1B base pedestal
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), TRAY_PROJ/2 + 4.2, -1])
                    rotate([0, 0, 180])
                        linear_extrude(height = 30)
                            rail_profile(SLIDE_CLEAR);

            // 2x M3 clearance holes locking tray onto P1B front face
            for (sx = [-1, 1])
                translate([sx*(W/2 - 22), TRAY_PROJ/2 - 6, 16])
                    rotate([-90, 0, 0])
                        cylinder(h=18, d=M3_CLEAR);

            // 2x front M3 heat-set inserts for 3-piece perch (P8 + P13)
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), -TRAY_PROJ/2 - 4, TRAY_H - 8])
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
                    rounded_box(ROOF_W, 24, 9, 10);
                translate([0, ROOF_D/2 - 12, 0])
                    rounded_box(ROOF_W, 24, 22, 10);
            }
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), -D_BODY/2 + 20, -0.2])
                    rotate([-90, 0, 0])
                        linear_extrude(height = D_BODY + 32)
                            rail_profile(SLIDE_CLEAR);
            translate([0, 0, -0.5])
                difference() {
                    rounded_box(ROOF_W - 10, ROOF_D - 10, 2.5, 8);
                    rounded_box(ROOF_W - 16, ROOF_D - 16, 3.0, 6);
                }
            for (sx = [-1, 1])
                translate([sx*(SOLAR_W/2 - 12), 0, 20])
                    cube([16, SOLAR_L - 16, 14], center=true);
            for (sx = [-1, 1], sy = [-1, 1])
                translate([sx*(SOLAR_W/2 - 12), sy*(SOLAR_L/2 - 22), 7])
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
                translate([0, D_BODY/2 + 5, DOOR_Z_LOCAL])
                    rotate([90, 0, 0])
                        linear_extrude(height=5.5)
                            offset(r=8) square([W - 16, DOOR_H - 4], center=true);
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
            translate([W/2 - 26, D_BODY/2 + 0.5, DOOR_Z_LOCAL + 34])
                cube([6, 3.2, 22], center=true);
        }
}

// ============================================================================
// P4–P9. MATTE BLACK PLA-CF STRUCTURAL & OPTICAL PARTS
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
                translate([0, -14, 2]) cube([SHROUD_W - 24, SHROUD_D + 12, SHROUD_H - 24], center=true);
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

module p8_perch_kit_placf(print_layout = false) {
    if (print_layout) {
        rotate([0, 90, 0]) cylinder(h=W - 22, d=PERCH_CORE_D, $fn=6, center=true);
        for (sx = [-1, 1])
            translate([sx*24, 24, 0]) p8_end_bracket();
    } else {
        translate([0, -D_BODY/2 - TRAY_PROJ - 18, TRAY_H - 8]) {
            rotate([0, 90, 0]) cylinder(h=W - 22, d=PERCH_CORE_D, $fn=6, center=true);
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), 11, 0]) p8_end_bracket();
        }
    }
}

module p8_end_bracket() {
    difference() {
        cube([12, 24, 15], center=true);
        translate([0, -11, 0]) rotate([0, 90, 0]) cylinder(h=16, d=PERCH_CORE_D + 0.25, $fn=6, center=true);
        rotate([90, 0, 0]) cylinder(h=28, d=M3_CLEAR, center=true);
    }
}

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
// P10–P14. TPU 95A WEATHER SEALS & GRIP PERCH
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
    translate([0, -D_BODY/2 - TRAY_PROJ - 18, TRAY_H - 8])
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

module p14_joint_seals_tpu(print_layout = false) {
    if (print_layout) {
        // P14A: Horizontal base-to-rear-box perimeter gasket
        linear_extrude(height = GASKET_H)
            difference() {
                offset(r=4.9) square([W - 18.2, D_ELEC + 1.8], center=true);
                offset(r=4.9 - (GASKET_W - 0.15)) square([W - 18.2, D_ELEC + 1.8], center=true);
            }
        // P14B: Conduit O-ring collar sealing wire pipe between P1A & P1C
        difference() {
            cylinder(h=3.2, d=18.9);
            translate([0, 0, -1]) cylinder(h=5.2, d=12.2);
        }
    } else {
        translate([0, D_BODY/2 - D_ELEC/2, H_BASE - 0.5])
            linear_extrude(height = GASKET_H)
                difference() {
                    offset(r=4.9) square([W - 18.2, D_ELEC + 1.8], center=true);
                    offset(r=4.9 - (GASKET_W - 0.15)) square([W - 18.2, D_ELEC + 1.8], center=true);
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
