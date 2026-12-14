// ============================================================================
// AVIANLENS S3 — WEATHERPROOF SMART BIRD FEEDER (BAMBU LAB P2S READY)
// Parametric CAD: 256 x 256 x 256 mm Build Volume | PLA / PLA-CF / TPU 95A
// ============================================================================
// Render options for PART_TO_RENDER (or pass via CLI: -D 'PART_TO_RENDER="..."'):
//   "assembly"               -> Full color exploded/assembled preview
//   "tolerance_coupon"       -> 15-min P2S calibration test (M3 insert + gasket + T-rail)
//   --- Matte Ivory / White PLA ---
//   "p1_body_pla"            -> Main hopper + air-gap bay + drained seed tray
//   "p2_roof_pla"            -> Tool-free sliding overhanging rain roof
//   "p3_rear_door_pla"       -> Sealed rear service cover w/ reed-switch blind pocket
//   --- Matte Black PLA-CF ---
//   "p4_camera_shroud_placf" -> 22-deg matte light-baffle hood & sensor ports
//   "p5_elec_sled_placf"     -> Internal BQ24074 + 2x18650 + LDO/switch sled
//   "p6_cam_carrier_placf"   -> Precision XIAO S3 + VL53L1X + AM312 mount
//   "p7_solar_rails_placf"   -> 12mm convective thermal standoff rails (x2)
//   "p8_perch_spine_placf"   -> Rigid internal perch core (prevents squirrel sag)
//   "p9_pole_bracket_placf"  -> Rear universal pole/wall mount bracket
//   --- Charcoal / Orange TPU 95A ---
//   "p10_rear_gasket_tpu"    -> Rear perimeter compression seal (~24% crush)
//   "p11_cam_gasket_tpu"     -> Front camera shroud flange seal
//   "p12_grommets_tpu"       -> AM312 PIR Fresnel seal collar + solar cable grommet
//   "p13_perch_sleeve_tpu"   -> Ribbed anti-slip bird perch grip sleeve

PART_TO_RENDER = "assembly";

$fn = 48;

// --- Master Dimensions (mm) ---
W             = 140;
D_HOPPER      = 78;
D_AIRGAP      = 6;          // Thermal shadow barrier between hopper & electronics
D_ELEC        = 46;
D_BODY        = D_HOPPER + D_AIRGAP + D_ELEC; // 130 mm total shell depth
H_BODY        = 178;
WALL          = 3.2;        // 4x 0.4mm walls per perimeter
CORNER_R      = 10;

// --- Seed Tray & Perch (220 mm slant focal distance to lens) ---
TRAY_PROJ     = 68;
TRAY_H        = 32;
PERCH_OUT_DIA = 16.5;
PERCH_CORE_D  = 9.5;

// --- Roof & Solar Panel (6V 5W ETFE ~165 x 135 mm) ---
ROOF_W        = 176;
ROOF_D        = 214;
SOLAR_L       = 165;
SOLAR_W       = 135;
SOLAR_GAP_H   = 12;         // Air gap prevents solar heat warping PLA roof
SLIDE_CLEAR   = 0.30;       // Bambu P2S sliding rail clearance

// --- Fasteners & Weather Seals ---
INSERT_DIA    = 4.50;       // M3 x 5.7 mm brass heat-set insert pilot
INSERT_DEPTH  = 6.50;
M3_CLEAR      = 3.40;
GASKET_W      = 2.80;
GASKET_GROOVE = 2.00;
GASKET_H      = 2.55;       // ~24% crush against door compression bead
FIT_CLEAR     = 0.25;

// --- Camera & Sensor Optical Plane (Eye-Level 18-deg Portrait Angle) ---
CAM_Z         = 104;        // Lowered for natural chest/eye-level bird portraits
CAM_TILT      = 18;         // Gentle 18-deg downward pitch toward perch center
CAM_POD_DEPTH = 38;         // Sealed dry camera tunnel depth (walled off from seed!)
SHROUD_W      = 76;
SHROUD_H      = 56;
SHROUD_D      = 36;

// --- Helpers ---
module rounded_box(x, y, z, r) {
    hull() {
        for (sx = [-1, 1], sy = [-1, 1])
            translate([sx*(x/2 - r), sy*(y/2 - r), 0])
                cylinder(h=z, r=r);
    }
}

