import * as THREE from "./vendor/three.module.min.js";
import { OrbitControls } from "./vendor/OrbitControls.js";

// ============================================================================
// AVIANLENS S3 v3.2 — ULTRA-DETAIL 3D-PRINTED & ENGINEERING ASSEMBLY VIEWER
// Faithful to cad/feeder_parametric.scad (1 Three.js unit = 10 mm).
// Features: Procedural 0.20mm Bambu Lab P2S FDM layer-line & PLA-CF textures,
// rounded R=10mm shells, 45° diamond windows, dovetail rails, stepped camera
// pod, arched seed mouth + P1D U-notch, 3D perched Northern Cardinal,
// Blueprint Assembly Drawing mode with CAD edge outlines, dashed explosion
// leader lines, engineering dimensions, section cutaway, and ortho presets!
// ============================================================================

const CATEGORY_COLORS = {
  Bird: "#D14D2F",
  PLA: "#ECE7DA",
  "PLA-CF": "#3A414A",
  TPU: "#E86445",
  Acrylic: "#9EE7FF",
  Electronics: "#25A168",
  Fasteners: "#D4A438"
};

const PARTS_META = [
  {
    id: "BIRD1", name: "Northern Cardinal (3D Perched Songbird)", category: "Bird",
    spec: "Cardinalis cardinalis · Focal Target @ 220 mm", explode: [0, 3.8, 22.0],
    purpose: "Full-scale Northern Cardinal perched on the ribbed terracotta TPU perch at the exact 220 mm OV2640 sharp-focus distance and VL53L1X 4×4 laser ROI centerline."
  },
  // --- PLA (Matte Ivory, Bambu Lab P2S 0.20mm Layers) ---
  {
    id: "P1A", name: "Upper-Front Hopper & Stepped Dry Camera Pod", category: "PLA",
    spec: "Matte Ivory PLA · 2.6 mm Shell · R=10 mm · <3h 45m", explode: [0, 2.4, 2.8],
    purpose: "Rounded-front hopper with stepped sealed camera pod (84×64 mm flange → 61.2 mm housing for +25 mm wider seed channels), 45° seed deflector & bottom keel, teardrop wire conduit with 45° corbel arches, 45° diamond side windows, and proud trapezoidal dovetail roof rails."
  },
  {
    id: "P1C", name: "Seamless Rear Electronics Box + 6 mm Air Gap", category: "PLA",
    spec: "Matte Ivory PLA · 3.0 mm Wall · <3h 20m", explode: [0, 2.4, -5.2],
    purpose: "1-piece rear cavity isolating dual-18650 batteries & BQ24074 charger from rain and midday heat via a 6 mm vertical thermal shadow air-gap barrier, recessed TPU gasket groove, and proud rear dovetail roof rails."
  },
  {
    id: "P1B", name: "Lower Base Pedestal, 38° Ramp & Arched Mouth", category: "PLA",
    spec: "Matte Ivory PLA · R=10 mm · 76×23 mm Arch · <4h 20m", explode: [0, -5.4, 0],
    purpose: "Vaulted lower pedestal with an internal 38° gravity chute exiting cleanly through a support-free 76×23 mm arched front mouth into P1D, plus twin front dovetail tray locks and rear pole-bracket bulkhead."
  },
  {
    id: "P1D", name: "Quick-Detach Washable Slotted Seed Tray", category: "PLA",
    spec: "Matte Ivory PLA · 78 mm Rear U-Notch · ~1h 40m", explode: [0, -5.4, 9.6],
    purpose: "Rounded washable feeding basin with an open-top 78 mm rear U-notch mating flush with P1B's seed mouth, 10 storm-drainage weep slots, rear dovetail locks, and reinforced front perch M3 bosses."
  },
  {
    id: "P2", name: "Slim-Eave Sliding Rain Roof & Watershed Crown", category: "PLA",
    spec: "Matte Ivory PLA · 176×204 mm · ~3h 40m", explode: [0, 11.4, 0],
    purpose: "Bridges P1A and P1C on captive dovetail tracks with built-in front stop for tool-free top seed refills; 4.2 mm slim overhang eaves, pitched 9→13.5 mm crown, underside drip-break groove, and shaded weight-relief coffer."
  },
  {
    id: "P3", name: "Upper Rear Weatherproof Service Door", category: "PLA",
    spec: "Matte Ivory PLA · R=8 mm · 6× M3 · ~1h 30m", explode: [0, 2.4, -17.5],
    purpose: "Clamps against the P10 TPU gasket via 6 counterbored M3 stainless screws; features a raised perimeter compression bead and a blind internal reed-switch magnet target with zero enclosure holes."
  },
  // --- PLA-CF (Matte Black Carbon-Fiber Reinforced) ---
  {
    id: "P4", name: "18° Angled Camera Shroud & Glare Hood", category: "PLA-CF",
    spec: "Matte Black PLA-CF · 84×64 mm Flange · 18° Pitch", explode: [0, 2.4, 14.2],
    purpose: "Light-absorbing carbon-filled hood pitched 18° downward for eye-level bird portraits; features dedicated apertures for the 55×40 mm lens window, Ø12.4 mm AM312 PIR dome, and 10.4×6.4 mm ToF laser."
  },
  {
    id: "P5", name: "Internal Electronics & Dual-18650 Sled", category: "PLA-CF",
    spec: "Matte Black PLA-CF · High-Modulus 98×98 mm Sled", explode: [0, 2.4, -10.5],
    purpose: "Slides cleanly into the rear dry bay carrying the BQ24074 solar charger, 3.3V LDO/load switch, zip-tie cable slots, and 7,000 mAh battery pack without thermal creep."
  },
  {
    id: "P6", name: "Protective XIAO S3 Camera Holder & USB-C Shield", category: "PLA-CF",
    spec: "Matte Black PLA-CF · Flush Rear Flange + USB-C Slot", explode: [0, 2.4, 6.8],
    purpose: "Precision PCB cradle centering the OV2640 lens, VL53L1X ToF, and AM312 PIR at 18° with rear protection and a 13.5×9 mm USB-C cable relief slot."
  },
  {
    id: "P7", name: "12 mm Vented Solar Standoff Rails (×2)", category: "PLA-CF",
    spec: "Matte Black PLA-CF · 3× Airflow Cutouts Each", explode: [0, 15.6, 0],
    purpose: "Elevates the dark 65–75°C solar panel 12 mm off the Matte Ivory PLA roof with convective cross-ventilation cutouts so summer heat never warps the roof."
  },
  {
    id: "P8", name: "3-Piece Hex Perch Spine & End Clevis Brackets", category: "PLA-CF",
    spec: "Matte Black PLA-CF · Ø9.5 mm Hex Core Rod", explode: [0, -5.4, 15.8],
    purpose: "Straight Ø9.5 mm hexagonal core rod + twin bolt-on end clevis brackets — allows the TPU grip sleeve to slide on cleanly while resisting squirrels and creep."
  },
  {
    id: "P9", name: "Lower Rear Universal Pole / Wall Bracket", category: "PLA-CF",
    spec: "Matte Black PLA-CF · 45° Pole V-Notch + Clamp Slots", explode: [0, -5.4, -9.8],
    purpose: "Bolts onto P1B strictly below the service door with a 45° V-notch and twin horizontal hose-clamp slots for 1\"–2\" steel poles, letting you open the rear bay while mounted."
  },
  // --- TPU 95A (Weather Seals & Ribbed Grip) ---
  {
    id: "P10", name: "Rear Door Perimeter Compression Gasket", category: "TPU",
    spec: "Charcoal TPU 95A · 2.55 mm · ~24% Compression", explode: [0, 2.4, -14.0],
    purpose: "Seats inside P1C's recessed perimeter groove and compresses against P3's raised bead for IP54–IP65 rain protection."
  },
  {
    id: "P11", name: "Front Camera Shroud Flange Gasket", category: "TPU",
    spec: "Charcoal TPU 95A · 84×64×2.0 mm Flat Seal", explode: [0, 2.4, 11.2],
    purpose: "Waterproofs the mating seam between the angled PLA-CF camera shroud (P4), P6 carrier, and ivory dry camera pod (P1A)."
  },
  {
    id: "P12", name: "AM312 Fresnel Collar & Bottom Drip Grommet", category: "TPU",
    spec: "Charcoal TPU 95A · Dual IP65 Seals", explode: [0, -8.2, -3.8],
    purpose: "Seals around the exposed AM312 PIR Fresnel dome and strain-relieves bottom-entry cables with a drip loop."
  },
  {
    id: "P13", name: "12-Flute Anti-Slip Bird Perch Grip Sleeve", category: "TPU",
    spec: "Terracotta Orange TPU 95A · Ø16.5 mm · 12 Flutes", explode: [0, -5.4, 19.2],
    purpose: "Textured Ø16.5 mm ergonomic grip sleeve sliding over the P8 hex spine — gives small songbirds secure claw traction in wet weather."
  },
  {
    id: "P14A", name: "Base-to-Rear-Box Horizontal Seal Gasket", category: "TPU",
    spec: "Charcoal TPU 95A · Horizontal Perimeter Seal", explode: [0, -1.8, -3.8],
    purpose: "Waterproofs the modular split between P1C rear electronics box and P1B lower pedestal."
  },
  {
    id: "P14B", name: "Wire Conduit Compression O-Ring Seal", category: "TPU",
    spec: "Charcoal TPU 95A · Ø18.9 / 12.2 mm Collar", explode: [0, 2.4, -1.2],
    purpose: "Seals the enclosed teardrop Ø12 mm wire conduit crossing from P1A's dry camera pod into P1C's rear electronics bay."
  },
  // --- Acrylic Optics ---
  {
    id: "OPT1", name: "Clear Cast Acrylic Camera Optical Window", category: "Acrylic",
    spec: "55 × 40 × 2.0 mm Clear Cast PMMA", explode: [0, 2.4, 17.2],
    purpose: "Shields the refocused OV2640 lens from rain streaks and pecking with >92% light transmission; bedded in neutral-cure GE Silicone II."
  },
  {
    id: "OPT2", name: "VL53L1X Thin ToF Optical Cover Window", category: "Acrylic",
    spec: "12 × 8 × 0.5 mm 940 nm Clear Cover", explode: [0, 1.4, 17.2],
    purpose: "Ultra-thin 940 nm-transparent cover glass protecting the laser Time-of-Flight sensor behind a black TX/RX crosstalk baffle."
  },
  {
    id: "OPT3", name: "Top-Loading Side Acrylic Seed Windows (×2)", category: "Acrylic",
    spec: "2× 25 × 86 × 2.0 mm Clear Cast PMMA Strips", explode: [5.4, 2.4, 2.4],
    purpose: "Drop cleanly into P1A's captive side window tracks behind 45° diamond cutouts so you can check sunflower seed level at a glance with zero glue."
  },
  // --- Electronics ---
  {
    id: "U1", name: "Seeed Studio XIAO ESP32-S3 Sense + OV2640", category: "Electronics",
    spec: "ESP32-S3R8 · 8 MB PSRAM · Refocused @ 220 mm", explode: [0, 2.4, 9.0],
    purpose: "Main Wi-Fi/BLE brain and 1024×768 camera (manually refocused to 220 mm); uses SCCB software standby in deep sleep and dual-slot OTA."
  },
  {
    id: "U2", name: "VL53L1X Time-of-Flight Distance Sensor", category: "Electronics",
    spec: "940 nm Laser · 4×4 Narrow Perch ROI", explode: [1.6, 1.4, 9.8],
    purpose: "Verifies a bird is strictly on the perch (120–320 mm) before turning on Wi-Fi, rejecting swaying branches and rain."
  },
  {
    id: "U3", name: "AM312 Mini PIR Motion Sensor", category: "Electronics",
    spec: "15 µA Quiescent · EXT1 Hardware Wake", explode: [-1.6, 1.4, 9.8],
    purpose: "Ultra-low-power passive infrared wake trigger that snaps the ESP32-S3 out of deep sleep the instant a warm bird lands."
  },
  {
    id: "U4", name: "Adafruit BQ24074 Solar Li-Ion Charger", category: "Electronics",
    spec: "4.4V MPPT-like Reg · <50 µA Iq · NTC", explode: [0, 3.8, -11.5],
    purpose: "Efficiently harvests 6V solar power with dynamic power path and 10 kΩ NTC cold-temperature cutoff (< 2°C)."
  },
  {
    id: "U5/U6", name: "XC6220 3.3V Low-Iq LDO + TPS22860 Switch", category: "Electronics",
    spec: "8 µA LDO + 10 nA High-Side Load Switch", explode: [2.5, 3.8, -11.5],
    purpose: "Cuts 100% of power to the ToF sensor, I2C pull-ups, and VBAT divider during deep sleep."
  },
  {
    id: "B1", name: "Dual Protected 18650 Battery Pack + NTC", category: "Electronics",
    spec: "2× 3500 mAh Parallel (7,000 mAh / 25.9 Wh)", explode: [0, 0.2, -11.5],
    purpose: "Provides ~118 days of zero-sun autonomy; Kapton-taped 10 kΩ NTC prevents cold-weather lithium plating."
  },
  {
    id: "PV1", name: "6V 5W Monocrystalline ETFE Solar Panel", category: "Electronics",
    spec: "165 × 135 × 3 mm · IP65 Waterproof", explode: [0, 19.6, 0],
    purpose: "Delivers >17× daily winter energy surplus; elevated 12 mm on vented PLA-CF rails so summer heat never warps the white PLA roof."
  },
  {
    id: "SW1", name: "Glass Magnetic Reed Switch", category: "Electronics",
    spec: "2 × 14 mm NO · EXT0 Deep-Sleep Wake", explode: [3.4, 5.4, -15.6],
    purpose: "Mounted inside the rear door's sealed blind pocket — hold a magnet outside for 3 s to trigger BLE/SoftAP setup with zero enclosure holes."
  },
  {
    id: "ANT1", name: "2.4 GHz u.FL (IPEX) Wi-Fi Dipole Antenna", category: "Electronics",
    spec: "Adhesive Dipole on Matte White PLA Sidewall", explode: [-6.0, 2.4, -4.8],
    purpose: "Mounted on Matte White PLA inner sidewall (away from RF-attenuating PLA-CF) for +8 to +12 dB stronger yard Wi-Fi range."
  },
  {
    id: "MSH1", name: "316 Stainless 100-Mesh Vent Screen", category: "Electronics",
    spec: "Ø16 mm Insect & Pressure Breather", explode: [2.4, -8.0, -3.8],
    purpose: "Covers the downward labyrinth breather port to equalize barometric pressure without sucking rain past gaskets or letting wasps in."
  },
  // --- Fasteners ---
  {
    id: "SCR1", name: "M3 316 Stainless Socket Cap Screws (×30)", category: "Fasteners",
    spec: "Marine-Grade A4 Stainless · Hex Socket Cap", explode: [0, 0, 0], isFastenerGroup: true,
    purpose: "Corrosion-proof mechanical clamping across all modular splits, optical hood, perch, solar rails, pole bracket, and rear door."
  },
  {
    id: "INS1", name: "M3 × 5.7 mm Knurled Brass Heat-Set Inserts (×30)", category: "Fasteners",
    spec: "OD 4.6 mm Seated in ≥11.5 mm Solid Bosses", explode: [0, 0, 0], isInsertGroup: true,
    purpose: "Heat-set into reinforced corner bosses (≥3.5 mm radial plastic wall all around) for durable, repeatable metal-to-metal screw threads."
  }
];

