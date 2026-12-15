import * as THREE from "./vendor/three.module.min.js";
import { OrbitControls } from "./vendor/OrbitControls.js";

// ============================================================================
// AVIANLENS S3 v3.1 — LAZY-LOADED INTERACTIVE 3D ASSEMBLY VIEWER
// Loaded ONLY when the user clicks the main bird icon (zero startup cost!).
// Units: 1 Three.js unit = 10 mm. Coordinate system: +Y up, +Z front (perch), -Z rear.
// ============================================================================

const CATEGORY_COLORS = {
  PLA: "#ECE7DA",
  "PLA-CF": "#2B3036",
  TPU: "#D14D2F",
  Acrylic: "#9EE7FF",
  Electronics: "#25A168",
  Fasteners: "#D4A438"
};

// Complete engineering manifest of every single part (excluding power cable)
const PARTS_META = [
  // --- PLA (Matte Ivory) ---
  {
    id: "P1A", name: "Upper-Front Hopper & Sealed Dry Camera Pod", category: "PLA",
    spec: "Matte Ivory PLA · <4h 35m (P2S, Zero Supports)", explode: [0, 2.2, 2.2],
    purpose: "Stepped sealed dry camera pod (84×64 mm front flange stepping to 61 mm housing for +25 mm wider seed channels), 45° seed deflector & bottom keel, teardrop wire conduit, and top-loading acrylic window tracks."
  },
  {
    id: "P1C", name: "Seamless Rear Electronics Box + 6 mm Air Gap", category: "PLA",
    spec: "Matte Ivory PLA · <3h 45m (P2S, Zero Supports)", explode: [0, 2.2, -4.5],
    purpose: "1-piece seamless rear cavity isolating the battery and charger from rain and midday heat via a 6 mm vertical thermal air-gap barrier and proud top dovetail roof rails."
  },
  {
    id: "P1B", name: "Lower Base Pedestal & 38° Seed Ramp", category: "PLA",
    spec: "Matte Ivory PLA · <4h 35m (P2S, Zero Supports)", explode: [0, -5.2, 0],
    purpose: "Weight-optimized vaulted lower base with an internal 38° gravity chute that empties 100% of seeds forward and anchors the rear pole bracket strictly below the service door."
  },
  {
    id: "P1D", name: "Quick-Detach Washable Seed Tray", category: "PLA",
    spec: "Matte Ivory PLA · ~1h 45m (P2S, Zero Supports)", explode: [0, -5.2, 8.8],
    purpose: "Slotted storm-drainage feeding basin with rear dovetail hooks and reinforced corner M3 bosses — detaches in seconds for sink washing."
  },
  {
    id: "P2", name: "Slim-Eave Sliding Rain Roof", category: "PLA",
    spec: "Matte Ivory PLA · <3h 45m (P2S, Zero Supports)", explode: [0, 11.0, 0],
    purpose: "Bridges P1A and P1C on captive dovetail tracks with a built-in front stop for tool-free top seed refills; slim eaves + underside drip-break groove shed heavy rain."
  },
  {
    id: "P3", name: "Upper Rear Weatherproof Service Door", category: "PLA",
    spec: "Matte Ivory PLA · ~1h 30m (P2S, Zero Supports)", explode: [0, 2.2, -16.5],
    purpose: "Clamps against the P10 TPU gasket via 6 M3 stainless screws; features a blind 1.8 mm internal pocket for magnet-triggered BLE pairing with zero holes."
  },

  // --- PLA-CF (Matte Black) ---
  {
    id: "P4", name: "18° Angled Camera Shroud & Glare Hood", category: "PLA-CF",
    spec: "Matte Black PLA-CF · Rigid, Non-Reflective", explode: [0, 2.2, 13.5],
    purpose: "Light-absorbing matte hood pitched 18° downward for eye-level bird portraits; clamps the clear acrylic optical window and shields lens from rain streaks."
  },
  {
    id: "P5", name: "Internal Electronics & Dual-18650 Sled", category: "PLA-CF",
    spec: "Matte Black PLA-CF · High-Modulus Sled", explode: [0, 2.2, -9.5],
    purpose: "Slides cleanly into the rear dry bay carrying the BQ24074 charger, 3.3V LDO/load switch, and 7,000 mAh battery pack without thermal creep."
  },
  {
    id: "P6", name: "Protective XIAO S3 Camera Holder & Shield", category: "PLA-CF",
    spec: "Matte Black PLA-CF · Includes USB-C Slot", explode: [0, 2.2, 6.2],
    purpose: "Precision PCB cradle centering the OV2640 lens, VL53L1X ToF, and AM312 PIR at 18° with rear protection and a 13×8 mm USB-C cable relief slot."
  },
  {
    id: "P7", name: "12 mm Solar Panel Thermal Standoff Rails (×2)", category: "PLA-CF",
    spec: "Matte Black PLA-CF · Convective Gap", explode: [0, 15.2, 0],
    purpose: "Elevates the dark 65–75°C solar panel 12 mm off the Matte Ivory PLA roof so airflow prevents summer heat deflection."
  },
  {
    id: "P8", name: "3-Piece Perch Hex Core Rod & End Brackets", category: "PLA-CF",
    spec: "Matte Black PLA-CF · Squirrel-Proof Spine", explode: [0, -5.2, 15.0],
    purpose: "Straight Ø9.5 mm hexagonal core rod + twin bolt-on end clevis brackets — allows the TPU grip sleeve to slide on cleanly while preventing creep/sag."
  },
  {
    id: "P9", name: "Lower Rear Universal Pole / Wall Bracket", category: "PLA-CF",
    spec: "Matte Black PLA-CF · 5 Walls / 40% Infill", explode: [0, -5.2, -9.0],
    purpose: "Bolts onto P1B strictly below the service door with a V-notch and hose-clamp slots for 1\"–2\" steel poles, letting you open the rear bay while mounted."
  },

  // --- TPU 95A (Weather Seals & Grip) ---
  {
    id: "P10", name: "Rear Door Perimeter Compression Gasket", category: "TPU",
    spec: "Charcoal TPU 95A · ~24% Compression", explode: [0, 2.2, -13.0],
    purpose: "Seats inside P1C's recessed groove and compresses against P3's raised bead for IP54–IP65 rain protection."
  },
  {
    id: "P11", name: "Front Camera Shroud Flange Gasket", category: "TPU",
    spec: "Charcoal TPU 95A · 2.0 mm Seal", explode: [0, 2.2, 10.6],
    purpose: "Waterproofs the mating seam between the angled PLA-CF camera shroud (P4) and the ivory dry camera pod (P1A)."
  },
  {
    id: "P12", name: "AM312 Fresnel Collar & Bottom Drip Grommet", category: "TPU",
    spec: "Charcoal TPU 95A · Dual Seals", explode: [0, -7.8, -3.5],
    purpose: "Seals around the exposed AM312 PIR Fresnel dome (PIR cannot see through acrylic) and strain-relieves bottom-entry cables with a drip loop."
  },
  {
    id: "P13", name: "Ribbed Anti-Slip Bird Perch Grip Sleeve", category: "TPU",
    spec: "Terracotta Orange TPU 95A · 12 Flutes", explode: [0, -5.2, 18.2],
    purpose: "Textured Ø16.5 mm ergonomic grip sleeve sliding over the P8 hex spine — gives small songbirds secure claw traction in wet weather."
  },
  {
    id: "P14A", name: "Base-to-Rear-Box Horizontal Seal Gasket", category: "TPU",
    spec: "Charcoal TPU 95A · Horizontal Joint Seal", explode: [0, -1.6, -3.5],
    purpose: "Waterproofs the modular split between P1C rear electronics box and P1B lower pedestal so fast <2.5h print plates stay IP65 sealed."
  },
  {
    id: "P14B", name: "Wire Conduit Compression O-Ring Seal", category: "TPU",
    spec: "Charcoal TPU 95A · Ø19/12 mm Collar", explode: [0, 2.2, -1.2],
    purpose: "Seals the enclosed Ø12 mm wire conduit crossing from P1A's dry camera pod into P1C's rear electronics bay."
  },

  // --- Acrylic Optics ---
  {
    id: "OPT1", name: "Clear Cast Acrylic Camera Optical Window", category: "Acrylic",
    spec: "55 × 40 × 2.0 mm Clear Cast PMMA", explode: [0, 2.2, 16.5],
    purpose: "Shields the refocused OV2640 lens from rain streaks and pecking with >92% light transmission; bedded in neutral-cure GE Silicone II."
  },
  {
    id: "OPT2", name: "VL53L1X Thin ToF Optical Cover Window", category: "Acrylic",
    spec: "12 × 8 × 0.5 mm 940 nm Clear Cover", explode: [0, 1.3, 16.5],
    purpose: "Ultra-thin 940 nm-transparent cover glass protecting the laser Time-of-Flight sensor behind a black TX/RX crosstalk baffle."
  },
  {
    id: "OPT3", name: "Side Acrylic Seed-Level Windows (×2)", category: "Acrylic",
    spec: "2× 38 × 86 × 2.0 mm Clear Cast PMMA", explode: [5.2, 2.2, 2.2],
    purpose: "Lets you check remaining sunflower seed level at a glance from either side of the yard."
  },

  // --- Electronics & Power ---
  {
    id: "U1", name: "Seeed Studio XIAO ESP32-S3 Sense + OV2640", category: "Electronics",
    spec: "ESP32-S3R8 · 8 MB PSRAM · 8 MB Flash", explode: [0, 2.2, 8.5],
    purpose: "Main Wi-Fi/BLE brain and 1024×768 camera (manually refocused to 220 mm); uses SCCB software standby in deep sleep and dual-slot OTA."
  },
  {
    id: "U2", name: "VL53L1X Time-of-Flight Distance Sensor", category: "Electronics",
    spec: "940 nm Laser · 4×4 Narrow Perch ROI", explode: [1.5, 1.4, 9.2],
    purpose: "Verifies a bird is strictly on the perch (120–320 mm) before turning on Wi-Fi, rejecting swaying branches, rain, and distant motion."
  },
  {
    id: "U3", name: "AM312 Mini PIR Motion Sensor", category: "Electronics",
    spec: "15 µA Quiescent · EXT1 Hardware Wake", explode: [-1.5, 1.4, 9.2],
    purpose: "Ultra-low-power passive infrared wake trigger that snaps the ESP32-S3 out of deep sleep the instant a warm bird lands."
  },
  {
    id: "U4", name: "Adafruit BQ24074 Solar Li-Ion Charger", category: "Electronics",
    spec: "4.4V MPPT-like Reg · <50 µA Iq · NTC", explode: [0, 3.6, -10.8],
    purpose: "Efficiently harvests 6V solar power with dynamic power path and 10 kΩ NTC thermistor cutoff that halts charging below 2°C."
  },
  {
    id: "U5/U6", name: "XC6220 3.3V Low-Iq LDO + TPS22860 Switch", category: "Electronics",
    spec: "8 µA LDO + 10 nA High-Side Load Switch", explode: [2.4, 3.6, -10.8],
    purpose: "Replaces power-hungry 5V boosts and cuts 100% of power to the ToF sensor, I2C pull-ups, and VBAT divider during deep sleep."
  },
  {
    id: "B1", name: "Dual Protected 18650 Battery Pack + NTC", category: "Electronics",
    spec: "2× 3500 mAh Parallel (7,000 mAh / 25.9 Wh)", explode: [0, 0.2, -10.8],
    purpose: "Provides ~118 days of zero-sun autonomy; Kapton-taped 10 kΩ NTC thermistor prevents cold-weather lithium plating."
  },
  {
    id: "PV1", name: "6V 5W Monocrystalline ETFE Solar Panel", category: "Electronics",
    spec: "165 × 135 × 3 mm · IP65 Waterproof", explode: [0, 19.2, 0],
    purpose: "Delivers >17× daily winter energy surplus; elevated 12 mm on PLA-CF rails so summer heat never warps the white PLA roof."
  },
  {
    id: "SW1", name: "Glass Magnetic Reed Switch", category: "Electronics",
    spec: "2 × 14 mm NO · EXT0 Deep-Sleep Wake", explode: [3.2, 5.2, -14.8],
    purpose: "Mounted inside the rear door's sealed blind pocket — hold a magnet outside for 3 s to trigger BLE/SoftAP setup with zero enclosure holes."
  },
  {
    id: "ANT1", name: "2.4 GHz u.FL (IPEX) Wi-Fi Dipole Antenna", category: "Electronics",
    spec: "Adhesive External Dipole on White PLA", explode: [-5.8, 2.2, -4.5],
    purpose: "Mounted on the Matte White PLA inner sidewall (away from RF-attenuating PLA-CF) for +8 to +12 dB stronger yard Wi-Fi range."
  },
  {
    id: "MSH1", name: "316 Stainless 100-Mesh Vent Screen", category: "Electronics",
    spec: "25 × 25 mm Insect & Pressure Breather", explode: [2.4, -7.8, -3.5],
    purpose: "Covers the downward labyrinth breather port to equalize barometric pressure without sucking rain past gaskets or letting wasps in."
  },

  // --- Fasteners ---
  {
    id: "SCR1", name: "M3 316 Stainless Socket Cap Screws (×30)", category: "Fasteners",
    spec: "Marine-Grade A4 Stainless (M3×10 / 16 / 20)", explode: [0, 0, 0], isFastenerGroup: true,
    purpose: "Corrosion-proof mechanical clamping across all modular splits, optical hood, perch, solar rails, pole bracket, and rear door — zero stressed snap-fits."
  },
  {
    id: "INS1", name: "M3 × 5.7 mm Knurled Brass Heat-Set Inserts (×30)", category: "Fasteners",
    spec: "OD 4.6 mm Seated in ≥11.5 mm Solid Bosses", explode: [0, 0, 0], isInsertGroup: true,
    purpose: "Heat-set into reinforced corner bosses (≥3.5 mm radial plastic wall all around) for durable, repeatable metal-to-metal screw threads."
  }
];