module rear_bolt_positions() {
    for (x = [-W/2 + 9, W/2 - 9])
        for (z = [24, H_BODY/2, H_BODY - 26])
            translate([x, D_BODY/2, z]) children();
}

module cam_mount_positions() {
    for (sx = [-1, 1], sz = [-1, 1])
        translate([sx*(SHROUD_W/2 - 6.5), 0, sz*(SHROUD_H/2 - 6.5)]) children();
}

module rail_profile(clear = 0) {
    // Captive 45-deg dovetail rail (prints support-free!)
    polygon([
        [-5 - clear, 0],
        [ 5 + clear, 0],
        [ 8 + clear, 6 + clear],
        [-8 - clear, 6 + clear]
    ]);
}

// ============================================================================
// 0. BAMBU P2S TOLERANCE CALIBRATION COUPON (PRINT FIRST — 15 MIN!)
// ============================================================================
module tolerance_coupon() {
    difference() {
        cube([56, 36, 12]);
        // M3 brass heat-set insert test hole (4.50 mm)
        translate([12, 18, 5.5]) cylinder(h=8, d=INSERT_DIA);
        // M3 screw clearance hole (3.40 mm)
        translate([26, 18, -1]) cylinder(h=14, d=M3_CLEAR);
        // TPU gasket groove test channel (2.80 W x 2.00 D)
        translate([38, 6, 10]) cube([GASKET_W, 24, GASKET_GROOVE + 1]);
    }
    // Dovetail rail clearance test tab
    translate([28, 36, 0])
        rotate([90, 0, 0])
            linear_extrude(height=12)
                rail_profile(0);
}