const DIMENSION_CALLOUTS = [
  { text: "W = 144 mm", pos: [0, 12.2, 8.2] },
  { text: "H = 164 mm", pos: [9.8, 1.5, 0] },
  { text: "D = 130 mm", pos: [9.2, -7.8, 0] },
  { text: "18° Portrait Pitch", pos: [-5.8, 3.0, 9.6] },
  { text: "220 mm Focal Zone", pos: [0, -1.6, 12.6] },
  { text: "38° Gravity Ramp", pos: [-8.6, -5.6, 3.0] },
  { text: "12 mm Solar Air Gap", pos: [8.4, 12.4, 1.2] },
  { text: "6 mm Thermal Barrier", pos: [-8.6, 4.5, -1.3] }
];

// ============================================================================
// PROCEDURAL BAMBU LAB P2S 3D-PRINTED LAYER-LINE & CARBON-FIBER TEXTURES
// ============================================================================
function makePrintedTextures(baseHex, isCarbon = false) {
  const canvas = document.createElement("canvas");
  canvas.width = 256;
  canvas.height = 256;
  const ctx = canvas.getContext("2d");

  const bumpCanvas = document.createElement("canvas");
  bumpCanvas.width = 256;
  bumpCanvas.height = 256;
  const bCtx = bumpCanvas.getContext("2d");

  ctx.fillStyle = baseHex;
  ctx.fillRect(0, 0, 256, 256);
  bCtx.fillStyle = "#808080";
  bCtx.fillRect(0, 0, 256, 256);

  // Horizontal 0.20 mm FDM layer ridges
  for (let y = 0; y < 256; y += 3) {
    const shade = isCarbon ? (y % 6 === 0 ? "rgba(255,255,255,0.04)" : "rgba(0,0,0,0.09)") : (y % 6 === 0 ? "rgba(255,255,255,0.05)" : "rgba(110,95,70,0.055)");
    ctx.fillStyle = shade;
    ctx.fillRect(0, y, 256, 1);

    bCtx.fillStyle = "#a8a8a8";
    bCtx.fillRect(0, y, 256, 1);
    bCtx.fillStyle = "#525252";
    bCtx.fillRect(0, y + 1, 256, 1);
  }

  // Carbon-fiber micro-flecks for PLA-CF
  if (isCarbon) {
    for (let i = 0; i < 650; i++) {
      const rx = (i * 73) % 256;
      const ry = (i * 41) % 256;
      ctx.fillStyle = i % 3 === 0 ? "rgba(185,195,205,0.12)" : "rgba(10,12,14,0.22)";
      ctx.fillRect(rx, ry, 2, 1);
      bCtx.fillStyle = i % 2 === 0 ? "#9c9c9c" : "#646464";
      bCtx.fillRect(rx, ry, 2, 1);
    }
  }

  const map = new THREE.CanvasTexture(canvas);
  map.wrapS = THREE.RepeatWrapping;
  map.wrapT = THREE.RepeatWrapping;
  map.repeat.set(3, 3);

  const bump = new THREE.CanvasTexture(bumpCanvas);
  bump.wrapS = THREE.RepeatWrapping;
  bump.wrapT = THREE.RepeatWrapping;
  bump.repeat.set(3, 3);
  return { map, bump };
}

// ============================================================================
// TRUE-TO-SCAD ROUNDED & EXTRUDED GEOMETRY BUILDERS
// ============================================================================
function makeRoundedShape(w, h, r) {
  const hw = w / 2, hh = h / 2, rad = Math.min(r, hw, hh);
  const s = new THREE.Shape();
  s.moveTo(-hw + rad, -hh);
  s.lineTo(hw - rad, -hh);
  s.quadraticCurveTo(hw, -hh, hw, -hh + rad);
  s.lineTo(hw, hh - rad);
  s.quadraticCurveTo(hw, hh, hw - rad, hh);
  s.lineTo(-hw + rad, hh);
  s.quadraticCurveTo(-hw, hh, -hw, hh - rad);
  s.lineTo(-hw, -hh + rad);
  s.quadraticCurveTo(-hw, -hh, -hw + rad, -hh);
  return s;
}