function makeFrameBox(outerW, outerH, innerW, innerH, depth, mat) {
  const g = new THREE.Group();
  const sideW = (outerW - innerW) / 2;
  const topH = (outerH - innerH) / 2;
  const top = new THREE.Mesh(new THREE.BoxGeometry(outerW, topH, depth), mat);
  top.position.y = (outerH - topH) / 2;
  const bot = new THREE.Mesh(new THREE.BoxGeometry(outerW, topH, depth), mat);
  bot.position.y = -(outerH - topH) / 2;
  const left = new THREE.Mesh(new THREE.BoxGeometry(sideW, innerH, depth), mat);
  left.position.x = -(outerW - sideW) / 2;
  const right = new THREE.Mesh(new THREE.BoxGeometry(sideW, innerH, depth), mat);
  right.position.x = (outerW - sideW) / 2;
  g.add(top, bot, left, right);
  return g;
}

function makeM3Screw(mat, len = 1.4, axis = "z", dir = 1) {
  const g = new THREE.Group();
  const shaft = new THREE.Mesh(new THREE.CylinderGeometry(0.15, 0.15, len, 10), mat);
  const head = new THREE.Mesh(new THREE.CylinderGeometry(0.28, 0.28, 0.3, 12), mat);
  head.position.y = len / 2 + 0.15;
  g.add(shaft, head);
  if (axis === "z") g.rotation.x = dir > 0 ? Math.PI / 2 : -Math.PI / 2;
  else if (axis === "y") g.rotation.x = dir > 0 ? 0 : Math.PI;
  else if (axis === "x") g.rotation.z = dir > 0 ? -Math.PI / 2 : Math.PI / 2;
  return g;
}