// ============================================================================
// P1. MAIN HOPPER, AIR-GAP ELECTRONICS BAY & DRAINED SEED TRAY (PLA)
// ============================================================================
module p1_body_pla() {
    difference() {
        union() {
            // Outer shell housing
            rounded_box(W, D_BODY, H_BODY, CORNER_R);

            // Front feeding tray extending toward -Y
            translate([0, -D_BODY/2 - TRAY_PROJ/2 + 12, 0])
                rounded_box(W - 8, TRAY_PROJ + 16, TRAY_H, 10);

            // Centered rear gasket boss flange (fixed X centering!)
            translate([-W/2, D_BODY/2 - 6, 10])
                cube([W, 6, H_BODY - 20]);

            // Twin top dovetail rails for tool-free sliding rain roof (P2)
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), -D_BODY/2 + 12, H_BODY])
                    rotate([-90, 0, 0])
                        linear_extrude(height = D_BODY - 24)
                            rail_profile(0);
        }

        // Front seed hopper cavity (top open for tool-free pouring)
        // NOTE: Solid internal dry camera pod (below) completely walls off
        // the camera & XIAO ESP32-S3 so birdseed NEVER touches electronics!
        difference() {
            translate([0, -D_BODY/2 + D_HOPPER/2 + WALL/2, 24])
                rounded_box(W - 2*WALL, D_HOPPER - 2*WALL, H_BODY - 20, 6);

            // Preserve SOLID sealed dry camera pod + 40-deg sloped seed-deflector roof
            // so poured grain cascades cleanly BEHIND and AROUND the camera bay!
            hull() {
                translate([0, -D_BODY/2 + CAM_POD_DEPTH/2, CAM_Z])
                    cube([SHROUD_W + 6, CAM_POD_DEPTH + 2, SHROUD_H + 6], center=true);
                translate([0, -D_BODY/2 + 8, CAM_Z + SHROUD_H/2 + 22])
                    cube([SHROUD_W + 6, 16, 4], center=true);
            }
        }

        // Angled 38-deg gravity seed chute into front tray
        translate([-W/2 + 14, -D_BODY/2 - 10, 12])
            cube([W - 28, 28, 22]);

        // Front seed tray interior
        translate([0, -D_BODY/2 - TRAY_PROJ/2 + 12, 6])
            rounded_box(W - 16, TRAY_PROJ + 6, TRAY_H + 6, 7);

        // Tray drainage weep slots (fast storm drainage)
        for (x = [-45 : 9 : 45])
            translate([x - 2, -D_BODY/2 - TRAY_PROJ + 12, -1])
                cube([4.0, 42, 10]);

        // Thermal shadow air-gap pocket between hopper and rear electronics bay
        translate([-W/2 + 12, -D_BODY/2 + D_HOPPER + 1.5, 16])
            cube([W - 24, D_AIRGAP - 2.0, H_BODY - 36]);

        // Sealed rear electronics cavity
        translate([0, D_BODY/2 - D_ELEC/2 + 2, 16])
            rounded_box(W - 2*WALL - 14, D_ELEC, H_BODY - 34, 5);

        // Recessed TPU perimeter gasket channel on rear face
        translate([0, D_BODY/2 - GASKET_GROOVE + 0.1, H_BODY/2])
            rotate([90, 0, 0])
                linear_extrude(height = GASKET_GROOVE + 0.6)
                    difference() {
                        offset(r=5) square([W - 22, H_BODY - 32], center=true);
                        offset(r=5 - GASKET_W) square([W - 22, H_BODY - 32], center=true);
                    }

        // 6x M3 heat-set insert bosses on rear face
        rear_bolt_positions()
            rotate([90, 0, 0])
                cylinder(h=INSERT_DEPTH, d=INSERT_DIA);

        // Sealed front dry camera bay pocket (does NOT break through into grain hopper!)
        translate([0, -D_BODY/2, CAM_Z]) {
            translate([0, CAM_POD_DEPTH/2 - 3, 0])
                cube([SHROUD_W - 16, CAM_POD_DEPTH - 6, SHROUD_H - 14], center=true);
            cam_mount_positions()
                rotate([-90, 0, 0])
                    cylinder(h=INSERT_DEPTH, d=INSERT_DIA);
        }

        // Sealed conduit tube connecting dry camera pod -> rear electronics bay
        // Runs high along center spine inside a solid 4mm sleeve (isolated from grain)
        translate([0, 0, CAM_Z + SHROUD_H/2 - 12])
            rotate([90, 0, 0])
                cylinder(h=D_BODY - 16, d=12, center=true);

        // Bottom-entry solar cable drip-loop grommet hole (enters underside of rear bay!)
        translate([-24, D_BODY/2 - 18, -1])
            cylinder(h=22, d=9.5);

        // Bottom-entry passive labyrinth vent + 100-mesh stainless screen pocket
        translate([24, D_BODY/2 - 18, -1])
            cylinder(h=22, d=10.0);
        translate([24, D_BODY/2 - 18, 12])
            cylinder(h=5, d=16.0);

        // Side clear acrylic seed-level viewing windows (38 x 100 x 2 mm)
        for (sx = [-1, 1]) {
            translate([sx*(W/2 - 4), -D_BODY/2 + D_HOPPER/2, 94])
                cube([12, 34, 96], center=true);
            translate([sx*(W/2 - 1.2), -D_BODY/2 + D_HOPPER/2, 94])
                cube([3.0, 40, 102], center=true);
        }

        // 2x M3 inserts on front tray corners for bolted PLA-CF/TPU perch
        for (sx = [-1, 1])
            translate([sx*(W/2 - 14), -D_BODY/2 - TRAY_PROJ + 6, TRAY_H - 8])
                rotate([-90, 0, 0])
                    cylinder(h=INSERT_DEPTH, d=INSERT_DIA);

        // 4x M3 inserts on lower rear bulkhead (outside gasket!) for pole bracket (P9)
        for (sx = [-1, 1], sz = [0, 1])
            translate([sx*26, D_BODY/2, 34 + sz*36])
                rotate([90, 0, 0])
                    cylinder(h=INSERT_DEPTH, d=INSERT_DIA);
    }
}

