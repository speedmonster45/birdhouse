#!/usr/bin/env bash
set -euo pipefail

# Batch-export all Bambu Lab P2S v3 ultra-modular (55m–2h55m, ZERO support) STL files.
# First time only: Right-click /Applications/OpenSCAD.app -> Open to approve macOS Gatekeeper.

OPENSCAD_BIN="${OPENSCAD_BIN:-openscad}"
if ! command -v "$OPENSCAD_BIN" >/dev/null 2>&1; then
  FOUND_APP=$(ls -d /Applications/OpenSCAD*.app/Contents/MacOS/OpenSCAD 2>/dev/null | head -n 1 || true)
  if [ -n "$FOUND_APP" ] && [ -x "$FOUND_APP" ]; then
    OPENSCAD_BIN="$FOUND_APP"
  else
    echo "ERROR: OpenSCAD not found in /Applications."
    exit 1
  fi
fi

mkdir -p exports/PLA exports/PLA-CF exports/TPU

export_part() {
  local folder="$1"
  local part="$2"
  echo "Rendering ${folder}/${part}.stl ..."
  "$OPENSCAD_BIN" -o "exports/${folder}/${part}.stl" -D "PART_TO_RENDER=\"${part}\"" feeder_parametric.scad
}

# Plate 0: 15-min Calibration Coupon
export_part "PLA" "tolerance_coupon"

# Matte Ivory / White PLA (All ZERO supports, every single plate 55m–2h 35m!)
export_part "PLA" "p1a_hopper_front_pla"
export_part "PLA" "p1c_elec_shell_rear_pla"
export_part "PLA" "p1b_base_pedestal_pla"
export_part "PLA" "p1d_washable_tray_pla"
export_part "PLA" "p2_roof_pla"
export_part "PLA" "p3_rear_door_pla"

# Matte Black PLA-CF (ZERO supports — 1 plate ~2h 55m or split into 2x ~1h 30m!)
export_part "PLA-CF" "p4_camera_shroud_placf"
export_part "PLA-CF" "p5_elec_sled_placf"
export_part "PLA-CF" "p6_cam_carrier_placf"
export_part "PLA-CF" "p7_solar_rails_placf"
export_part "PLA-CF" "p8_perch_kit_placf"
export_part "PLA-CF" "p9_pole_bracket_placf"

# Charcoal / Orange TPU 95A (ZERO supports — ~2h 35m total)
export_part "TPU" "p10_rear_gasket_tpu"
export_part "TPU" "p11_cam_gasket_tpu"
export_part "TPU" "p12_grommets_tpu"
export_part "TPU" "p13_perch_sleeve_tpu"
export_part "TPU" "p14_joint_seals_tpu"

echo "All 17 ultra-modular STL files exported into cad/exports/{PLA,PLA-CF,TPU}/"