function makeBrassInsert(mat, axis = "z") {
  const m = new THREE.Mesh(new THREE.CylinderGeometry(0.23, 0.22, 0.57, 12), mat);
  if (axis === "z") m.rotation.x = Math.PI / 2;
  else if (axis === "x") m.rotation.z = Math.PI / 2;
  return m;
}

export class AvianLens3DViewer {
  constructor(mountEl) {
    this.mountEl = mountEl;
    this.running = false;
    this.rafId = null;
    this.explodeTarget = 0; // Starts ASSEMBLED (0%)!
    this.explodeCurrent = 0;
    this.autoSpin = false;
    this.xray = false;
    this.showPins = true;
    this.activeCategory = "All";
    this.selectedId = null;
    this.partEntries = []; // { meta, group, basePos, explodeVec, meshes, pinEl }
    this.fastenerChildren = []; // { obj, basePos, explodeVec }

    this._initScene();
    this._buildAssembly();
    this._buildUI();
    this._bindEvents();
  }

  _initScene() {
    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color("#101D1A");

    this.camera = new THREE.PerspectiveCamera(40, 1, 0.5, 400);
    this.camera.position.set(24, 15, 30);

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
    this.controls.target.set(0, 1.0, 0);
    this.controls.minDistance = 12;
    this.controls.maxDistance = 85;

    // Studio Lighting
    const hemi = new THREE.HemisphereLight(0xf6f3ea, 0x1b332e, 1.15);
    this.scene.add(hemi);

    const key = new THREE.DirectionalLight(0xfff8eb, 1.55);
    key.position.set(22, 32, 26);
    key.castShadow = true;
    key.shadow.mapSize.set(1024, 1024);
    this.scene.add(key);

    const rim = new THREE.DirectionalLight(0x7cc8b4, 0.75);
    rim.position.set(-24, 14, -22);
    this.scene.add(rim);

    // Subtle CAD Reference Grid Floor
    const grid = new THREE.GridHelper(60, 30, 0x2a4a42, 0x1a322c);
    grid.position.y = -9.6;
    this.scene.add(grid);

    this.root = new THREE.Group();
    this.root.position.y = -1.2;
    this.scene.add(this.root);

    this.raycaster = new THREE.Raycaster();
    this.pointer = new THREE.Vector2();
  }