function makeHalfRoundedShape(w, d, r, frontRound = true) {
  const hw = w / 2, hd = d / 2, rf = frontRound ? r : 0.12, rb = frontRound ? 0.12 : r;
  const s = new THREE.Shape();
  // +Y in 2D shape becomes -Z after rotateX(-PI/2), so +Y = rear (-Z), -Y = front (+Z)
  s.moveTo(-hw + rf, -hd);
  s.lineTo(hw - rf, -hd);
  s.quadraticCurveTo(hw, -hd, hw, -hd + rf);
  s.lineTo(hw, hd - rb);
  s.quadraticCurveTo(hw, hd, hw - rb, hd);
  s.lineTo(-hw + rb, hd);
  s.quadraticCurveTo(-hw, hd, -hw, hd - rb);
  s.lineTo(-hw, -hd + rf);
  s.quadraticCurveTo(-hw, -hd, -hw + rf, -hd);
  return s;
}

function makeExtrudedShell(w, d, height, wall, r, mode = "full", mat) {
  const outer = mode === "full" ? makeRoundedShape(w, d, r) : makeHalfRoundedShape(w, d, r, mode === "front");
  if (wall > 0) {
    const inner = mode === "full"
      ? makeRoundedShape(w - 2 * wall, d - 2 * wall, Math.max(0.1, r - wall))
      : makeHalfRoundedShape(w - 2 * wall, d - 2 * wall, Math.max(0.1, r - wall), mode === "front");
    outer.holes.push(inner);
  }
  const geom = new THREE.ExtrudeGeometry(outer, {
    depth: height,
    bevelEnabled: true,
    bevelThickness: 0.08,
    bevelSize: 0.08,
    bevelSegments: 2,
    curveSegments: 16
  });
  geom.rotateX(-Math.PI / 2);
  geom.translate(0, -height / 2, 0);
  return new THREE.Mesh(geom, mat);
}

function makeDovetailRail(length, mat) {
  const s = new THREE.Shape();
  s.moveTo(-0.5, 0);
  s.lineTo(0.5, 0);
  s.lineTo(0.8, 0.6);
  s.lineTo(-0.8, 0.6);
  s.closePath();
  const g = new THREE.ExtrudeGeometry(s, { depth: length, bevelEnabled: true, bevelThickness: 0.04, bevelSize: 0.04, bevelSegments: 1 });
  g.translate(0, 0, -length / 2);
  return new THREE.Mesh(g, mat);
}

function makeFrameBox(outerW, outerH, innerW, innerH, depth, mat, r = 0.25) {
  const outer = makeRoundedShape(outerW, outerH, r);
  const hole = makeRoundedShape(innerW, innerH, Math.max(0.1, r * 0.5));
  outer.holes.push(hole);
  const g = new THREE.ExtrudeGeometry(outer, {
    depth,
    bevelEnabled: true,
    bevelThickness: 0.05,
    bevelSize: 0.05,
    bevelSegments: 2,
    curveSegments: 12
  });
  g.translate(0, 0, -depth / 2);
  return new THREE.Mesh(g, mat);
}

function makeDiamondWindowWall(width, height, thickness, mat) {
  const outer = new THREE.Shape();
  outer.moveTo(-width / 2, -height / 2);
  outer.lineTo(width / 2, -height / 2);
  outer.lineTo(width / 2, height / 2);
  outer.lineTo(-width / 2, height / 2);
  outer.closePath();
  // Exact 45-deg diamond viewing cutout from feeder_parametric.scad line 342
  const hole = new THREE.Path();
  hole.moveTo(0, -3.5);
  hole.lineTo(0.95, -2.6);
  hole.lineTo(0.95, 2.6);
  hole.lineTo(0, 3.5);
  hole.lineTo(-0.95, 2.6);
  hole.lineTo(-0.95, -2.6);
  hole.closePath();
  outer.holes.push(hole);
  const g = new THREE.ExtrudeGeometry(outer, { depth: thickness, bevelEnabled: true, bevelThickness: 0.04, bevelSize: 0.04, bevelSegments: 1 });
  g.translate(0, 0, -thickness / 2);
  return new THREE.Mesh(g, mat);
}

function makeM3Screw(mat, len = 1.4, axis = "z", dir = 1) {
  const g = new THREE.Group();
  const shaft = new THREE.Mesh(new THREE.CylinderGeometry(0.15, 0.15, len, 12), mat);
  const head = new THREE.Mesh(new THREE.CylinderGeometry(0.28, 0.28, 0.3, 14), mat);
  head.position.y = len / 2 + 0.15;
  const socket = new THREE.Mesh(new THREE.CylinderGeometry(0.13, 0.13, 0.08, 6), new THREE.MeshStandardMaterial({ color: 0x222629, roughness: 0.8 }));
  socket.position.y = len / 2 + 0.28;
  g.add(shaft, head, socket);
  if (axis === "z") g.rotation.x = dir > 0 ? Math.PI / 2 : -Math.PI / 2;
  else if (axis === "y") g.rotation.x = dir > 0 ? 0 : Math.PI;
  else if (axis === "x") g.rotation.z = dir > 0 ? -Math.PI / 2 : Math.PI / 2;
  return g;
}

function makeBrassInsert(mat, axis = "z") {
  const m = new THREE.Mesh(new THREE.CylinderGeometry(0.23, 0.22, 0.57, 14), mat);
  if (axis === "z") m.rotation.x = Math.PI / 2;
  else if (axis === "x") m.rotation.z = Math.PI / 2;
  return m;
}

export class AvianLens3DViewer {
  constructor(mountEl, opts = {}) {
    this.mountEl = mountEl;
    this.running = false;
    this.rafId = null;
    this.explodeTarget = 0;
    this.explodeCurrent = 0;
    this.autoSpin = false;
    this.xray = false;
    this.blueprintMode = Boolean(opts.initialBlueprint);
    this.cutawayMode = false;
    this.showBird = true;
    this.showPins = true;
    this.activeCategory = "All";
    this.selectedId = "BIRD1";
    this.partEntries = [];
    this.fastenerChildren = [];
    this.explosionLines = [];
    this.dimEls = [];
    this.edgeLines = [];

    this._initScene();
    this._buildAssembly();
    this._buildDimensionCallouts();
    this._buildUI();
    this._bindEvents();
    this._applyRenderMode();
  }

  _initScene() {
    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color("#101D1A");

    this.camera = new THREE.PerspectiveCamera(38, 1, 0.5, 400);
    this.camera.position.set(25, 14, 32);

    this.renderer = new THREE.WebGLRenderer({ antialias: true, alpha: false });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.12;

    this.canvasWrap = this.mountEl.querySelector("#cad-canvas-wrap");
    this.canvasWrap.appendChild(this.renderer.domElement);
    this.pinLayer = this.mountEl.querySelector("#cad-pin-layer");

    this.controls = new OrbitControls(this.camera, this.renderer.domElement);
    this.controls.enableDamping = true;
    this.controls.dampingFactor = 0.06;
    this.controls.target.set(0, 1.0, 1.5);
    this.controls.minDistance = 12;
    this.controls.maxDistance = 88;

    // Studio 3-Point Lighting
    this.hemiLight = new THREE.HemisphereLight(0xf6f3ea, 0x1b332e, 1.15);
    this.scene.add(this.hemiLight);

    const key = new THREE.DirectionalLight(0xfff7ea, 1.65);
    key.position.set(24, 34, 28);
    key.castShadow = true;
    key.shadow.mapSize.set(1024, 1024);
    this.scene.add(key);

    const rim = new THREE.DirectionalLight(0x7cc8b4, 0.85);
    rim.position.set(-24, 14, -22);
    this.scene.add(rim);

    // Dual Reference Grids (Studio dark pine + Blueprint drafting grid)
    this.studioGrid = new THREE.GridHelper(64, 32, 0x2a4a42, 0x1a322c);
    this.studioGrid.position.y = -9.6;
    this.scene.add(this.studioGrid);

    this.blueprintGrid = new THREE.GridHelper(64, 64, 0x2c7be5, 0x14385c);
    this.blueprintGrid.position.y = -9.58;
    this.blueprintGrid.visible = false;
    this.scene.add(this.blueprintGrid);

    this.root = new THREE.Group();
    this.root.position.y = -1.2;
    this.scene.add(this.root);

    this.raycaster = new THREE.Raycaster();
    this.pointer = new THREE.Vector2();
  }

