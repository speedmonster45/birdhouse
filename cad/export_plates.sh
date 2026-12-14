#!/usr/bin/env bash
set -euo pipefail

# Batch-export all Bambu Lab P2S print plates grouped by filament type.
# Requires OpenSCAD CLI: brew install --cask openscad

OPENSCAD_BIN="${OPENSCAD_BIN:-openscad}"
if ! command -v "$OPENSCAD_BIN" >/dev/null 2>&1; then
  FOUND_APP=$(ls -d /Applications/OpenSCAD*.app/Contents/MacOS/OpenSCAD 2>/dev/null | head -n 1 || true)
  if [ -n "$FOUND_APP" ] && [ -x "$FOUND_APP" ]; then
    OPENSCAD_BIN="$FOUND_APP"
  else
    echo "ERROR: OpenSCAD not found in /Applications. Drag OpenSCAD.app from the downloaded DMG into /Applications and re-run."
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

# Calibration coupon first
export_part "PLA" "tolerance_coupon"

# Plate Group 1: Matte Ivory / White PLA
export_part "PLA" "p1_body_pla"
export_part "PLA" "p2_roof_pla"
export_part "PLA" "p3_rear_door_pla"

# Plate Group 2: Matte Black PLA-CF
export_part "PLA-CF" "p4_camera_shroud_placf"
export_part "PLA-CF" "p5_elec_sled_placf"
export_part "PLA-CF" "p6_cam_carrier_placf"
export_part "PLA-CF" "p7_solar_rails_placf"
export_part "PLA-CF" "p8_perch_spine_placf"
export_part "PLA-CF" "p9_pole_bracket_placf"

# Plate Group 3: Charcoal / Orange TPU 95A
export_part "TPU" "p10_rear_gasket_tpu"
export_part "TPU" "p11_cam_gasket_tpu"
export_part "TPU" "p12_grommets_tpu"
export_part "TPU" "p13_perch_sleeve_tpu"

echo "All STL files exported into cad/exports/{PLA,PLA-CF,TPU}/"