  _materials() {
    return {
      pla: new THREE.MeshStandardMaterial({ color: 0xece8dc, roughness: 0.68, metalness: 0.04 }),
      placf: new THREE.MeshStandardMaterial({ color: 0x25292e, roughness: 0.55, metalness: 0.18 }),
      tpuDark: new THREE.MeshStandardMaterial({ color: 0x3a3f45, roughness: 0.85, metalness: 0.02 }),
      tpuOrange: new THREE.MeshStandardMaterial({ color: 0xd95636, roughness: 0.75, metalness: 0.03 }),
      acrylic: new THREE.MeshPhysicalMaterial({
        color: 0xdcf4ff, roughness: 0.08, metalness: 0.0, transmission: 0.68,
        transparent: true, opacity: 0.45, ior: 1.49
      }),
      pcbGreen: new THREE.MeshStandardMaterial({ color: 0x1b6e44, roughness: 0.45, metalness: 0.15 }),
      pcbBlack: new THREE.MeshStandardMaterial({ color: 0x161a1d, roughness: 0.4, metalness: 0.2 }),
      pcbBlue: new THREE.MeshStandardMaterial({ color: 0x1b4b7a, roughness: 0.42, metalness: 0.18 }),
      solar: new THREE.MeshStandardMaterial({ color: 0x111822, roughness: 0.22, metalness: 0.45 }),
      cell: new THREE.MeshStandardMaterial({ color: 0x4ca683, roughness: 0.35, metalness: 0.2 }),
      steel: new THREE.MeshStandardMaterial({ color: 0xd4dbe0, roughness: 0.25, metalness: 0.88 }),
      brass: new THREE.MeshStandardMaterial({ color: 0xd4a438, roughness: 0.3, metalness: 0.85 }),
      glass: new THREE.MeshStandardMaterial({ color: 0xcbefff, roughness: 0.15, transparent: true, opacity: 0.65 }),
      seed: new THREE.MeshStandardMaterial({ color: 0x6f593b, roughness: 0.92 }),
      pirWhite: new THREE.MeshStandardMaterial({ color: 0xf4f2eb, roughness: 0.5 })
    };
  }