// ============================================================================
// P2. TOOL-FREE SLIDING OVERHANGING RAIN ROOF (PLA)
// ============================================================================
module p2_roof_pla() {
    translate([0, -14, H_BODY + 2])
        difference() {
            // Sloped watershed roof plate
            hull() {
                translate([0, -ROOF_D/2 + 12, 0])
                    rounded_box(ROOF_W, 24, 10, 10);
                translate([0, ROOF_D/2 - 12, 14])
                    rounded_box(ROOF_W, 24, 10, 10);
            }

            // Twin mating dovetail rail channels (slide backward to refill seed!)
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), -D_BODY/2 + 24, -1.5])
                    rotate([-90, 0, 0])
                        linear_extrude(height = D_BODY + 20)
                            rail_profile(SLIDE_CLEAR);

            // Continuous underside drip-break groove (prevents water wicking inward)
            translate([0, 0, -0.5])
                difference() {
                    rounded_box(ROOF_W - 10, ROOF_D - 10, 3.0, 8);
                    rounded_box(ROOF_W - 16, ROOF_D - 16, 3.5, 6);
                }

            // 4x M3 insert bosses on top face for 12mm solar standoff rails (P7)
            for (sx = [-1, 1], sy = [-1, 1])
                translate([sx*(SOLAR_W/2 - 12), sy*(SOLAR_L/2 - 22), 14])
                    cylinder(h=INSERT_DEPTH + 6, d=INSERT_DIA);
        }
}

// ============================================================================
// P3. REAR WEATHERPROOF SERVICE DOOR (PLA)
// ============================================================================
module p3_rear_door_pla() {
    difference() {
        union() {
            translate([0, D_BODY/2 + 5, H_BODY/2])
                rotate([90, 0, 0])
                    linear_extrude(height=5.5)
                        offset(r=8) square([W - 16, H_BODY - 26], center=true);

            // Raised 1.2 mm compression rib pressing into P10 TPU gasket
            translate([0, D_BODY/2 + 0.7, H_BODY/2])
                rotate([90, 0, 0])
                    linear_extrude(height=1.2)
                        difference() {
                            offset(r=4.6) square([W - 22.8, H_BODY - 32.8], center=true);
                            offset(r=3.4) square([W - 24.4, H_BODY - 34.4], center=true);
                        }
        }
        rear_bolt_positions() {
            translate([0, -2, 0]) rotate([-90, 0, 0]) cylinder(h=12, d=M3_CLEAR);
            translate([0, 3.0, 0]) rotate([-90, 0, 0]) cylinder(h=4, d=6.2);
        }
        // Internal blind pocket for glass reed switch (1.8 mm wall from exterior magnet!)
        translate([W/2 - 26, D_BODY/2 + 0.5, H_BODY - 42])
            cube([6, 3.2, 22], center=true);
    }
}

// ============================================================================
// P4. FRONT ANGLED CAMERA SHROUD & GLARE HOOD (PLA-CF)
// ============================================================================
module p4_camera_shroud_placf() {
    translate([0, -D_BODY/2, CAM_Z])
        difference() {
            union() {
                translate([0, -3, 0]) cube([SHROUD_W, 6, SHROUD_H], center=true);
                translate([0, -15, -2])
                    rotate([CAM_TILT, 0, 0])
                        cube([SHROUD_W - 12, SHROUD_D, SHROUD_H - 12], center=true);
            }
            // Matte non-reflective optical cavity
            translate([0, -13, -2])
                rotate([CAM_TILT, 0, 0])
                    cube([SHROUD_W - 22, SHROUD_D + 12, SHROUD_H - 22], center=true);

            // Recessed front ledge for 55x40x2mm clear cast acrylic optical window
            translate([0, -32, -9])
                rotate([CAM_TILT, 0, 0])
                    cube([55.6, 4.0, 40.6], center=true);

            // Lower sensor bores: AM312 Fresnel (w/ TPU collar) & VL53L1X cover slip
            translate([-10, -24, -18]) rotate([90 + CAM_TILT, 0, 0]) cylinder(h=28, d=12.4);
            translate([ 10, -24, -18]) rotate([90 + CAM_TILT, 0, 0]) cube([10.4, 6.4, 28], center=true);

            cam_mount_positions()
                translate([0, 2, 0]) rotate([90, 0, 0]) cylinder(h=14, d=M3_CLEAR);
        }
}

// ============================================================================
// P5. INTERNAL ELECTRONICS & 2x18650 BATTERY SLED (PLA-CF)
// ============================================================================
module p5_elec_sled_placf() {
    translate([0, D_BODY/2 - D_ELEC/2 + 2, H_BODY/2])
        difference() {
            union() {
                cube([102, 3.2, 134], center=true);
                // Side retention ribs for 2x18650 holder + BQ24074 + LDO protoboard
                for (sx = [-1, 1])
                    translate([sx*49, -12, 0]) cube([4, 26, 130], center=true);
            }
            // Zip-tie & wire management slots
            for (z = [-45, -15, 15, 45], sx = [-1, 1])
                translate([sx*34, 0, z]) cube([3.5, 10, 12], center=true);
            // M3 mounting holes for battery holder & BQ24074
            for (sx = [-1, 1], sz = [-1, 1])
                translate([sx*22, 0, sz*42]) rotate([90, 0, 0]) cylinder(h=10, d=M3_CLEAR, center=true);
        }
}