  _materials() {
    const plaTex = makePrintedTextures("#ECE7DA", false);
    const cfTex = makePrintedTextures("#24292E", true);
    const tpuOrangeTex = makePrintedTextures("#D95636", false);
    const tpuDarkTex = makePrintedTextures("#383D43", false);

    return {
      pla: new THREE.MeshStandardMaterial({
        map: plaTex.map, bumpMap: plaTex.bump, bumpScale: 0.045,
        roughness: 0.64, metalness: 0.04
      }),
      placf: new THREE.MeshStandardMaterial({
        map: cfTex.map, bumpMap: cfTex.bump, bumpScale: 0.055,
        roughness: 0.56, metalness: 0.22
      }),
      tpuDark: new THREE.MeshStandardMaterial({
        map: tpuDarkTex.map, bumpMap: tpuDarkTex.bump, bumpScale: 0.03,
        roughness: 0.82, metalness: 0.02
      }),
      tpuOrange: new THREE.MeshStandardMaterial({
        map: tpuOrangeTex.map, bumpMap: tpuOrangeTex.bump, bumpScale: 0.035,
        roughness: 0.72, metalness: 0.04
      }),
      acrylic: new THREE.MeshPhysicalMaterial({
        color: 0xdcf4ff, roughness: 0.08, metalness: 0.0, transmission: 0.68,
        transparent: true, opacity: 0.44, ior: 1.49
      }),
      pcbGreen: new THREE.MeshStandardMaterial({ color: 0x1b6e44, roughness: 0.42, metalness: 0.18 }),
      pcbBlack: new THREE.MeshStandardMaterial({ color: 0x161a1d, roughness: 0.38, metalness: 0.22 }),
      pcbBlue: new THREE.MeshStandardMaterial({ color: 0x1b4b7a, roughness: 0.4, metalness: 0.18 }),
      solar: new THREE.MeshStandardMaterial({ color: 0x111822, roughness: 0.2, metalness: 0.48 }),
      cell: new THREE.MeshStandardMaterial({ color: 0x4ca683, roughness: 0.34, metalness: 0.22 }),
      steel: new THREE.MeshStandardMaterial({ color: 0xd4dbe0, roughness: 0.22, metalness: 0.9 }),
      brass: new THREE.MeshStandardMaterial({ color: 0xd9a83c, roughness: 0.28, metalness: 0.86 }),
      glass: new THREE.MeshStandardMaterial({ color: 0xcbefff, roughness: 0.15, transparent: true, opacity: 0.65 }),
      seed: new THREE.MeshStandardMaterial({ color: 0x6f593b, roughness: 0.92 }),
      pirWhite: new THREE.MeshStandardMaterial({ color: 0xf4f2eb, roughness: 0.48 }),
      crimson: new THREE.MeshStandardMaterial({ color: 0xc92a2a, roughness: 0.62, metalness: 0.04 }),
      darkCrimson: new THREE.MeshStandardMaterial({ color: 0x9b1d1d, roughness: 0.68, metalness: 0.04 }),
      jetBlack: new THREE.MeshStandardMaterial({ color: 0x141618, roughness: 0.4, metalness: 0.08 }),
      beakCoral: new THREE.MeshStandardMaterial({ color: 0xf06529, roughness: 0.35, metalness: 0.05 }),
      legBrown: new THREE.MeshStandardMaterial({ color: 0x4e3829, roughness: 0.8 })
    };
  }

  _registerPart(id, group, basePos) {
    const meta = PARTS_META.find((p) => p.id === id);
    if (!meta) return;
    group.position.set(basePos[0], basePos[1], basePos[2]);

    const meshes = [];
    const partEdges = [];
    const bpMat = new THREE.MeshStandardMaterial({
      color: id === "BIRD1" ? 0xff7b5c : 0x103152,
      roughness: 0.75,
      metalness: 0.05,
      transparent: true,
      opacity: id === "BIRD1" ? 0.92 : 0.72,
      polygonOffset: true,
      polygonOffsetFactor: 1,
      polygonOffsetUnits: 1
    });

    const edgeColor = id === "BIRD1" ? 0xffb199 : (meta.category === "TPU" ? 0xff9f68 : (meta.category === "Electronics" ? 0x7ee0b5 : 0x7dd3fc));
    const edgeMat = new THREE.LineBasicMaterial({ color: edgeColor, transparent: true, opacity: 0.88 });

    group.traverse((obj) => {
      if (obj.isMesh) {
        obj.userData.partId = id;
        obj.castShadow = true;
        obj.receiveShadow = true;
        obj.material = obj.material.clone();
        obj.userData.studioMaterial = obj.material;
        obj.userData.blueprintMaterial = bpMat.clone();
        obj.userData.origOpacity = obj.material.opacity;
        obj.userData.origTransparent = obj.material.transparent;
        meshes.push(obj);

        // Add crisp CAD EdgesGeometry outline for Blueprint Assembly Drawing mode!
        if (!meta.isFastenerGroup && !meta.isInsertGroup) {
          const edgesGeo = new THREE.EdgesGeometry(obj.geometry, 26);
          const line = new THREE.LineSegments(edgesGeo, edgeMat.clone());
          line.visible = false;
          obj.add(line);
          partEdges.push(line);
          this.edgeLines.push(line);
        }
      }
    });
    this.root.add(group);

    // Dashed Assembly Explosion Leader Line (visible in Blueprint or when exploded!)
    let leaderLine = null;
    const expVec = new THREE.Vector3(...meta.explode);
    if (!meta.isFastenerGroup && !meta.isInsertGroup && expVec.lengthSq() > 0.25) {
      const pts = [new THREE.Vector3(...basePos), new THREE.Vector3(...basePos).add(expVec)];
      const lg = new THREE.BufferGeometry().setFromPoints(pts);
      const lm = new THREE.LineDashedMaterial({ color: 0x67c6ff, dashSize: 0.45, gapSize: 0.3, transparent: true, opacity: 0.55 });
      leaderLine = new THREE.Line(lg, lm);
      leaderLine.computeLineDistances();
      leaderLine.visible = false;
      this.root.add(leaderLine);
      this.explosionLines.push({ line: leaderLine, basePos: pts[0], explodeVec: expVec });
    }

    // Floating 3D Pin Label
    const pinEl = document.createElement("button");
    pinEl.className = "cad-pin";
    pinEl.textContent = id;
    pinEl.title = `${id}: ${meta.name}`;
    pinEl.style.setProperty("--pin-color", CATEGORY_COLORS[meta.category] || "#fff");
    pinEl.addEventListener("click", (e) => {
      e.stopPropagation();
      this.selectPart(id);
    });
    this.pinLayer.appendChild(pinEl);

    this.partEntries.push({
      meta,
      group,
      basePos: new THREE.Vector3(...basePos),
      explodeVec: expVec,
      meshes,
      partEdges,
      pinEl,
      leaderLine
    });
  }