  _registerPart(id, group, basePos) {
    const meta = PARTS_META.find((p) => p.id === id);
    if (!meta) return;
    group.position.set(basePos[0], basePos[1], basePos[2]);
    const meshes = [];
    group.traverse((obj) => {
      if (obj.isMesh) {
        obj.userData.partId = id;
        obj.castShadow = true;
        obj.receiveShadow = true;
        obj.material = obj.material.clone();
        obj.userData.origOpacity = obj.material.opacity;
        obj.userData.origTransparent = obj.material.transparent;
        meshes.push(obj);
      }
    });
    this.root.add(group);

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
      explodeVec: new THREE.Vector3(...meta.explode),
      meshes,
      pinEl
    });
  }

  _buildAssembly() {
    const m = this._materials();
    // Global vertical frame: Base bottom = Y=-8.0, split Base/Tower = Y=-3.2, Top = Y=+10.2
    // Global depth frame: Front wall = Z=+6.5, Y_SPLIT (P1A/P1C) = Z=-1.3, Rear wall = Z=-6.5

    // --- P1A: Upper-Front Hopper + Sealed Dry Camera Pod (14.4W x 13.4H x 7.8D) ---
    {
      const g = new THREE.Group();
      const frontPlate = makeFrameBox(14.4, 13.4, 5.4, 4.0, 0.5, m.pla);
      frontPlate.position.set(0, 0, 3.65);
      // Side walls with window openings
      for (const sx of [-1, 1]) {
        const side = makeFrameBox(7.8, 13.4, 3.4, 8.2, 0.45, m.pla);
        side.rotation.y = Math.PI / 2;
        side.position.set(sx * 6.97, 0, 0);
        g.add(side);
      }
      // Sealed internal dry camera pod box + 45-deg seed deflector roof
      const pod = new THREE.Mesh(new THREE.BoxGeometry(8.4, 6.2, 3.8), m.pla);
      pod.position.set(0, -0.9, 1.7);
      const deflector = new THREE.Mesh(new THREE.BoxGeometry(8.4, 0.4, 4.6), m.pla);
      deflector.rotation.x = Math.PI / 4;
      deflector.position.set(0, 3.4, 1.8);
      // Solid enclosed Ø18.5mm PLA wire conduit pipe running to rear split face
      const pipe = new THREE.Mesh(new THREE.CylinderGeometry(0.92, 0.92, 4.2, 16), m.pla);
      pipe.rotation.x = Math.PI / 2;
      pipe.position.set(0, 1.4, -1.8);
      // Twin top dovetail rail strips
      for (const sx of [-1, 1]) {
        const rail = new THREE.Mesh(new THREE.BoxGeometry(1.1, 0.55, 6.4), m.pla);
        rail.position.set(sx * 5.7, 6.95, 0);
        g.add(rail);
      }
      // Simulated birdseed level inside hopper (strictly behind camera pod!)
      const seedFill = new THREE.Mesh(new THREE.BoxGeometry(12.2, 6.2, 3.2), m.seed);
      seedFill.position.set(0, -3.2, -1.9);
      g.add(frontPlate, pod, deflector, pipe, seedFill);
      this._registerPart("P1A", g, [0, 3.5, 2.6]);
    }

    // --- P1C: Seamless Rear Electronics Box + 6 mm Air Gap (14.4W x 13.4H x 5.2D) ---
    {
      const g = new THREE.Group();
      const frontAirWall = new THREE.Mesh(new THREE.BoxGeometry(14.4, 13.4, 0.65), m.pla);
      frontAirWall.position.set(0, 0, 2.27);
      const topWall = new THREE.Mesh(new THREE.BoxGeometry(14.4, 0.55, 5.2), m.pla);
      topWall.position.set(0, 6.42, 0);
      for (const sx of [-1, 1]) {
        const sw = new THREE.Mesh(new THREE.BoxGeometry(0.6, 13.4, 5.2), m.pla);
        sw.position.set(sx * 6.9, 0, 0);
        const rail = new THREE.Mesh(new THREE.BoxGeometry(1.1, 0.55, 4.2), m.pla);
        rail.position.set(sx * 5.7, 6.95, 0.2);
        g.add(sw, rail);
      }
      const rearFrame = makeFrameBox(14.4, 13.4, 11.0, 10.6, 0.6, m.pla);
      rearFrame.position.set(0, 0, -2.3);
      g.add(frontAirWall, topWall, rearFrame);
      this._registerPart("P1C", g, [0, 3.5, -3.9]);
    }

    // --- P1B: Lower Base Pedestal & 38° Seed Ramp (14.4W x 4.8H x 13.0D) ---
    {
      const g = new THREE.Group();
      const baseFloor = new THREE.Mesh(new THREE.BoxGeometry(14.4, 1.0, 13.0), m.pla);
      baseFloor.position.y = -1.9;
      for (const sx of [-1, 1]) {
        const sw = new THREE.Mesh(new THREE.BoxGeometry(1.2, 4.8, 13.0), m.pla);
        sw.position.x = sx * 6.6;
        g.add(sw);
      }
      const rearBulk = new THREE.Mesh(new THREE.BoxGeometry(14.4, 4.8, 1.0), m.pla);
      rearBulk.position.z = -6.0;
      const ramp = new THREE.Mesh(new THREE.BoxGeometry(11.4, 0.45, 7.6), m.pla);
      ramp.rotation.x = 0.62;
      ramp.position.set(0, 0.2, 2.5);
      const midDivider = new THREE.Mesh(new THREE.BoxGeometry(12.2, 4.4, 0.6), m.pla);
      midDivider.position.set(0, 0, -1.3);
      g.add(baseFloor, rearBulk, ramp, midDivider);
      this._registerPart("P1B", g, [0, -5.6, 0]);
    }

    // --- P1D: Quick-Detach Washable Seed Tray (13.6W x 3.4H x 7.4D) ---
    {
      const g = new THREE.Group();
      const rim = makeFrameBox(13.6, 7.4, 11.8, 5.6, 3.0, m.pla);
      rim.rotation.x = Math.PI / 2;
      rim.position.y = 0.2;
      // Slotted drainage floor bars
      for (let x = -4.6; x <= 4.6; x += 1.15) {
        const slat = new THREE.Mesh(new THREE.BoxGeometry(0.65, 0.45, 6.2), m.pla);
        slat.position.set(x, -1.3, 0);
        g.add(slat);
      }
      // Reinforced corner boss blocks
      for (const sx of [-1, 1]) {
        const boss = new THREE.Mesh(new THREE.BoxGeometry(1.6, 2.8, 1.4), m.pla);
        boss.position.set(sx * 5.6, 0, 2.8);
        g.add(boss);
      }
      g.add(rim);
      this._registerPart("P1D", g, [0, -6.3, 10.1]);
    }

    // --- P2: Flat-Underside Sliding Rain Roof (18.0W x 21.2D) ---
    {
      const g = new THREE.Group();
      const slab = new THREE.Mesh(new THREE.BoxGeometry(18.0, 0.9, 21.2), m.pla);
      const crown = new THREE.Mesh(new THREE.BoxGeometry(17.6, 0.85, 19.6), m.pla);
      crown.rotation.x = 0.08;
      crown.position.set(0, 0.6, -0.4);
      g.add(slab, crown);
      this._registerPart("P2", g, [0, 10.8, 1.2]);
    }

    // --- P3: Upper Rear Weatherproof Service Door ---
    {
      const g = new THREE.Group();
      const door = new THREE.Mesh(new THREE.BoxGeometry(13.8, 12.2, 0.55), m.pla);
      const rib = makeFrameBox(11.0, 10.4, 10.2, 9.6, 0.2, m.pla);
      rib.position.z = 0.35;
      g.add(door, rib);
      this._registerPart("P3", g, [0, 3.5, -7.1]);
    }

    // --- P4: 18° Angled Camera Shroud & Glare Hood (PLA-CF) ---
    {
      const g = new THREE.Group();
      const flange = makeFrameBox(8.4, 6.4, 5.4, 4.0, 0.6, m.placf);
      const hood = makeFrameBox(6.8, 5.0, 5.2, 3.6, 3.2, m.placf);
      hood.rotation.x = 0.31;
      hood.position.set(0, -0.2, 1.6);
      g.add(flange, hood);
      this._registerPart("P4", g, [0, 2.6, 7.0]);
    }

    // --- P5: Internal Electronics & Battery Sled (PLA-CF) ---
    {
      const g = new THREE.Group();
      const plate = new THREE.Mesh(new THREE.BoxGeometry(9.8, 10.6, 0.35), m.placf);
      for (const sx of [-1, 1]) {
        const rail = new THREE.Mesh(new THREE.BoxGeometry(0.4, 10.2, 2.2), m.placf);
        rail.position.set(sx * 4.7, 0, -1.0);
        g.add(rail);
      }
      g.add(plate);
      this._registerPart("P5", g, [0, 3.5, -3.5]);
    }

    // --- P6: Protective XIAO S3 Camera Holder & USB-C Shield (PLA-CF) ---
    {
      const g = new THREE.Group();
      const plate = makeFrameBox(8.2, 6.2, 5.2, 3.8, 0.35, m.placf);
      const cup = new THREE.Mesh(new THREE.BoxGeometry(3.2, 3.0, 1.6), m.placf);
      cup.position.set(0, 0.4, -0.8);
      const shelf = new THREE.Mesh(new THREE.BoxGeometry(4.2, 1.4, 1.4), m.placf);
      shelf.position.set(0, -1.4, -0.2);
      g.add(plate, cup, shelf);
      this._registerPart("P6", g, [0, 2.6, 6.2]);
    }

    // --- P7: 12 mm Solar Panel Thermal Standoff Rails (×2, PLA-CF) ---
    {
      const g = new THREE.Group();
      for (const sx of [-1, 1]) {
        const rail = new THREE.Mesh(new THREE.BoxGeometry(1.5, 1.2, 14.5), m.placf);
        rail.position.x = sx * 5.1;
        g.add(rail);
      }
      this._registerPart("P7", g, [0, 12.2, 1.2]);
    }

    // --- P8: 3-Piece Hex Perch Core Rod & End Brackets (PLA-CF) ---
    {
      const g = new THREE.Group();
      const rod = new THREE.Mesh(new THREE.CylinderGeometry(0.47, 0.47, 12.2, 6), m.placf);
      rod.rotation.z = Math.PI / 2;
      for (const sx of [-1, 1]) {
        const brk = new THREE.Mesh(new THREE.BoxGeometry(1.5, 1.5, 2.4), m.placf);
        brk.position.set(sx * 5.6, 0, -1.0);
        g.add(brk);
      }
      g.add(rod);
      this._registerPart("P8", g, [0, -5.6, 15.2]);
    }

    // --- P9: Lower Rear Pole / Wall Mount Bracket (PLA-CF) ---
    {
      const g = new THREE.Group();
      const back = new THREE.Mesh(new THREE.BoxGeometry(8.4, 4.2, 0.8), m.placf);
      const block = new THREE.Mesh(new THREE.BoxGeometry(3.4, 4.2, 2.4), m.placf);
      block.position.z = -1.4;
      g.add(back, block);
      this._registerPart("P9", g, [0, -5.6, -6.9]);
    }

    // --- P10: Rear Door Perimeter Compression Gasket (TPU 95A) ---
    {
      const g = makeFrameBox(11.0, 10.4, 10.4, 9.8, 0.28, m.tpuDark);
      this._registerPart("P10", g, [0, 3.5, -6.6]);
    }

    // --- P11: Front Camera Shroud Flange Gasket (TPU 95A) ---
    {
      const g = makeFrameBox(8.4, 6.4, 5.4, 4.0, 0.22, m.tpuDark);
      this._registerPart("P11", g, [0, 2.6, 6.6]);
    }

    // --- P12: AM312 Fresnel Collar & Bottom Drip Grommet (TPU 95A) ---
    {
      const g = new THREE.Group();
      const grom = new THREE.Mesh(new THREE.CylinderGeometry(0.65, 0.65, 0.9, 16), m.tpuDark);
      grom.position.set(-2.4, 0, 0);
      const collar = new THREE.Mesh(new THREE.TorusGeometry(0.55, 0.16, 10, 20), m.tpuDark);
      collar.position.set(-1.0, 9.2, 12.6);
      g.add(grom, collar);
      this._registerPart("P12", g, [0, -8.0, -4.2]);
    }

    // --- P13: Ribbed Anti-Slip Orange Bird Perch Grip Sleeve (TPU 95A) ---
    {
      const g = new THREE.Group();
      const core = new THREE.Mesh(new THREE.CylinderGeometry(0.76, 0.76, 9.6, 18), m.tpuOrange);
      core.rotation.z = Math.PI / 2;
      g.add(core);
      for (let i = 0; i < 12; i++) {
        const a = (i / 12) * Math.PI * 2;
        const rib = new THREE.Mesh(new THREE.CylinderGeometry(0.11, 0.11, 9.4, 8), m.tpuOrange);
        rib.rotation.z = Math.PI / 2;
        rib.position.set(0, Math.cos(a) * 0.76, Math.sin(a) * 0.76);
        g.add(rib);
      }
      this._registerPart("P13", g, [0, -5.6, 15.2]);
    }

    // --- P14A: Base-to-Rear-Box Horizontal Seal Gasket (TPU 95A) ---
    {
      const g = makeFrameBox(11.8, 4.4, 11.2, 3.8, 0.28, m.tpuDark);
      g.rotation.x = Math.PI / 2;
      this._registerPart("P14A", g, [0, -3.2, -3.9]);
    }

    // --- P14B: Wire Conduit Compression O-Ring Seal (TPU 95A) ---
    {
      const g = new THREE.Group();
      const ring = new THREE.Mesh(new THREE.TorusGeometry(0.76, 0.18, 12, 24), m.tpuDark);
      g.add(ring);
      this._registerPart("P14B", g, [0, 4.9, -1.3]);
    }

    // --- OPT1: Front Clear Cast Acrylic Optical Window ---
    {
      const g = new THREE.Group();
      const pane = new THREE.Mesh(new THREE.BoxGeometry(5.5, 4.0, 0.22), m.acrylic);
      pane.rotation.x = 0.31;
      g.add(pane);
      this._registerPart("OPT1", g, [0, 2.3, 9.7]);
    }

    // --- OPT2: Thin VL53L1X Cover Window ---
    {
      const g = new THREE.Group();
      const slip = new THREE.Mesh(new THREE.BoxGeometry(1.2, 0.7, 0.1), m.acrylic);
      slip.rotation.x = 0.31;
      g.add(slip);
      this._registerPart("OPT2", g, [1.0, 1.0, 9.4]);
    }

    // --- OPT3: Twin Side Acrylic Seed-Level Windows ---
    {
      const g = new THREE.Group();
      for (const sx of [-1, 1]) {
        const w = new THREE.Mesh(new THREE.BoxGeometry(0.22, 8.6, 3.8), m.acrylic);
        w.position.x = sx * 7.22;
        g.add(w);
      }
      this._registerPart("OPT3", g, [0, 3.5, 2.4]);
    }

    // --- U1: Seeed Studio XIAO ESP32-S3 Sense + OV2640 Camera Lens ---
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
      g.rotation.x = 0.31;
      this._registerPart("U1", g, [0, 2.8, 6.7]);
    }

    // --- U2: VL53L1X Time-of-Flight Breakout ---
    {
      const g = new THREE.Group();
      const pcb = new THREE.Mesh(new THREE.BoxGeometry(1.3, 1.0, 0.22), m.pcbGreen);
      const chip = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.3, 0.15), m.pcbBlack);
      chip.position.z = 0.16;
      g.add(pcb, chip);
      g.rotation.x = 0.31;
      this._registerPart("U2", g, [1.0, 1.2, 6.9]);
    }

    // --- U3: AM312 Mini PIR Motion Dome ---
    {
      const g = new THREE.Group();
      const pcb = new THREE.Mesh(new THREE.BoxGeometry(1.0, 1.2, 0.2), m.pcbGreen);
      const dome = new THREE.Mesh(new THREE.SphereGeometry(0.52, 16, 12, 0, Math.PI * 2, 0, Math.PI / 2), m.pirWhite);
      dome.rotation.x = Math.PI / 2;
      dome.position.z = 0.1;
      g.add(pcb, dome);
      g.rotation.x = 0.31;
      this._registerPart("U3", g, [-1.0, 1.2, 6.9]);
    }

    // --- U4: Adafruit BQ24074 Solar Charger ---
    {
      const g = new THREE.Group();
      const pcb = new THREE.Mesh(new THREE.BoxGeometry(4.0, 2.8, 0.25), m.pcbBlue);
      const jst = new THREE.Mesh(new THREE.BoxGeometry(0.75, 0.55, 0.5), m.pirWhite);
      jst.position.set(-1.3, -0.8, -0.3);
      const cap = new THREE.Mesh(new THREE.CylinderGeometry(0.45, 0.45, 0.7, 14), m.pcbBlack);
      cap.rotation.x = Math.PI / 2;
      cap.position.set(1.2, 0.5, -0.35);
      g.add(pcb, jst, cap);
      this._registerPart("U4", g, [-1.4, 5.5, -4.1]);
    }

    // --- U5/U6: XC6220 3.3V Low-Iq LDO + TPS22860 Load Switch ---
    {
      const g = new THREE.Group();
      const pcb = new THREE.Mesh(new THREE.BoxGeometry(2.4, 2.2, 0.22), m.pcbGreen);
      const bulkCap = new THREE.Mesh(new THREE.CylinderGeometry(0.4, 0.4, 0.9, 14), m.pcbBlue);
      bulkCap.rotation.x = Math.PI / 2;
      bulkCap.position.set(0.5, 0, -0.45);
      g.add(pcb, bulkCap);
      this._registerPart("U5/U6", g, [2.4, 5.5, -4.1]);
    }

    // --- B1: Dual Protected 18650 Battery Pack + NTC Thermistor ---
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
      this._registerPart("B1", g, [0, 1.0, -4.4]);
    }

    // --- PV1: 6V 5W Monocrystalline ETFE Solar Panel ---
    {
      const g = new THREE.Group();
      const frame = new THREE.Mesh(new THREE.BoxGeometry(13.5, 0.35, 16.5), m.placf);
      const face = new THREE.Mesh(new THREE.BoxGeometry(12.8, 0.1, 15.8), m.solar);
      face.position.y = 0.18;
      g.add(frame, face);
      // Silver busbar grid lines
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
      this._registerPart("PV1", g, [0, 13.0, 1.2]);
    }

    // --- SW1: Glass Magnetic Reed Switch ---
    {
      const g = new THREE.Group();
      const glass = new THREE.Mesh(new THREE.CylinderGeometry(0.14, 0.14, 1.4, 12), m.glass);
      const lead = new THREE.Mesh(new THREE.CylinderGeometry(0.04, 0.04, 2.2, 8), m.steel);
      g.add(glass, lead);
      this._registerPart("SW1", g, [4.2, 6.9, -6.8]);
    }

    // --- ANT1: 2.4 GHz u.FL Wi-Fi Dipole Antenna (on White PLA Sidewall) ---
    {
      const g = new THREE.Group();
      const strip = new THREE.Mesh(new THREE.BoxGeometry(0.15, 3.8, 1.2), m.pcbBlack);
      const trace = new THREE.Mesh(new THREE.BoxGeometry(0.18, 3.2, 0.5), m.brass);
      g.add(strip, trace);
      this._registerPart("ANT1", g, [-6.4, 3.5, -4.0]);
    }

    // --- MSH1: 316 Stainless 100-Mesh Vent Screen ---
    {
      const g = new THREE.Group();
      const disc = new THREE.Mesh(new THREE.CylinderGeometry(0.75, 0.75, 0.12, 18), m.steel);
      g.add(disc);
      this._registerPart("MSH1", g, [2.4, -7.2, -4.2]);
    }

    // --- SCR1: All 30 M3 316 Stainless Socket Cap Screws (Animated Along Bolt Axes!) ---
    {
      const g = new THREE.Group();
      const addScrew = (pos, exp, axis, dir, len = 1.4) => {
        const s = makeM3Screw(m.steel, len, axis, dir);
        s.position.set(...pos);
        g.add(s);
        this.fastenerChildren.push({
          obj: s,
          basePos: new THREE.Vector3(...pos),
          explodeVec: new THREE.Vector3(...exp)
        });
      };
      // 4x Front Camera Shroud M3 screws (+Z)
      for (const sx of [-1, 1]) for (const sy of [-1, 1])
        addScrew([sx * 3.4, 2.6 + sy * 2.4, 7.6], [0, 2.2, 18.5], "z", 1);
      // 6x Rear Service Door M3 screws (-Z)
      for (const sx of [-1, 1]) for (const dy of [-4.7, 0, 4.7])
        addScrew([sx * 6.2, 3.5 + dy, -7.5], [0, 2.2, -19.5], "z", -1);
      // 4x Mid-Join (P1A -> P1C) screws
      for (const sx of [-1, 1]) for (const y of [-1.0, 8.0])
        addScrew([sx * 6.2, y, -1.2], [0, 2.2, -1.5], "z", 1);
      // 4x Base-to-Tower vertical screws (-Y)
      for (const sx of [-1, 1]) for (const sz of [-5.3, 5.1])
        addScrew([sx * 6.0, -8.2, sz], [0, -8.5, 0], "y", -1);
      // 2x Tray Lock screws
      for (const sx of [-1, 1])
        addScrew([sx * 4.8, -6.3, 6.6], [0, -5.2, 6.2], "z", 1);
      // 2x Perch Mounting screws (+Z)
      for (const sx of [-1, 1])
        addScrew([sx * 5.6, -5.6, 15.8], [0, -5.2, 21.0], "z", 1);
      // 4x Lower Pole Bracket screws (-Z)
      for (const sx of [-1, 1]) for (const dy of [-1.1, 1.1])
        addScrew([sx * 2.8, -5.6 + dy, -7.5], [0, -5.2, -12.5], "z", -1);
      // 4x Solar Standoff screws (+Y)
      for (const sx of [-1, 1]) for (const sz of [-5.8, 5.8])
        addScrew([sx * 5.1, 12.8, 1.2 + sz], [0, 17.5, 0], "y", 1);

      this._registerPart("SCR1", g, [0, 0, 0]);
    }

    // --- INS1: All 30 M3 × 5.7 mm Knurled Brass Heat-Set Inserts ---
    {
      const g = new THREE.Group();
      const addIns = (pos, exp, axis) => {
        const ins = makeBrassInsert(m.brass, axis);
        ins.position.set(...pos);
        g.add(ins);
        this.fastenerChildren.push({
          obj: ins,
          basePos: new THREE.Vector3(...pos),
          explodeVec: new THREE.Vector3(...exp)
        });
      };
      for (const sx of [-1, 1]) for (const sy of [-1, 1])
        addIns([sx * 3.4, 2.6 + sy * 2.4, 6.2], [0, 2.2, 4.2], "z");
      for (const sx of [-1, 1]) for (const dy of [-4.7, 0, 4.7])
        addIns([sx * 6.2, 3.5 + dy, -6.2], [0, 2.2, -6.5], "z");
      for (const sx of [-1, 1]) for (const y of [-1.0, 8.0])
        addIns([sx * 6.2, y, -1.6], [0, 2.2, -3.5], "z");
      for (const sx of [-1, 1])
        addIns([sx * 6.0, -3.1, 5.1], [0, 0.5, 2.2], "y");
      for (const sx of [-1, 1])
        addIns([sx * 6.0, -3.1, -5.3], [0, 0.5, -4.5], "y");
      for (const sx of [-1, 1])
        addIns([sx * 5.6, -5.6, 13.6], [0, -5.2, 11.2], "z");
      for (const sx of [-1, 1]) for (const dy of [-1.1, 1.1])
        addIns([sx * 2.8, -5.6 + dy, -6.2], [0, -5.2, -2.5], "z");
      for (const sx of [-1, 1]) for (const sz of [-5.8, 5.8])
        addIns([sx * 5.1, 11.3, 1.2 + sz], [0, 12.8, 0], "y");

      this._registerPart("INS1", g, [0, 0, 0]);
    }
  }

  _buildUI() {
    // Material Category Filter Chips
    const cats = ["All", "PLA", "PLA-CF", "TPU", "Acrylic", "Electronics", "Fasteners"];
    const catBar = this.mountEl.querySelector("#cad-cat-pills");
    catBar.innerHTML = cats
      .map(
        (c) =>
          `<button class="cad-chip ${c === "All" ? "active" : ""}" data-cat="${c}">${c}</button>`
      )
      .join("");
    catBar.addEventListener("click", (e) => {
      const btn = e.target.closest("[data-cat]");
      if (!btn) return;
      this.setCategoryFilter(btn.dataset.cat);
    });

    // Clickable Part Directory List
    this._renderPartList();

    // Explode Slider + Toggle Button
    const slider = this.mountEl.querySelector("#cad-explode-slider");
    const btnExplode = this.mountEl.querySelector("#cad-btn-explode");
    slider.addEventListener("input", () => {
      this.explodeTarget = parseInt(slider.value, 10) / 100;
      btnExplode.textContent = this.explodeTarget > 0.5 ? "🧲 Assemble" : "💥 Explode View";
    });
    btnExplode.addEventListener("click", () => {
      const next = this.explodeTarget > 0.5 ? 0 : 1;
      this.explodeTarget = next;
      slider.value = Math.round(next * 100);
      btnExplode.textContent = next > 0.5 ? "🧲 Assemble" : "💥 Explode View";
    });

    // Toggles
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
      this.camera.position.set(24, 15, 30);
      this.controls.target.set(0, 1.0, 0);
      this.selectPart(null);
    });
  }

  _renderPartList() {
    const list = this.mountEl.querySelector("#cad-part-list");
    const items = PARTS_META.filter(
      (p) => this.activeCategory === "All" || p.category === this.activeCategory
    );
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
      card.innerHTML = `<div class="cad-anno-empty">Click any 3D component (or select from the list) to inspect its material, Bambu P2S spec, and engineering purpose.</div>`;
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

      entry.pinEl.classList.toggle("selected", isSelected);
      entry.pinEl.style.opacity = !catMatch ? "0.15" : isSelected ? "1" : "0.88";

      for (const mesh of entry.meshes) {
        const mat = mesh.material;
        const isShellXray = this.xray && entry.meta.category === "PLA" && !isSelected;
        if (isSelected) {
          mat.emissive?.setHex(0xd14d2f);
          mat.emissiveIntensity = 0.42;
          mat.transparent = mesh.userData.origTransparent;
          mat.opacity = mesh.userData.origOpacity;
        } else {
          mat.emissive?.setHex(0x000000);
          mat.emissiveIntensity = 0;
          if (dimOthers || isShellXray) {
            mat.transparent = true;
            mat.opacity = isShellXray ? 0.18 : 0.14;
          } else {
            mat.transparent = mesh.userData.origTransparent;
            mat.opacity = mesh.userData.origOpacity;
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
      if (Math.hypot(e.clientX - downX, e.clientY - downY) > 6) return; // Ignore orbit drag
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
    const tick = () => {
      if (!this.running) return;
      this.rafId = requestAnimationFrame(tick);

      // Smooth spring interpolation for Assemble <-> Explode
      this.explodeCurrent += (this.explodeTarget - this.explodeCurrent) * 0.1;
      for (const entry of this.partEntries) {
        if (!entry.meta.isFastenerGroup && !entry.meta.isInsertGroup) {
          entry.group.position.copy(entry.basePos).addScaledVector(entry.explodeVec, this.explodeCurrent);
        }
      }
      for (const f of this.fastenerChildren) {
        f.obj.position.copy(f.basePos).addScaledVector(f.explodeVec, this.explodeCurrent);
      }

      if (this.autoSpin) {
        this.root.rotation.y += 0.005;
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
      if (entry.meta.isFastenerGroup || entry.meta.isInsertGroup) {
        entry.pinEl.style.display = "none";
        continue;
      }
      // Show all pins cleanly when exploded > 15% or when selected/filtered
      const visible =
        this.explodeCurrent > 0.18 ||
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
  }

  pause() {
    this.running = false;
    if (this.rafId) cancelAnimationFrame(this.rafId);
  }
}