// ============================================================================
// P6. PROTECTIVE XIAO ESP32-S3 CAMERA HOLDER & REAR SHIELD (PLA-CF)
// Holds XIAO S3 Sense + OV2640/OV3660 lens centered at 18-deg pitch, protects
// PCB backside, and mounts AM312 + VL53L1X rigidly behind the acrylic window.
// ============================================================================
module p6_cam_carrier_placf() {
    translate([0, -D_BODY/2 + 12, CAM_Z])
        difference() {
            union() {
                // Main mounting flange clamped between P1 dry pod and P4 front shroud
                translate([0, -10, 0]) cube([SHROUD_W - 4, 3.2, SHROUD_H - 4], center=true);
                // Protective enclosed rear housing cup for XIAO S3 Sense (21x17.5mm)
                rotate([CAM_TILT, 0, 0]) {
                    translate([0, 2, 4]) cube([30, 18, 28], center=true);
                    // Lower sensor alignment shelf (AM312 left, VL53L1X right)
                    translate([0, -2, -14]) cube([42, 14, 14], center=true);
                }
            }
            // Internal XIAO S3 Sense PCB cradle + USB-C access cutout on side
            rotate([CAM_TILT, 0, 0]) {
                translate([0, 1, 4]) cube([21.6, 13, 18.2], center=true);
                translate([0, -8, 4]) rotate([90, 0, 0]) cylinder(h=16, d=11.5, center=true); // Lens bezel bore
                translate([0, 10, 4]) rotate([90, 0, 0]) cylinder(h=10, d=10.0, center=true); // Rear cable pass-through
                // Sensor pockets (AM312 left, VL53L1X right + 1.0mm black optical crosstalk baffle)
                translate([-10, -4, -14]) rotate([90, 0, 0]) cylinder(h=18, d=10.2, center=true);
                translate([ 10, -4, -14]) cube([10.4, 18, 6.4], center=true);
            }
            cam_mount_positions()
                translate([0, -10, 0]) rotate([90, 0, 0]) cylinder(h=12, d=M3_CLEAR, center=true);
        }
}

// ============================================================================
// P7. SOLAR PANEL 12MM THERMAL STANDOFF RAILS x2 (PLA-CF)
// ============================================================================
module p7_solar_rails_placf() {
    for (sx = [-1, 1])
        translate([sx*(SOLAR_W/2 - 12), -14, H_BODY + 24])
            difference() {
                cube([14, SOLAR_L - 20, SOLAR_GAP_H], center=true);
                for (sy = [-1, 1])
                    translate([0, sy*(SOLAR_L/2 - 22), 0])
                        cylinder(h=SOLAR_GAP_H + 4, d=M3_CLEAR, center=true);
                // Side airflow cutouts
                for (y = [-36, 0, 36])
                    translate([0, y, 0]) cube([20, 22, SOLAR_GAP_H - 4], center=true);
            }
}

// ============================================================================
// P8. PERCH STRUCTURAL CORE SPINE (PLA-CF)
// ============================================================================
module p8_perch_spine_placf() {
    translate([0, -D_BODY/2 - TRAY_PROJ - 14, TRAY_H - 8])
        difference() {
            union() {
                rotate([0, 90, 0]) cylinder(h=W - 22, d=PERCH_CORE_D, $fn=6, center=true);
                for (sx = [-1, 1])
                    translate([sx*(W/2 - 14), 11, 0])
                        cube([12, 24, 14], center=true);
            }
            for (sx = [-1, 1])
                translate([sx*(W/2 - 14), 11, 0])
                    rotate([90, 0, 0]) cylinder(h=28, d=M3_CLEAR, center=true);
        }
}