  _buildBirdNode(m) {
    const bird = new THREE.Group();
    const body = new THREE.Mesh(new THREE.SphereGeometry(1.55, 22, 18), m.crimson);
    body.scale.set(0.84, 0.92, 1.32);
    body.rotation.x = -0.32;
    body.position.set(0, 0.2, 0);

    const head = new THREE.Mesh(new THREE.SphereGeometry(1.02, 20, 16), m.crimson);
    head.position.set(0, 1.65, -0.85);

    const crest = new THREE.Mesh(new THREE.ConeGeometry(0.56, 1.28, 16), m.crimson);
    crest.rotation.x = 0.44;
    crest.position.set(0, 2.75, -0.52);

    const mask = new THREE.Mesh(new THREE.SphereGeometry(0.64, 16, 14), m.jetBlack);
    mask.scale.set(0.95, 0.85, 0.72);
    mask.position.set(0, 1.48, -1.48);

    const beak = new THREE.Mesh(new THREE.ConeGeometry(0.38, 0.96, 14), m.beakCoral);
    beak.rotation.x = -Math.PI / 2 + 0.08;
    beak.position.set(0, 1.55, -2.18);

    bird.add(body, head, crest, mask, beak);
    for (const sx of [-1, 1]) {
      const eye = new THREE.Mesh(new THREE.SphereGeometry(0.14, 12, 10), m.jetBlack);
      eye.position.set(sx * 0.68, 1.82, -1.46);
      const wing = new THREE.Mesh(new THREE.SphereGeometry(1.15, 18, 14), m.darkCrimson);
      wing.scale.set(0.36, 0.72, 1.45);
      wing.rotation.set(-0.36, sx * 0.12, sx * -0.14);
      wing.position.set(sx * 1.18, 0.15, 0.35);
      const leg = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.09, 1.2, 10), m.legBrown);
      leg.position.set(sx * 0.52, -1.1, -0.05);
      const claw = new THREE.Mesh(new THREE.TorusGeometry(0.24, 0.075, 8, 16), m.legBrown);
      claw.position.set(sx * 0.52, -1.68, -0.05);
      bird.add(eye, wing, leg, claw);
    }
    const tail = new THREE.Mesh(new THREE.BoxGeometry(0.95, 0.16, 3.35), m.darkCrimson);
    tail.rotation.x = -0.55;
    tail.position.set(0, -1.05, 2.35);
    bird.add(tail);
    this.birdHead = head;
    return bird;
  }

  _buildAssembly() {
    const m = this._materials();

    // --- BIRD1: 3D Perched Northern Cardinal ---
    this._registerPart("BIRD1", this._buildBirdNode(m), [0, -3.55, 15.2]);

    // --- P1A: Rounded Front Hopper (14.4W x 12.2H x 7.8D, R=1.0) + Stepped Camera Pod + Diamond Windows + Dovetail Rails ---
    {
      const g = new THREE.Group();
      const shell = makeExtrudedShell(14.4, 7.8, 12.2, 0.28, 1.0, "front", m.pla);
      g.add(shell);

      // Front camera bulkhead with 54x40 opening
      const frontBulk = makeFrameBox(14.0, 12.2, 5.4, 4.0, 0.52, m.pla, 0.35);
      frontBulk.position.set(0, 0, 3.62);
      g.add(frontBulk);

      // 45° diamond side viewing windows on left & right walls
      for (const sx of [-1, 1]) {
        const winWall = makeDiamondWindowWall(7.0, 11.6, 0.34, m.pla);
        winWall.rotation.y = Math.PI / 2;
        winWall.position.set(sx * 7.02, 0, -0.1);
        g.add(winWall);

        // Proud trapezoidal upward dovetail roof rail
        const rail = makeDovetailRail(6.5, m.pla);
        rail.position.set(sx * 5.7, 6.1, 0.0);
        g.add(rail);

        // Rear mid-join corner pilasters
        const pilaster = new THREE.Mesh(new THREE.BoxGeometry(1.2, 12.0, 1.25), m.pla);
        pilaster.position.set(sx * 6.2, 0, -3.2);
        g.add(pilaster);
      }

      // Stepped Dry Camera Pod (84x64 front flange -> 61.2 mm narrow rear housing + 45° top deflector + 45° bottom keel)
      const podFlange = new THREE.Mesh(new THREE.BoxGeometry(8.4, 6.4, 1.05), m.pla);
      podFlange.position.set(0, -0.9, 3.15);
      const podBody = new THREE.Mesh(new THREE.BoxGeometry(6.12, 4.8, 3.8), m.pla);
      podBody.position.set(0, -0.9, 1.75);
      const deflector = new THREE.Mesh(new THREE.BoxGeometry(6.12, 0.45, 4.5), m.pla);
      deflector.rotation.x = Math.PI / 4;
      deflector.position.set(0, 2.75, 1.85);
      const keel = new THREE.Mesh(new THREE.BoxGeometry(6.12, 0.45, 4.1), m.pla);
      keel.rotation.x = -Math.PI / 4;
      keel.position.set(0, -4.2, 1.9);

      // Pentagonal teardrop wire conduit + 45° corbel support brackets
      const conduit = new THREE.Mesh(new THREE.CylinderGeometry(0.92, 0.92, 4.3, 6), m.pla);
      conduit.rotation.x = Math.PI / 2;
      conduit.position.set(0, 0.9, -1.85);
      const corbel = new THREE.Mesh(new THREE.BoxGeometry(1.8, 1.6, 4.0), m.pla);
      corbel.position.set(0, -0.35, -1.85);

      // Simulated birdseed fill cleanly behind stepped pod
      const seedFill = new THREE.Mesh(new THREE.BoxGeometry(12.6, 5.4, 3.0), m.seed);
      seedFill.position.set(0, -3.1, -1.9);

      g.add(podFlange, podBody, deflector, keel, conduit, corbel, seedFill);
      this._registerPart("P1A", g, [0, 3.3, 2.6]);
    }

    // --- P1C: Half-Rounded Seamless Rear Electronics Box + 6 mm Thermal Shadow Air Gap ---
    {
      const g = new THREE.Group();
      const shell = makeExtrudedShell(14.4, 5.2, 12.2, 0.3, 1.0, "rear", m.pla);
      const airGapWall = new THREE.Mesh(new THREE.BoxGeometry(13.6, 12.0, 0.6), m.pla);
      airGapWall.position.set(0, 0, 2.1);
      const topCap = new THREE.Mesh(new THREE.BoxGeometry(13.8, 0.52, 4.8), m.pla);
      topCap.position.set(0, 5.85, 0);
      const rearFrame = makeFrameBox(14.2, 12.2, 11.0, 10.2, 0.56, m.pla, 0.8);
      rearFrame.position.set(0, 0, -2.35);
      g.add(shell, airGapWall, topCap, rearFrame);
      for (const sx of [-1, 1]) {
        const rail = makeDovetailRail(4.0, m.pla);
        rail.position.set(sx * 5.7, 6.1, 0.2);
        g.add(rail);
      }
      this._registerPart("P1C", g, [0, 3.3, -3.9]);
    }

    // --- P1B: Rounded Lower Base Pedestal (14.4W x 4.2H x 13.0D) + 38° Ramp + Arched 76x23 mm Mouth ---
    {
      const g = new THREE.Group();
      const baseShell = makeExtrudedShell(14.4, 13.0, 4.2, 0.45, 1.0, "full", m.pla);
      const baseFloor = new THREE.Mesh(new THREE.BoxGeometry(13.6, 0.55, 12.2), m.pla);
      baseFloor.position.y = -1.82;
      const ramp = new THREE.Mesh(new THREE.BoxGeometry(11.6, 0.48, 7.8), m.pla);
      ramp.rotation.x = 0.66; // 38° gravity chute
      ramp.position.set(0, 0.15, 2.35);
      const midDivider = new THREE.Mesh(new THREE.BoxGeometry(13.0, 3.9, 0.6), m.pla);
      midDivider.position.set(0, 0, -1.3);
      // Front face with arched 76x23 mm seed dispensing mouth
      const mouthFrame = makeFrameBox(13.6, 4.1, 7.6, 2.3, 0.55, m.pla, 0.35);
      mouthFrame.position.set(0, 0.1, 6.2);
      g.add(baseShell, baseFloor, ramp, midDivider, mouthFrame);
      // Twin front dovetail tray lock bosses
      for (const sx of [-1, 1]) {
        const lock = makeDovetailRail(2.2, m.pla);
        lock.rotation.x = Math.PI / 2;
        lock.position.set(sx * 5.8, -0.4, 6.65);
        g.add(lock);
      }
      this._registerPart("P1B", g, [0, -5.0, 0]);
    }

    // --- P1D: Quick-Detach Rounded Washable Seed Tray + 78 mm Open Rear U-Notch + 10 Weep Slots ---
    {
      const g = new THREE.Group();
      const outer = makeRoundedShape(13.6, 7.6, 1.0);
      const inner = makeRoundedShape(12.0, 6.0, 0.65);
      outer.holes.push(inner);
      const rimGeo = new THREE.ExtrudeGeometry(outer, { depth: 3.4, bevelEnabled: true, bevelThickness: 0.08, bevelSize: 0.08, bevelSegments: 2 });
      rimGeo.rotateX(-Math.PI / 2);
      rimGeo.translate(0, -1.7, 0);
      const rim = new THREE.Mesh(rimGeo, m.pla);
      g.add(rim);

      // Slotted drainage floor bars (10 storm weep slots)
      for (let x = -4.6; x <= 4.65; x += 0.92) {
        const slat = new THREE.Mesh(new THREE.BoxGeometry(0.52, 0.45, 6.4), m.pla);
        slat.position.set(x, -1.42, 0);
        g.add(slat);
      }
      // Corner perch bosses (front) & rear lock bosses flanking the 78 mm open rear U-notch
      for (const sx of [-1, 1]) {
        const fBoss = new THREE.Mesh(new THREE.BoxGeometry(1.6, 3.0, 1.4), m.pla);
        fBoss.position.set(sx * 5.6, -0.1, 2.9);
        const rBoss = new THREE.Mesh(new THREE.BoxGeometry(1.6, 3.0, 1.2), m.pla);
        rBoss.position.set(sx * 4.8, -0.1, -3.2);
        g.add(fBoss, rBoss);
      }
      this._registerPart("P1D", g, [0, -5.5, 10.2]);
    }

    // --- P2: Slim-Eave Sliding Rain Roof (17.6W x 20.4D) + Pitched Watershed Crown ---
    {
      const g = new THREE.Group();
      const eaveShape = makeRoundedShape(17.6, 20.4, 1.0);
      const eaveGeo = new THREE.ExtrudeGeometry(eaveShape, { depth: 0.45, bevelEnabled: true, bevelThickness: 0.08, bevelSize: 0.08, bevelSegments: 2 });
      eaveGeo.rotateX(-Math.PI / 2);
      const eave = new THREE.Mesh(eaveGeo, m.pla);

      const crownShape = makeRoundedShape(14.6, 15.8, 0.8);
      const coffer = makeRoundedShape(10.2, 11.4, 0.5);
      crownShape.holes.push(coffer);
      const crownGeo = new THREE.ExtrudeGeometry(crownShape, { depth: 0.85, bevelEnabled: true, bevelThickness: 0.08, bevelSize: 0.08, bevelSegments: 2 });
      crownGeo.rotateX(-Math.PI / 2);
      const crown = new THREE.Mesh(crownGeo, m.pla);
      crown.rotation.x = 0.05;
      crown.position.set(0, 0.42, -0.3);
      g.add(eave, crown);
      this._registerPart("P2", g, [0, 10.1, 1.1]);
    }

    // --- P3: Rounded Rear Weatherproof Service Door ---
    {
      const g = new THREE.Group();
      const doorShape = makeRoundedShape(13.6, 10.8, 0.8);
      const doorGeo = new THREE.ExtrudeGeometry(doorShape, { depth: 0.52, bevelEnabled: true, bevelThickness: 0.07, bevelSize: 0.07, bevelSegments: 2 });
      doorGeo.translate(0, 0, -0.26);
      const door = new THREE.Mesh(doorGeo, m.pla);
      const bead = makeFrameBox(11.0, 9.2, 10.3, 8.5, 0.22, m.pla, 0.45);
      bead.position.z = 0.32;
      // Magnet pairing target circle emblem
      const magRing = new THREE.Mesh(new THREE.TorusGeometry(0.65, 0.08, 8, 20), m.tpuOrange);
      magRing.position.set(4.1, 3.0, -0.32);
      g.add(door, bead, magRing);
      this._registerPart("P3", g, [0, 3.3, -7.0]);
    }

    // --- P4: 18° Camera Shroud & Glare Hood (PLA-CF) ---
    {
      const g = new THREE.Group();
      const flange = makeFrameBox(8.4, 6.4, 5.4, 4.0, 0.7, m.placf, 0.4);
      const hood = makeFrameBox(6.8, 5.0, 5.2, 3.6, 3.4, m.placf, 0.35);
      hood.rotation.x = 0.314; // exact 18 deg
      hood.position.set(0, -0.2, 1.7);
      const baffle = new THREE.Mesh(new THREE.BoxGeometry(5.2, 0.35, 2.2), m.placf);
      baffle.rotation.x = 0.314;
      baffle.position.set(0, -0.9, 1.4);
      g.add(flange, hood, baffle);
      this._registerPart("P4", g, [0, 2.4, 7.0]);
    }

    // --- P5: Internal Electronics Sled (PLA-CF) ---
    {
      const g = new THREE.Group();
      const plate = new THREE.Mesh(new THREE.BoxGeometry(9.8, 9.8, 0.32), m.placf);
      for (const sx of [-1, 1]) {
        const rail = new THREE.Mesh(new THREE.BoxGeometry(0.4, 9.4, 2.4), m.placf);
        rail.position.set(sx * 4.7, 0, -1.1);
        g.add(rail);
      }
      g.add(plate);
      this._registerPart("P5", g, [0, 3.3, -3.5]);
    }

    // --- P6: Protective XIAO S3 Camera Holder (PLA-CF) ---
    {
      const g = new THREE.Group();
      const plate = makeFrameBox(8.3, 6.3, 5.2, 3.8, 0.34, m.placf, 0.3);
      const cup = new THREE.Mesh(new THREE.BoxGeometry(3.0, 2.8, 2.0), m.placf);
      cup.rotation.x = 0.314;
      cup.position.set(0, 0.4, -0.9);
      const shelf = new THREE.Mesh(new THREE.BoxGeometry(4.2, 1.4, 1.6), m.placf);
      shelf.rotation.x = 0.314;
      shelf.position.set(0, -1.2, -0.5);
      g.add(plate, cup, shelf);
      this._registerPart("P6", g, [0, 2.4, 6.2]);
    }

    // --- P7: 12 mm Vented Solar Thermal Standoff Rails (×2, PLA-CF) ---
    {
      const g = new THREE.Group();
      for (const sx of [-1, 1]) {
        // Top & bottom rail chords + 4 posts creating 3 convective airflow windows each!
        const topBar = new THREE.Mesh(new THREE.BoxGeometry(1.6, 0.28, 14.7), m.placf);
        topBar.position.set(sx * 5.15, 0.46, 0);
        const botBar = new THREE.Mesh(new THREE.BoxGeometry(1.6, 0.28, 14.7), m.placf);
        botBar.position.set(sx * 5.15, -0.46, 0);
        g.add(topBar, botBar);
        for (const z of [-6.0, -1.9, 1.9, 6.0]) {
          const post = new THREE.Mesh(new THREE.BoxGeometry(1.6, 0.72, 1.7), m.placf);
          post.position.set(sx * 5.15, 0, z);
          g.add(post);
        }
      }
      this._registerPart("P7", g, [0, 11.7, 1.1]);
    }

    // --- P8: 3-Piece Hex Perch Core Rod & Clevis Brackets (PLA-CF) ---
    {
      const g = new THREE.Group();
      const rod = new THREE.Mesh(new THREE.CylinderGeometry(0.475, 0.475, 12.2, 6), m.placf);
      rod.rotation.z = Math.PI / 2;
      for (const sx of [-1, 1]) {
        const brk = new THREE.Mesh(new THREE.BoxGeometry(1.6, 1.6, 2.4), m.placf);
        brk.position.set(sx * 5.6, 0, -1.1);
        g.add(brk);
      }
      g.add(rod);
      this._registerPart("P8", g, [0, -5.5, 15.2]);
    }

    // --- P9: Lower Rear Pole / Wall Mount Bracket with 45° V-Notch (PLA-CF) ---
    {
      const g = new THREE.Group();
      const back = new THREE.Mesh(new THREE.BoxGeometry(8.4, 4.0, 0.8), m.placf);
      // Twin angled V-notch wings for 1"-2" steel poles
      for (const sx of [-1, 1]) {
        const wing = new THREE.Mesh(new THREE.BoxGeometry(1.2, 4.0, 2.4), m.placf);
        wing.position.set(sx * 1.15, 0, -1.4);
        wing.rotation.y = sx * 0.22;
        g.add(wing);
      }
      g.add(back);
      this._registerPart("P9", g, [0, -5.0, -6.9]);
    }

    // --- P10..P14B: TPU 95A Gaskets & 12-Flute Orange Perch Grip ---
    this._registerPart("P10", makeFrameBox(11.0, 9.2, 10.45, 8.65, 0.26, m.tpuDark, 0.48), [0, 3.3, -6.55]);
    this._registerPart("P11", makeFrameBox(8.4, 6.4, 5.4, 4.0, 0.22, m.tpuDark, 0.35), [0, 2.4, 6.55]);
    {
      const g = new THREE.Group();
      const grom = new THREE.Mesh(new THREE.CylinderGeometry(0.65, 0.65, 0.9, 16), m.tpuDark);
      grom.position.set(-2.4, 0, 0);
      const collar = new THREE.Mesh(new THREE.TorusGeometry(0.55, 0.16, 10, 20), m.tpuDark);
      collar.position.set(-1.0, 8.8, 12.6);
      g.add(grom, collar);
      this._registerPart("P12", g, [0, -7.2, -4.2]);
    }
    {
      const g = new THREE.Group();
      const core = new THREE.Mesh(new THREE.CylinderGeometry(0.76, 0.76, 9.4, 20), m.tpuOrange);
      core.rotation.z = Math.PI / 2;
      g.add(core);
      for (let i = 0; i < 12; i++) {
        const a = (i / 12) * Math.PI * 2;
        const rib = new THREE.Mesh(new THREE.CylinderGeometry(0.11, 0.11, 9.2, 10), m.tpuOrange);
        rib.rotation.z = Math.PI / 2;
        rib.position.set(0, Math.cos(a) * 0.76, Math.sin(a) * 0.76);
        g.add(rib);
      }
      this._registerPart("P13", g, [0, -5.5, 15.2]);
    }
    {
      const g = makeFrameBox(11.8, 4.4, 11.2, 3.8, 0.26, m.tpuDark, 0.48);
      g.rotation.x = Math.PI / 2;
      this._registerPart("P14A", g, [0, -2.9, -3.9]);
    }
    {
      const g = new THREE.Group();
      g.add(new THREE.Mesh(new THREE.TorusGeometry(0.76, 0.18, 12, 24), m.tpuDark));
      this._registerPart("P14B", g, [0, 4.2, -1.3]);
    }

    // --- OPT1..OPT3: Acrylic Optics ---
    {
      const g = new THREE.Group();
      const pane = new THREE.Mesh(new THREE.BoxGeometry(5.5, 4.0, 0.2), m.acrylic);
      pane.rotation.x = 0.314;
      g.add(pane);
      this._registerPart("OPT1", g, [0, 2.1, 9.7]);
    }
    {
      const g = new THREE.Group();
      const slip = new THREE.Mesh(new THREE.BoxGeometry(1.2, 0.7, 0.1), m.acrylic);
      slip.rotation.x = 0.314;
      g.add(slip);
      this._registerPart("OPT2", g, [1.0, 0.85, 9.4]);
    }
    {
      const g = new THREE.Group();
      for (const sx of [-1, 1]) {
        const w = new THREE.Mesh(new THREE.BoxGeometry(0.2, 8.6, 2.5), m.acrylic);
        w.position.x = sx * 7.18;
        g.add(w);
      }
      this._registerPart("OPT3", g, [0, 3.3, 2.4]);
    }

    // --- Electronics (U1..U6, B1, PV1, SW1, ANT1, MSH1) ---
    {
      const g = new THREE.Group();
      const pcb = new THREE.Mesh(new THREE.BoxGeometry(2.1, 1.8, 0.35), m.pcbBlack);
      const usb = new THREE.Mesh(new THREE.BoxGeometry(0.9, 0.35, 0.6), m.steel);
      usb.position.set(0, -0.95, 0);
      const barrel = new THREE.Mesh(new THREE.CylinderGeometry(0.45, 0.48, 0.9, 18), m.placf);
      barrel.rotation.x = Math.PI / 2;
      barrel.position.set(0, 0.15, 0.55);
      const lens = new THREE.Mesh(new THREE.CylinderGeometry(0.26, 0.26, 0.15, 16), m.solar);
      lens.rotation.x = Math.PI / 2;
      lens.position.set(0, 0.15, 1.0);
      g.add(pcb, usb, barrel, lens);
      g.rotation.x = 0.314;
      this._registerPart("U1", g, [0, 2.6, 6.7]);
    }
    {
      const g = new THREE.Group();
      const pcb = new THREE.Mesh(new THREE.BoxGeometry(1.3, 1.0, 0.22), m.pcbGreen);
      const chip = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.3, 0.15), m.pcbBlack);
      chip.position.z = 0.16;
      g.add(pcb, chip);
      g.rotation.x = 0.314;
      this._registerPart("U2", g, [1.0, 1.0, 6.9]);
    }
    {
      const g = new THREE.Group();
      const pcb = new THREE.Mesh(new THREE.BoxGeometry(1.0, 1.2, 0.2), m.pcbGreen);
      const dome = new THREE.Mesh(new THREE.SphereGeometry(0.52, 16, 12, 0, Math.PI * 2, 0, Math.PI / 2), m.pirWhite);
      dome.rotation.x = Math.PI / 2;
      dome.position.z = 0.1;
      g.add(pcb, dome);
      g.rotation.x = 0.314;
      this._registerPart("U3", g, [-1.0, 1.0, 6.9]);
    }
    {
      const g = new THREE.Group();
      const pcb = new THREE.Mesh(new THREE.BoxGeometry(4.0, 2.8, 0.25), m.pcbBlue);
      const jst = new THREE.Mesh(new THREE.BoxGeometry(0.75, 0.55, 0.5), m.pirWhite);
      jst.position.set(-1.3, -0.8, -0.3);
      g.add(pcb, jst);
      this._registerPart("U4", g, [-1.4, 5.2, -4.1]);
    }
    {
      const g = new THREE.Group();
      g.add(new THREE.Mesh(new THREE.BoxGeometry(2.4, 2.2, 0.22), m.pcbGreen));
      this._registerPart("U5/U6", g, [2.4, 5.2, -4.1]);
    }
    {
      const g = new THREE.Group();
      const holder = new THREE.Mesh(new THREE.BoxGeometry(7.4, 4.1, 1.8), m.pcbBlack);
      for (const sy of [-0.95, 0.95]) {
        const cell = new THREE.Mesh(new THREE.CylinderGeometry(0.92, 0.92, 6.9, 20), m.cell);
        cell.rotation.z = Math.PI / 2;
        cell.position.set(0, sy, -0.2);
        g.add(cell);
      }
      const ntc = new THREE.Mesh(new THREE.BoxGeometry(0.6, 0.8, 0.25), m.brass);
      ntc.position.set(0, 0, -1.15);
      g.add(holder, ntc);
      this._registerPart("B1", g, [0, 0.8, -4.4]);
    }
    {
      const g = new THREE.Group();
      const frame = new THREE.Mesh(new THREE.BoxGeometry(13.5, 0.35, 16.5), m.placf);
      const face = new THREE.Mesh(new THREE.BoxGeometry(12.8, 0.1, 15.8), m.solar);
      face.position.y = 0.18;
      g.add(frame, face);
      for (let x = -4.2; x <= 4.2; x += 4.2) {
        const bus = new THREE.Mesh(new THREE.BoxGeometry(0.08, 0.12, 15.6), m.steel);
        bus.position.set(x, 0.2, 0);
        g.add(bus);
      }
      for (let z = -6.0; z <= 6.0; z += 3.0) {
        const line = new THREE.Mesh(new THREE.BoxGeometry(12.6, 0.12, 0.06), m.steel);
        line.position.set(0, 0.2, z);
        g.add(line);
      }
      this._registerPart("PV1", g, [0, 12.6, 1.1]);
    }
    {
      const g = new THREE.Group();
      g.add(
        new THREE.Mesh(new THREE.CylinderGeometry(0.14, 0.14, 1.4, 12), m.glass),
        new THREE.Mesh(new THREE.CylinderGeometry(0.04, 0.04, 2.2, 8), m.steel)
      );
      this._registerPart("SW1", g, [4.2, 6.3, -6.7]);
    }
    {
      const g = new THREE.Group();
      g.add(new THREE.Mesh(new THREE.BoxGeometry(0.15, 3.8, 1.2), m.pcbBlack), new THREE.Mesh(new THREE.BoxGeometry(0.18, 3.2, 0.5), m.brass));
      this._registerPart("ANT1", g, [-6.4, 3.3, -4.0]);
    }
    {
      const g = new THREE.Group();
      g.add(new THREE.Mesh(new THREE.CylinderGeometry(0.75, 0.75, 0.12, 18), m.steel));
      this._registerPart("MSH1", g, [2.4, -6.6, -4.2]);
    }

    // --- SCR1 & INS1: Stainless M3 Socket Cap Screws + Brass Heat-Set Inserts ---
    {
      const g = new THREE.Group();
      const addScrew = (pos, exp, axis, dir, len = 1.4) => {
        const s = makeM3Screw(m.steel, len, axis, dir);
        s.position.set(...pos);
        g.add(s);
        this.fastenerChildren.push({ obj: s, basePos: new THREE.Vector3(...pos), explodeVec: new THREE.Vector3(...exp) });
      };
      for (const sx of [-1, 1]) for (const sy of [-1, 1]) addScrew([sx * 3.4, 2.4 + sy * 2.4, 7.6], [0, 2.4, 19.2], "z", 1);
      for (const sx of [-1, 1]) for (const dy of [-4.2, 0, 4.2]) addScrew([sx * 6.2, 3.3 + dy, -7.4], [0, 2.4, -20.5], "z", -1);
      for (const sx of [-1, 1]) for (const y of [-1.0, 7.4]) addScrew([sx * 6.2, y, -1.2], [0, 2.4, -1.5], "z", 1);
      for (const sx of [-1, 1]) for (const sz of [-5.3, 5.1]) addScrew([sx * 6.0, -7.4, sz], [0, -8.8, 0], "y", -1);
      for (const sx of [-1, 1]) addScrew([sx * 4.8, -5.5, 6.6], [0, -5.4, 6.4], "z", 1);
      for (const sx of [-1, 1]) addScrew([sx * 5.6, -5.5, 15.8], [0, -5.4, 21.5], "z", 1);
      for (const sx of [-1, 1]) for (const dy of [-1.1, 1.1]) addScrew([sx * 2.8, -5.0 + dy, -7.5], [0, -5.4, -13.0], "z", -1);
      for (const sx of [-1, 1]) for (const sz of [-5.8, 5.8]) addScrew([sx * 5.15, 12.3, 1.1 + sz], [0, 18.0, 0], "y", 1);
      this._registerPart("SCR1", g, [0, 0, 0]);
    }
    {
      const g = new THREE.Group();
      const addIns = (pos, exp, axis) => {
        const ins = makeBrassInsert(m.brass, axis);
        ins.position.set(...pos);
        g.add(ins);
        this.fastenerChildren.push({ obj: ins, basePos: new THREE.Vector3(...pos), explodeVec: new THREE.Vector3(...exp) });
      };
      for (const sx of [-1, 1]) for (const sy of [-1, 1]) addIns([sx * 3.4, 2.4 + sy * 2.4, 6.2], [0, 2.4, 4.4], "z");
      for (const sx of [-1, 1]) for (const dy of [-4.2, 0, 4.2]) addIns([sx * 6.2, 3.3 + dy, -6.2], [0, 2.4, -6.8], "z");
      for (const sx of [-1, 1]) for (const y of [-1.0, 7.4]) addIns([sx * 6.2, y, -1.6], [0, 2.4, -3.5], "z");
      for (const sx of [-1, 1]) addIns([sx * 5.6, -5.5, 13.6], [0, -5.4, 11.4], "z");
      for (const sx of [-1, 1]) for (const dy of [-1.1, 1.1]) addIns([sx * 2.8, -5.0 + dy, -6.2], [0, -5.4, -2.5], "z");
      for (const sx of [-1, 1]) for (const sz of [-5.8, 5.8]) addIns([sx * 5.15, 10.8, 1.1 + sz], [0, 13.0, 0], "y");
      this._registerPart("INS1", g, [0, 0, 0]);
    }
  }

  _buildDimensionCallouts() {
    for (const d of DIMENSION_CALLOUTS) {
      const el = document.createElement("div");
      el.className = "cad-dim-tag";
      el.textContent = d.text;
      el.style.display = "none";
      this.pinLayer.appendChild(el);
      this.dimEls.push({ el, pos: new THREE.Vector3(...d.pos) });
    }
  }

  _buildUI() {
    const cats = ["All", "Bird", "PLA", "PLA-CF", "TPU", "Acrylic", "Electronics", "Fasteners"];
    const catBar = this.mountEl.querySelector("#cad-cat-pills");
    catBar.innerHTML = cats
      .map((c) => `<button class="cad-chip ${c === "All" ? "active" : ""}" data-cat="${c}">${c}</button>`)
      .join("");
    catBar.addEventListener("click", (e) => {
      const btn = e.target.closest("[data-cat]");
      if (btn) this.setCategoryFilter(btn.dataset.cat);
    });

    this._renderPartList();

    const slider = this.mountEl.querySelector("#cad-explode-slider");
    const btnExplode = this.mountEl.querySelector("#cad-btn-explode");
    slider.addEventListener("input", () => {
      this.explodeTarget = parseInt(slider.value, 10) / 100;
      btnExplode.textContent = this.explodeTarget > 0.5 ? "🧲 Assemble" : "💥 Explode";
    });
    btnExplode.addEventListener("click", () => {
      const next = this.explodeTarget > 0.5 ? 0 : 1;
      this.explodeTarget = next;
      slider.value = Math.round(next * 100);
      btnExplode.textContent = next > 0.5 ? "🧲 Assemble" : "💥 Explode";
    });

    const btnBp = this.mountEl.querySelector("#cad-btn-blueprint");
    if (btnBp) {
      btnBp.classList.toggle("active", this.blueprintMode);
      btnBp.addEventListener("click", () => {
        this.blueprintMode = !this.blueprintMode;
        btnBp.classList.toggle("active", this.blueprintMode);
        this._applyRenderMode();
      });
    }

    const btnCut = this.mountEl.querySelector("#cad-btn-cutaway");
    if (btnCut) {
      btnCut.addEventListener("click", () => {
        this.cutawayMode = !this.cutawayMode;
        btnCut.classList.toggle("active", this.cutawayMode);
        this._applyMaterialStates();
      });
    }

    const btnBird = this.mountEl.querySelector("#cad-btn-bird");
    if (btnBird) {
      btnBird.classList.toggle("active", this.showBird);
      btnBird.addEventListener("click", () => {
        this.showBird = !this.showBird;
        btnBird.classList.toggle("active", this.showBird);
        const birdEntry = this.partEntries.find((e) => e.meta.id === "BIRD1");
        if (birdEntry) birdEntry.group.visible = this.showBird;
      });
    }

    this.mountEl.querySelector("#cad-btn-xray").addEventListener("click", (e) => {
      this.xray = !this.xray;
      e.currentTarget.classList.toggle("active", this.xray);
      this._applyMaterialStates();
    });
    this.mountEl.querySelector("#cad-btn-spin").addEventListener("click", (e) => {
      this.autoSpin = !this.autoSpin;
      e.currentTarget.classList.toggle("active", this.autoSpin);
    });
    this.mountEl.querySelector("#cad-btn-pins").addEventListener("click", (e) => {
      this.showPins = !this.showPins;
      e.currentTarget.classList.toggle("active", this.showPins);
      this.pinLayer.style.display = this.showPins ? "block" : "none";
    });
    this.mountEl.querySelector("#cad-btn-reset").addEventListener("click", () => {
      this.setCameraPreset("iso");
      this.selectPart(null);
    });

    this.mountEl.querySelectorAll("[data-cam-preset]").forEach((btn) => {
      btn.addEventListener("click", () => this.setCameraPreset(btn.dataset.camPreset));
    });
  }

  setCameraPreset(preset) {
    this.autoSpin = false;
    const spinBtn = this.mountEl.querySelector("#cad-btn-spin");
    if (spinBtn) spinBtn.classList.remove("active");
    this.root.rotation.y = 0;
    if (preset === "front") this.camera.position.set(0, 2, 38);
    else if (preset === "side") this.camera.position.set(38, 2, 2);
    else if (preset === "rear") this.camera.position.set(0, 3, -36);
    else this.camera.position.set(25, 14, 32);
    this.controls.target.set(0, 1.0, 1.5);
  }

  _applyRenderMode() {
    this.scene.background = new THREE.Color(this.blueprintMode ? "#081B2E" : "#101D1A");
    this.studioGrid.visible = !this.blueprintMode;
    this.blueprintGrid.visible = this.blueprintMode;
    this.mountEl.classList.toggle("blueprint-active", this.blueprintMode);

    for (const entry of this.partEntries) {
      for (const mesh of entry.meshes) {
        mesh.material = this.blueprintMode ? mesh.userData.blueprintMaterial : mesh.userData.studioMaterial;
      }
      for (const edge of entry.partEdges) {
        edge.visible = this.blueprintMode;
      }
    }
    this._applyMaterialStates();
  }

  _renderPartList() {
    const list = this.mountEl.querySelector("#cad-part-list");
    const items = PARTS_META.filter((p) => this.activeCategory === "All" || p.category === this.activeCategory);
    list.innerHTML = items
      .map(
        (p) => `<button class="cad-part-item ${this.selectedId === p.id ? "selected" : ""}" data-pid="${p.id}">
          <span class="cad-dot" style="background:${CATEGORY_COLORS[p.category]}"></span>
          <span class="cad-pid">${p.id}</span>
          <span class="cad-pname">${p.name}</span>
        </button>`
      )
      .join("");
    list.onclick = (e) => {
      const btn = e.target.closest("[data-pid]");
      if (btn) this.selectPart(btn.dataset.pid);
    };
  }

  setCategoryFilter(cat) {
    this.activeCategory = cat;
    this.mountEl.querySelectorAll("#cad-cat-pills .cad-chip").forEach((b) => {
      b.classList.toggle("active", b.dataset.cat === cat);
    });
    this._renderPartList();
    this._applyMaterialStates();
  }

  selectPart(partId) {
    this.selectedId = partId;
    const card = this.mountEl.querySelector("#cad-annotation-card");
    if (!partId) {
      card.innerHTML = `<div class="cad-anno-empty">Click any 3D-printed part (or the Cardinal) to inspect its Bambu Lab P2S print spec, wall geometry, and engineering purpose. Toggle <b>📐 Blueprint</b> for CAD assembly drawing view!</div>`;
    } else {
      const meta = PARTS_META.find((p) => p.id === partId);
      if (meta) {
        card.innerHTML = `
          <div class="cad-anno-head">
            <span class="cad-anno-badge" style="background:${CATEGORY_COLORS[meta.category]};color:${meta.category === "PLA" || meta.category === "Acrylic" || meta.category === "Fasteners" ? "#111" : "#fff"}">${meta.category}</span>
            <strong>${meta.id}</strong>
            <button class="cad-anno-close" id="cad-deselect">✕</button>
          </div>
          <h4>${meta.name}</h4>
          <div class="cad-anno-spec">${meta.spec}</div>
          <p>${meta.purpose}</p>`;
        card.querySelector("#cad-deselect").onclick = () => this.selectPart(null);
      }
    }
    this._renderPartList();
    this._applyMaterialStates();
  }

  _applyMaterialStates() {
    for (const entry of this.partEntries) {
      const catMatch = this.activeCategory === "All" || entry.meta.category === this.activeCategory;
      const isSelected = this.selectedId === entry.meta.id;
      const dimOthers = (this.selectedId && !isSelected) || !catMatch;
      const isCutawayShell = this.cutawayMode && ["P1A", "P1C", "P2", "P3"].includes(entry.meta.id) && !isSelected;

      entry.pinEl.classList.toggle("selected", isSelected);
      entry.pinEl.style.opacity = !catMatch ? "0.15" : isSelected ? "1" : "0.9";

      for (const mesh of entry.meshes) {
        const mat = mesh.material;
        const isShellXray = (this.xray && entry.meta.category === "PLA" && !isSelected) || isCutawayShell;
        if (isSelected) {
          mat.emissive?.setHex(this.blueprintMode ? 0x38bdf8 : 0xd14d2f);
          mat.emissiveIntensity = 0.45;
          mat.transparent = this.blueprintMode ? true : mesh.userData.origTransparent;
          mat.opacity = this.blueprintMode ? 0.94 : mesh.userData.origOpacity;
        } else {
          mat.emissive?.setHex(0x000000);
          mat.emissiveIntensity = 0;
          if (dimOthers || isShellXray) {
            mat.transparent = true;
            mat.opacity = isCutawayShell ? 0.14 : (isShellXray ? 0.18 : 0.14);
          } else {
            mat.transparent = this.blueprintMode ? true : mesh.userData.origTransparent;
            mat.opacity = this.blueprintMode ? (entry.meta.id === "BIRD1" ? 0.9 : 0.72) : mesh.userData.origOpacity;
          }
        }
        mat.needsUpdate = true;
      }
    }
  }

  _bindEvents() {
    let downX = 0, downY = 0;
    const dom = this.renderer.domElement;
    dom.addEventListener("pointerdown", (e) => { downX = e.clientX; downY = e.clientY; });
    dom.addEventListener("pointerup", (e) => {
      if (Math.hypot(e.clientX - downX, e.clientY - downY) > 6) return;
      const rect = dom.getBoundingClientRect();
      this.pointer.x = ((e.clientX - rect.left) / rect.width) * 2 - 1;
      this.pointer.y = -((e.clientY - rect.top) / rect.height) * 2 + 1;
      this.raycaster.setFromCamera(this.pointer, this.camera);
      const hits = this.raycaster.intersectObjects(this.root.children, true);
      if (hits.length) {
        const pid = hits[0].object.userData.partId;
        if (pid) this.selectPart(pid);
      } else {
        this.selectPart(null);
      }
    });
    window.addEventListener("resize", () => this.resize());
  }

  resize() {
    const w = this.canvasWrap.clientWidth || window.innerWidth;
    const h = this.canvasWrap.clientHeight || window.innerHeight;
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(w, h);
  }

  start() {
    this.resize();
    if (this.running) return;
    this.running = true;
    const tick = (ts = 0) => {
      if (!this.running) return;
      this.rafId = requestAnimationFrame(tick);

      this.explodeCurrent += (this.explodeTarget - this.explodeCurrent) * 0.1;
      for (const entry of this.partEntries) {
        if (!entry.meta.isFastenerGroup && !entry.meta.isInsertGroup) {
          entry.group.position.copy(entry.basePos).addScaledVector(entry.explodeVec, this.explodeCurrent);
        }
        if (entry.leaderLine) {
          entry.leaderLine.visible = (this.blueprintMode || this.explodeCurrent > 0.12) && this.explodeCurrent > 0.04;
        }
      }
      for (const f of this.fastenerChildren) {
        f.obj.position.copy(f.basePos).addScaledVector(f.explodeVec, this.explodeCurrent);
      }
      if (this.birdHead && this.showBird) {
        this.birdHead.rotation.y = Math.sin(ts * 0.0014) * 0.24;
      }
      if (this.autoSpin) {
        this.root.rotation.y += 0.0045;
      }
      this.controls.update();
      this.renderer.render(this.scene, this.camera);
      if (this.showPins) this._updatePins();
    };
    tick();
  }

  _updatePins() {
    const w = this.canvasWrap.clientWidth;
    const h = this.canvasWrap.clientHeight;
    const v = new THREE.Vector3();

    for (const entry of this.partEntries) {
      if (entry.meta.isFastenerGroup || entry.meta.isInsertGroup || (entry.meta.id === "BIRD1" && !this.showBird)) {
        entry.pinEl.style.display = "none";
        continue;
      }
      const visible =
        this.blueprintMode ||
        this.explodeCurrent > 0.16 ||
        this.selectedId === entry.meta.id ||
        (this.activeCategory !== "All" && entry.meta.category === this.activeCategory);
      if (!visible) {
        entry.pinEl.style.display = "none";
        continue;
      }
      entry.group.getWorldPosition(v);
      v.project(this.camera);
      if (v.z > 1) {
        entry.pinEl.style.display = "none";
        continue;
      }
      const x = (v.x * 0.5 + 0.5) * w;
      const y = (-v.y * 0.5 + 0.5) * h;
      entry.pinEl.style.display = "block";
      entry.pinEl.style.transform = `translate(${Math.round(x)}px, ${Math.round(y)}px) translate(-50%, -50%)`;
    }

    for (const d of this.dimEls) {
      if (!this.blueprintMode) {
        d.el.style.display = "none";
        continue;
      }
      v.copy(d.pos).applyMatrix4(this.root.matrixWorld).project(this.camera);
      if (v.z > 1) {
        d.el.style.display = "none";
        continue;
      }
      const x = (v.x * 0.5 + 0.5) * w;
      const y = (-v.y * 0.5 + 0.5) * h;
      d.el.style.display = "block";
      d.el.style.transform = `translate(${Math.round(x)}px, ${Math.round(y)}px) translate(-50%, -50%)`;
    }
  }

  pause() {
    this.running = false;
    if (this.rafId) cancelAnimationFrame(this.rafId);
  }
}