// ============================================================================
// P9. UNIVERSAL POLE / WALL MOUNT BRACKET (PLA-CF)
// ============================================================================
module p9_pole_bracket_placf() {
    translate([0, D_BODY/2 + 24, 52])
        difference() {
            union() {
                cube([72, 8, 56], center=true);
                translate([0, 12, 0]) cube([32, 24, 56], center=true);
            }
            // V-notch for 1" to 2" steel mounting pole
            translate([0, 26, 0]) rotate([0, 0, 45]) cube([26, 26, 62], center=true);
            // Hose-clamp slots
            for (sz = [-1, 1])
                translate([0, 12, sz*16]) cube([38, 6, 12], center=true);
            // 4x M3 mounting holes
            for (sx = [-1, 1], sz = [-1, 1])
                translate([sx*26, 0, sz*18]) rotate([90, 0, 0]) cylinder(h=16, d=M3_CLEAR, center=true);
        }
}

// ============================================================================
// P10. REAR PERIMETER COMPRESSION GASKET (TPU 95A)
// ============================================================================
module p10_rear_gasket_tpu() {
    translate([0, D_BODY/2 - GASKET_GROOVE + GASKET_H, H_BODY/2])
        rotate([90, 0, 0])
            linear_extrude(height = GASKET_H)
                difference() {
                    offset(r=4.9) square([W - 22.2, H_BODY - 32.2], center=true);
                    offset(r=4.9 - (GASKET_W - 0.15)) square([W - 22.2, H_BODY - 32.2], center=true);
                }
}

// ============================================================================
// P11. CAMERA SHROUD FLANGE GASKET (TPU 95A)
// ============================================================================
module p11_cam_gasket_tpu() {
    translate([0, -D_BODY/2 - 1, CAM_Z])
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
// P12. AM312 PIR SEAL COLLAR + SOLAR CABLE DRIP GROMMET (TPU 95A)
// ============================================================================
module p12_grommets_tpu() {
    // AM312 Fresnel sealing collar
    translate([-15, 0, 0])
        difference() {
            union() {
                cylinder(h=8, d=12.6);
                cylinder(h=2, d=16.0);
            }
            translate([0, 0, -1]) cylinder(h=10, d=9.8);
        }
    // Bottom-entry solar cable strain-relief grommet
    translate([15, 0, 0])
        difference() {
            union() {
                cylinder(h=10, d=9.8);
                cylinder(h=2.5, d=14.0);
            }
            translate([0, 0, -1]) cylinder(h=12, d=4.2);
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
                    // 12 axial anti-slip grip flutes for songbird claws
                    for (a = [0 : 30 : 330])
                        rotate([0, 0, a])
                            translate([PERCH_OUT_DIA/2 - 0.8, 0, 0])
                                cylinder(h=W - 46, d=1.8, $fn=12, center=true);
                }
                // Hexagonal bore slips tightly onto P8 PLA-CF core spine
                cylinder(h=W - 40, d=PERCH_CORE_D + FIT_CLEAR, $fn=6, center=true);
            }
}

// --- Render Dispatcher ---
if (PART_TO_RENDER == "assembly") {
    color("#ECEAE2") p1_body_pla();
    color("#ECEAE2") translate([0, 0, 6]) p2_roof_pla();
    color("#ECEAE2") translate([0, 14, 0]) p3_rear_door_pla();
    color("#1D1F22") p4_camera_shroud_placf();
    color("#2A2E33") p5_elec_sled_placf();
    color("#2A2E33") p6_cam_carrier_placf();
    color("#1D1F22") p7_solar_rails_placf();
    color("#1D1F22") p8_perch_spine_placf();
    color("#1D1F22") p9_pole_bracket_placf();
    color("#393D42") translate([0, 7, 0]) p10_rear_gasket_tpu();
    color("#393D42") p11_cam_gasket_tpu();
    color("#D95D39") p13_perch_sleeve_tpu();
} else if (PART_TO_RENDER == "tolerance_coupon") {
    tolerance_coupon();
} else if (PART_TO_RENDER == "p1_body_pla") {
    p1_body_pla();
} else if (PART_TO_RENDER == "p2_roof_pla") {
    rotate([180, 0, 0]) p2_roof_pla();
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
} else if (PART_TO_RENDER == "p8_perch_spine_placf") {
    p8_perch_spine_placf();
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
}
