import SwiftUI
import SceneKit

struct CADPartMeta: Identifiable, Hashable {
    let id: String
    let name: String
    let category: String
    let spec: String
    let explode: SIMD3<Float>
    let purpose: String

    var categoryColor: Color {
        switch category {
        case "Bird": return Color(hex: 0xD14D2F)
        case "PLA": return Color(hex: 0xECE7DA)
        case "PLA-CF": return Color(hex: 0x4A525C)
        case "TPU": return Color(hex: 0xE86445)
        case "Acrylic": return Color(hex: 0x9EE7FF)
        case "Electronics": return Color(hex: 0x25A168)
        case "Fasteners": return Color(hex: 0xD4A438)
        default: return .white
        }
    }

    static let allParts: [CADPartMeta] = [
        // --- 3D Perched Bird Model ---
        CADPartMeta(
            id: "BIRD1",
            name: "Northern Cardinal (3D Perched Songbird)",
            category: "Bird",
            spec: "Cardinalis cardinalis · Focal Target @ 220 mm",
            explode: SIMD3(0, 3.6, 21.8),
            purpose: "Full-scale stylized Northern Cardinal perched on the ribbed terracotta TPU perch at the exact 220 mm OV2640 sharp-focus distance and VL53L1X 4×4 laser ROI centerline."
        ),
        // --- PLA (Matte Ivory) ---
        CADPartMeta(id: "P1A", name: "Upper-Front Hopper & Sealed Dry Camera Pod", category: "PLA", spec: "Matte Ivory PLA · <4h 35m (P2S, Zero Supports)", explode: SIMD3(0, 2.2, 2.2), purpose: "Stepped sealed dry camera pod (84×64 mm front flange stepping to 61 mm housing for +25 mm wider seed channels), 45° seed deflector & bottom keel, teardrop wire conduit, and top-loading acrylic window tracks."),
        CADPartMeta(id: "P1C", name: "Seamless Rear Electronics Box + 6 mm Air Gap", category: "PLA", spec: "Matte Ivory PLA · <3h 45m (P2S, Zero Supports)", explode: SIMD3(0, 2.2, -4.5), purpose: "1-piece seamless rear cavity isolating the battery and charger from rain and midday heat via a 6 mm vertical thermal air-gap barrier and proud top dovetail roof rails."),
        CADPartMeta(id: "P1B", name: "Lower Base Pedestal & 38° Seed Ramp", category: "PLA", spec: "Matte Ivory PLA · <4h 35m (P2S, Zero Supports)", explode: SIMD3(0, -5.2, 0), purpose: "Weight-optimized vaulted lower base with an internal 38° gravity chute that empties 100% of seeds forward and anchors the rear pole bracket strictly below the service door."),
        CADPartMeta(id: "P1D", name: "Quick-Detach Washable Seed Tray", category: "PLA", spec: "Matte Ivory PLA · ~1h 45m (P2S, Zero Supports)", explode: SIMD3(0, -5.2, 8.8), purpose: "Slotted storm-drainage feeding basin with rear dovetail hooks and reinforced corner M3 bosses — detaches in seconds for sink washing."),
        CADPartMeta(id: "P2", name: "Slim-Eave Sliding Rain Roof", category: "PLA", spec: "Matte Ivory PLA · <3h 45m (P2S, Zero Supports)", explode: SIMD3(0, 11.0, 0), purpose: "Bridges P1A and P1C on captive dovetail tracks with a built-in front stop for tool-free top seed refills; slim eaves + underside drip-break groove shed heavy rain."),
        CADPartMeta(id: "P3", name: "Upper Rear Weatherproof Service Door", category: "PLA", spec: "Matte Ivory PLA · ~1h 30m (P2S, Zero Supports)", explode: SIMD3(0, 2.2, -16.5), purpose: "Clamps against the P10 TPU gasket via 6 M3 stainless screws; features a blind 1.8 mm internal pocket for magnet-triggered BLE pairing with zero holes."),
        // --- PLA-CF (Matte Black) ---
        CADPartMeta(id: "P4", name: "18° Angled Camera Shroud & Glare Hood", category: "PLA-CF", spec: "Matte Black PLA-CF · Rigid, Non-Reflective", explode: SIMD3(0, 2.2, 13.5), purpose: "Light-absorbing matte hood pitched 18° downward for eye-level bird portraits; clamps the clear acrylic optical window and shields lens from rain streaks."),
        CADPartMeta(id: "P5", name: "Internal Electronics & Dual-18650 Sled", category: "PLA-CF", spec: "Matte Black PLA-CF · High-Modulus Sled", explode: SIMD3(0, 2.2, -9.5), purpose: "Slides cleanly into the rear dry bay carrying the BQ24074 charger, 3.3V LDO/load switch, and 7,000 mAh battery pack without thermal creep."),
        CADPartMeta(id: "P6", name: "Protective XIAO S3 Camera Holder & Shield", category: "PLA-CF", spec: "Matte Black PLA-CF · Includes USB-C Slot", explode: SIMD3(0, 2.2, 6.2), purpose: "Precision PCB cradle centering the OV2640 lens, VL53L1X ToF, and AM312 PIR at 18° with rear protection and a 13×8 mm USB-C cable relief slot."),
        CADPartMeta(id: "P7", name: "12 mm Solar Panel Thermal Standoff Rails (×2)", category: "PLA-CF", spec: "Matte Black PLA-CF · Convective Gap", explode: SIMD3(0, 15.2, 0), purpose: "Elevates the dark 65–75°C solar panel 12 mm off the Matte Ivory PLA roof so airflow prevents summer heat deflection."),
        CADPartMeta(id: "P8", name: "3-Piece Perch Hex Core Rod & End Brackets", category: "PLA-CF", spec: "Matte Black PLA-CF · Squirrel-Proof Spine", explode: SIMD3(0, -5.2, 15.0), purpose: "Straight Ø9.5 mm hexagonal core rod + twin bolt-on end clevis brackets — allows the TPU grip sleeve to slide on cleanly while preventing creep/sag."),
        CADPartMeta(id: "P9", name: "Lower Rear Universal Pole / Wall Bracket", category: "PLA-CF", spec: "Matte Black PLA-CF · 5 Walls / 40% Infill", explode: SIMD3(0, -5.2, -9.0), purpose: "Bolts onto P1B strictly below the service door with a V-notch and hose-clamp slots for 1\"–2\" steel poles, letting you open the rear bay while mounted."),
        // --- TPU 95A ---
        CADPartMeta(id: "P10", name: "Rear Door Perimeter Compression Gasket", category: "TPU", spec: "Charcoal TPU 95A · ~24% Compression", explode: SIMD3(0, 2.2, -13.0), purpose: "Seats inside P1C's recessed groove and compresses against P3's raised bead for IP54–IP65 rain protection."),
        CADPartMeta(id: "P11", name: "Front Camera Shroud Flange Gasket", category: "TPU", spec: "Charcoal TPU 95A · 2.0 mm Seal", explode: SIMD3(0, 2.2, 10.6), purpose: "Waterproofs the mating seam between the angled PLA-CF camera shroud (P4) and the ivory dry camera pod (P1A)."),
        CADPartMeta(id: "P12", name: "AM312 Fresnel Collar & Bottom Drip Grommet", category: "TPU", spec: "Charcoal TPU 95A · Dual Seals", explode: SIMD3(0, -7.8, -3.5), purpose: "Seals around the exposed AM312 PIR Fresnel dome and strain-relieves bottom-entry cables with a drip loop."),
        CADPartMeta(id: "P13", name: "Ribbed Anti-Slip Bird Perch Grip Sleeve", category: "TPU", spec: "Terracotta Orange TPU 95A · 12 Flutes", explode: SIMD3(0, -5.2, 18.2), purpose: "Textured Ø16.5 mm ergonomic grip sleeve sliding over the P8 hex spine — gives small songbirds secure claw traction in wet weather."),
        CADPartMeta(id: "P14A", name: "Base-to-Rear-Box Horizontal Seal Gasket", category: "TPU", spec: "Charcoal TPU 95A · Horizontal Joint Seal", explode: SIMD3(0, -1.6, -3.5), purpose: "Waterproofs the modular split between P1C rear electronics box and P1B lower pedestal."),
        CADPartMeta(id: "P14B", name: "Wire Conduit Compression O-Ring Seal", category: "TPU", spec: "Charcoal TPU 95A · Ø19/12 mm Collar", explode: SIMD3(0, 2.2, -1.2), purpose: "Seals the enclosed Ø12 mm wire conduit crossing from P1A's dry camera pod into P1C's rear electronics bay."),
        // --- Acrylic ---
        CADPartMeta(id: "OPT1", name: "Clear Cast Acrylic Camera Optical Window", category: "Acrylic", spec: "55 × 40 × 2.0 mm Clear Cast PMMA", explode: SIMD3(0, 2.2, 16.5), purpose: "Shields the refocused OV2640 lens from rain streaks and pecking with >92% light transmission."),
        CADPartMeta(id: "OPT2", name: "VL53L1X Thin ToF Optical Cover Window", category: "Acrylic", spec: "12 × 8 × 0.5 mm 940 nm Clear Cover", explode: SIMD3(0, 1.3, 16.5), purpose: "Ultra-thin 940 nm-transparent cover glass protecting the laser Time-of-Flight sensor."),
        CADPartMeta(id: "OPT3", name: "Side Acrylic Seed-Level Windows (×2)", category: "Acrylic", spec: "2× 38 × 86 × 2.0 mm Clear Cast PMMA", explode: SIMD3(5.2, 2.2, 2.2), purpose: "Lets you check remaining sunflower seed level at a glance from either side of the yard."),
        // --- Electronics ---
        CADPartMeta(id: "U1", name: "Seeed Studio XIAO ESP32-S3 Sense + OV2640", category: "Electronics", spec: "ESP32-S3R8 · 8 MB PSRAM · 8 MB Flash", explode: SIMD3(0, 2.2, 8.5), purpose: "Main Wi-Fi/BLE brain and 1024×768 camera (refocused to 220 mm); uses SCCB software standby in deep sleep and dual-slot OTA."),
        CADPartMeta(id: "U2", name: "VL53L1X Time-of-Flight Distance Sensor", category: "Electronics", spec: "940 nm Laser · 4×4 Narrow Perch ROI", explode: SIMD3(1.5, 1.4, 9.2), purpose: "Verifies a bird is strictly on the perch (120–320 mm) before turning on Wi-Fi."),
        CADPartMeta(id: "U3", name: "AM312 Mini PIR Motion Sensor", category: "Electronics", spec: "15 µA Quiescent · EXT1 Hardware Wake", explode: SIMD3(-1.5, 1.4, 9.2), purpose: "Ultra-low-power passive infrared wake trigger that snaps the ESP32-S3 out of deep sleep when a warm bird lands."),
        CADPartMeta(id: "U4", name: "Adafruit BQ24074 Solar Li-Ion Charger", category: "Electronics", spec: "4.4V MPPT-like Reg · <50 µA Iq · NTC", explode: SIMD3(0, 3.6, -10.8), purpose: "Harvests 6V solar power with dynamic power path and 10 kΩ NTC cold-temperature cutoff."),
        CADPartMeta(id: "U5/U6", name: "XC6220 3.3V Low-Iq LDO + TPS22860 Switch", category: "Electronics", spec: "8 µA LDO + 10 nA High-Side Load Switch", explode: SIMD3(2.4, 3.6, -10.8), purpose: "Cuts 100% of power to the ToF sensor, I2C pull-ups, and VBAT divider during deep sleep."),
        CADPartMeta(id: "B1", name: "Dual Protected 18650 Battery Pack + NTC", category: "Electronics", spec: "2× 3500 mAh Parallel (7,000 mAh / 25.9 Wh)", explode: SIMD3(0, 0.2, -10.8), purpose: "Provides ~118 days of zero-sun autonomy with cold-weather lithium protection."),
        CADPartMeta(id: "PV1", name: "6V 5W Monocrystalline ETFE Solar Panel", category: "Electronics", spec: "165 × 135 × 3 mm · IP65 Waterproof", explode: SIMD3(0, 19.2, 0), purpose: "Delivers >17× daily winter energy surplus; elevated 12 mm on PLA-CF rails to prevent summer roof warp."),
        CADPartMeta(id: "SW1", name: "Glass Magnetic Reed Switch", category: "Electronics", spec: "2 × 14 mm NO · EXT0 Deep-Sleep Wake", explode: SIMD3(3.2, 5.2, -14.8), purpose: "Mounted inside rear door's sealed blind pocket — hold magnet 3s to trigger BLE/SoftAP pairing."),
        CADPartMeta(id: "ANT1", name: "2.4 GHz u.FL (IPEX) Wi-Fi Dipole Antenna", category: "Electronics", spec: "Adhesive External Dipole on White PLA", explode: SIMD3(-5.8, 2.2, -4.5), purpose: "Mounted on Matte White PLA inner sidewall away from PLA-CF for +8 to +12 dB stronger yard Wi-Fi range."),
        CADPartMeta(id: "MSH1", name: "316 Stainless 100-Mesh Vent Screen", category: "Electronics", spec: "25 × 25 mm Insect & Pressure Breather", explode: SIMD3(2.4, -7.8, -3.5), purpose: "Covers the downward labyrinth breather port to equalize pressure without admitting rain or wasps."),
        // --- Fasteners ---
        CADPartMeta(id: "SCR1", name: "M3 316 Stainless Socket Cap Screws (×30)", category: "Fasteners", spec: "Marine-Grade A4 Stainless (M3×10 / 16 / 20)", explode: SIMD3(0, 0, 0), purpose: "Corrosion-proof mechanical clamping across all modular splits, optical hood, perch, solar rails, pole bracket, and rear door."),
        CADPartMeta(id: "INS1", name: "M3 × 5.7 mm Knurled Brass Heat-Set Inserts (×30)", category: "Fasteners", spec: "OD 4.6 mm Seated in ≥11.5 mm Solid Bosses", explode: SIMD3(0, 0, 0), purpose: "Heat-set into reinforced corner bosses for durable, repeatable metal-to-metal screw threads.")
    ]
}

struct Feeder3DShowcaseView: View {
    @EnvironmentObject var store: AvianLensStore

    @State private var explodeAmount: Double = 0.0
    @State private var xrayEnabled: Bool = false
    @State private var autoSpin: Bool = true
    @State private var showBird: Bool = true
    @State private var activeCategory: String = "All"
    @State private var selectedPartId: String? = "BIRD1"
    @State private var resetTrigger: Int = 0
    @State private var showPartDrawer: Bool = false

    private let categories = ["All", "Bird", "PLA", "PLA-CF", "TPU", "Acrylic", "Electronics", "Fasteners"]

    var body: some View {
        ZStack {
            Color(hex: 0x101D1A).ignoresSafeArea()

            VStack(spacing: 0) {
                // Top Bar
                HStack(spacing: 10) {
                    Button {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
                            store.is3DShowcaseOpen = false
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "chevron.left")
                            Text("Sanctuary")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.12))
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text("AvianLens S3 — 3D Assembly & Bird")
                            .font(SanctuaryFont.serif(15.5, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text("Drag to orbit · Pinch to zoom · Tap any part or the Cardinal")
                            .font(.system(size: 11))
                            .foregroundColor(Color(hex: 0x96B2AA))
                            .lineLimit(1)
                    }

                    Spacer()

                    Button {
                        showPartDrawer.toggle()
                    } label: {
                        Image(systemName: "list.bullet.rectangle.portrait")
                            .font(.system(size: 15, weight: .bold))
                            .frame(width: 34, height: 34)
                            .background(showPartDrawer ? Color(hex: 0xD14D2F) : Color.white.opacity(0.12))
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color(hex: 0x0B1815))
                .overlay(Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1), alignment: .bottom)

                // Quick Control Chips Row
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ctrlChip(
                            label: explodeAmount > 0.5 ? "🧲 Assemble" : "💥 Explode",
                            active: explodeAmount > 0.5
                        ) {
                            withAnimation(.easeInOut(duration: 0.35)) {
                                explodeAmount = explodeAmount > 0.5 ? 0.0 : 1.0
                            }
                        }
                        ctrlChip(label: "🐦 Bird", active: showBird) {
                            showBird.toggle()
                        }
                        ctrlChip(label: "👁️ X-Ray", active: xrayEnabled) {
                            xrayEnabled.toggle()
                        }
                        ctrlChip(label: "🔄 Spin", active: autoSpin) {
                            autoSpin.toggle()
                        }
                        ctrlChip(label: "⌖ Reset", active: false) {
                            resetTrigger += 1
                            selectedPartId = nil
                            activeCategory = "All"
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .background(Color(hex: 0x0E1D19))

                // Interactive SceneKit 3D Viewport
                ZStack(alignment: .bottom) {
                    FeederSceneKitView(
                        explodeAmount: explodeAmount,
                        xrayEnabled: xrayEnabled,
                        autoSpin: autoSpin,
                        showBird: showBird,
                        activeCategory: activeCategory,
                        selectedPartId: $selectedPartId,
                        resetTrigger: resetTrigger
                    )
                    .ignoresSafeArea(edges: .horizontal)

                    // Floating Engineering Annotation Card for Selected Part (or Cardinal!)
                    if let pid = selectedPartId, let meta = CADPartMeta.allParts.first(where: { $0.id == pid }) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text(meta.category)
                                    .font(.system(size: 10.5, weight: .heavy))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(meta.categoryColor)
                                    .foregroundColor((meta.category == "PLA" || meta.category == "Acrylic" || meta.category == "Fasteners") ? .black : .white)
                                    .clipShape(Capsule())

                                Text(meta.id)
                                    .font(.system(size: 12, weight: .heavy))
                                    .foregroundColor(Color(hex: 0xF5C26B))

                                Spacer()

                                Button {
                                    selectedPartId = nil
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(Color(hex: 0xA8C0B9))
                                }
                            }

                            Text(meta.name)
                                .font(SanctuaryFont.serif(15.5, weight: .bold))
                                .foregroundColor(.white)

                            Text(meta.spec)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(Color(hex: 0xE89B2D))

                            Text(meta.purpose)
                                .font(.system(size: 12))
                                .foregroundColor(Color(hex: 0xD7E5E0))
                                .lineLimit(3)
                        }
                        .padding(13)
                        .background(Color(hex: 0x162925, alpha: 0.94))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.14), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .padding(.horizontal, 12)
                        .padding(.bottom, 10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Optional Part Catalog Drawer
                if showPartDrawer {
                    VStack(spacing: 8) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(categories, id: \.self) { cat in
                                    Button(cat) {
                                        activeCategory = cat
                                    }
                                    .font(.system(size: 11.5, weight: .bold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(activeCategory == cat ? Color(hex: 0xD14D2F) : Color.white.opacity(0.09))
                                    .foregroundColor(.white)
                                    .clipShape(Capsule())
                                }
                            }
                            .padding(.horizontal, 12)
                        }

                        ScrollView {
                            LazyVStack(spacing: 5) {
                                ForEach(CADPartMeta.allParts.filter { activeCategory == "All" || $0.category == activeCategory }) { part in
                                    Button {
                                        selectedPartId = part.id
                                    } label: {
                                        HStack(spacing: 8) {
                                            Circle().fill(part.categoryColor).frame(width: 9, height: 9)
                                            Text(part.id)
                                                .font(.system(size: 11, weight: .heavy))
                                                .foregroundColor(Color(hex: 0xF5C26B))
                                                .frame(width: 44, alignment: .leading)
                                            Text(part.name)
                                                .font(.system(size: 12))
                                                .foregroundColor(Color(hex: 0xE8EFEA))
                                                .lineLimit(1)
                                            Spacer()
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                        .background(selectedPartId == part.id ? Color(hex: 0xD14D2F).opacity(0.28) : Color.white.opacity(0.05))
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                }
                            }
                            .padding(.horizontal, 12)
                        }
                        .frame(height: 168)
                    }
                    .padding(.vertical, 10)
                    .background(Color(hex: 0x142521))
                    .overlay(Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1), alignment: .top)
                }

                // Bottom Explode Assembly Slider Bar
                HStack(spacing: 10) {
                    Text("Assembled")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(Color(hex: 0xBFD4CE))
                    Slider(value: $explodeAmount, in: 0...1)
                        .tint(Color(hex: 0xD14D2F))
                    Text("Exploded")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(Color(hex: 0xBFD4CE))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(hex: 0x0B1815).ignoresSafeArea(edges: .bottom))
                .overlay(Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1), alignment: .top)
            }
        }
    }

    private func ctrlChip(label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(active ? Color(hex: 0xD14D2F) : Color.white.opacity(0.11))
                .foregroundColor(.white)
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(active ? Color(hex: 0xD14D2F) : Color.white.opacity(0.16), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }
    }
}

// MARK: - Native SceneKit 3D Assembly & Perched Cardinal Builder

struct FeederSceneKitView: UIViewRepresentable {
    let explodeAmount: Double
    let xrayEnabled: Bool
    let autoSpin: Bool
    let showBird: Bool
    let activeCategory: String
    @Binding var selectedPartId: String?
    let resetTrigger: Int

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.backgroundColor = UIColor(red: 0.063, green: 0.114, blue: 0.102, alpha: 1.0)
        scnView.allowsCameraControl = true
        scnView.autoenablesDefaultLighting = false
        scnView.antialiasingMode = .multisampling4X

        let scene = SCNScene()
        scnView.scene = scene
        context.coordinator.setupScene(scene: scene, view: scnView)

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        scnView.addGestureRecognizer(tap)
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.applyState(
            explode: Float(explodeAmount),
            xray: xrayEnabled,
            spin: autoSpin,
            showBird: showBird,
            category: activeCategory,
            selectedId: selectedPartId,
            resetTrigger: resetTrigger,
            view: uiView
        )
    }

    final class Coordinator: NSObject {
        var parent: FeederSceneKitView
        private var rootNode = SCNNode()
        private var cameraNode = SCNNode()
        private var partEntries: [(meta: CADPartMeta, node: SCNNode, basePos: SIMD3<Float>, origAlpha: CGFloat)] = []
        private var fastenerEntries: [(node: SCNNode, basePos: SIMD3<Float>, explode: SIMD3<Float>)] = []
        private var birdNode: SCNNode?
        private var lastResetTrigger = 0
        private var isSpinning = false

        init(parent: FeederSceneKitView) {
            self.parent = parent
        }

        func setupScene(scene: SCNScene, view: SCNView) {
            // Camera
            let cam = SCNCamera()
            cam.fieldOfView = 40
            cam.zNear = 0.5
            cam.zFar = 400
            cameraNode.camera = cam
            cameraNode.position = SCNVector3(24, 14, 34)
            cameraNode.look(at: SCNVector3(0, 0.5, 2))
            scene.rootNode.addChildNode(cameraNode)
            view.pointOfView = cameraNode

            // Studio Lighting
            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.color = UIColor(white: 0.55, alpha: 1)
            scene.rootNode.addChildNode(ambient)

            let key = SCNNode()
            key.light = SCNLight()
            key.light?.type = .directional
            key.light?.intensity = 1150
            key.light?.color = UIColor(red: 1.0, green: 0.97, blue: 0.92, alpha: 1.0)
            key.position = SCNVector3(22, 32, 26)
            key.look(at: SCNVector3Zero)
            scene.rootNode.addChildNode(key)

            let rim = SCNNode()
            rim.light = SCNLight()
            rim.light?.type = .directional
            rim.light?.intensity = 520
            rim.light?.color = UIColor(red: 0.49, green: 0.78, blue: 0.71, alpha: 1.0)
            rim.position = SCNVector3(-24, 14, -22)
            rim.look(at: SCNVector3Zero)
            scene.rootNode.addChildNode(rim)

            // Reference Floor Ring
            let floorDisk = SCNCylinder(radius: 24, height: 0.12)
            floorDisk.firstMaterial?.diffuse.contents = UIColor(red: 0.09, green: 0.17, blue: 0.15, alpha: 1.0)
            floorDisk.firstMaterial?.roughness.contents = 0.85
            let floorNode = SCNNode(geometry: floorDisk)
            floorNode.position = SCNVector3(0, -10.8, 0)
            scene.rootNode.addChildNode(floorNode)

            rootNode.position = SCNVector3(0, -1.0, 0)
            scene.rootNode.addChildNode(rootNode)

            buildAllParts()
        }

        private func mat(_ hex: UInt32, roughness: CGFloat = 0.6, metalness: CGFloat = 0.08, alpha: CGFloat = 1.0) -> SCNMaterial {
            let m = SCNMaterial()
            let r = CGFloat((hex >> 16) & 0xFF) / 255.0
            let g = CGFloat((hex >> 8) & 0xFF) / 255.0
            let b = CGFloat(hex & 0xFF) / 255.0
            m.lightingModel = .physicallyBased
            m.diffuse.contents = UIColor(red: r, green: g, blue: b, alpha: alpha)
            m.roughness.contents = roughness
            m.metalness.contents = metalness
            m.transparency = alpha
            return m
        }

        private func box(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ m: SCNMaterial, pos: SIMD3<Float> = .zero, rotX: Float = 0, rotY: Float = 0, rotZ: Float = 0) -> SCNNode {
            let geom = SCNBox(width: w, height: h, length: d, chamferRadius: min(w, h, d) * 0.06)
            geom.firstMaterial = m.copy() as? SCNMaterial
            let n = SCNNode(geometry: geom)
            n.position = SCNVector3(pos.x, pos.y, pos.z)
            n.eulerAngles = SCNVector3(rotX, rotY, rotZ)
            return n
        }

        private func frameBox(outerW: CGFloat, outerH: CGFloat, innerW: CGFloat, innerH: CGFloat, depth: CGFloat, _ m: SCNMaterial) -> SCNNode {
            let g = SCNNode()
            let sideW = (outerW - innerW) / 2
            let topH = (outerH - innerH) / 2
            g.addChildNode(box(outerW, topH, depth, m, pos: SIMD3(0, Float((outerH - topH) / 2), 0)))
            g.addChildNode(box(outerW, topH, depth, m, pos: SIMD3(0, -Float((outerH - topH) / 2), 0)))
            g.addChildNode(box(sideW, innerH, depth, m, pos: SIMD3(-Float((outerW - sideW) / 2), 0, 0)))
            g.addChildNode(box(sideW, innerH, depth, m, pos: SIMD3(Float((outerW - sideW) / 2), 0, 0)))
            return g
        }

        private func registerPart(_ id: String, node: SCNNode, basePos: SIMD3<Float>, origAlpha: CGFloat = 1.0) {
            guard let meta = CADPartMeta.allParts.first(where: { $0.id == id }) else { return }
            node.name = id
            node.position = SCNVector3(basePos.x, basePos.y, basePos.z)
            node.enumerateChildNodes { child, _ in
                child.name = id
            }
            rootNode.addChildNode(node)
            partEntries.append((meta, node, basePos, origAlpha))
        }

        private func buildAllParts() {
            let pla = mat(0xECE8DC, roughness: 0.68, metalness: 0.04)
            let placf = mat(0x25292E, roughness: 0.52, metalness: 0.22)
            let tpuDark = mat(0x3A3F45, roughness: 0.85, metalness: 0.02)
            let tpuOrange = mat(0xD95636, roughness: 0.72, metalness: 0.04)
            let acrylic = mat(0xB8ECFF, roughness: 0.08, metalness: 0.05, alpha: 0.42)
            let pcbGreen = mat(0x1B6E44, roughness: 0.45, metalness: 0.15)
            let pcbBlack = mat(0x161A1D, roughness: 0.4, metalness: 0.22)
            let pcbBlue = mat(0x1B4B7A, roughness: 0.42, metalness: 0.18)
            let solar = mat(0x111822, roughness: 0.22, metalness: 0.5)
            let cell = mat(0x4CA683, roughness: 0.35, metalness: 0.2)
            let steel = mat(0xD4DBE0, roughness: 0.25, metalness: 0.88)
            let brass = mat(0xD4A438, roughness: 0.3, metalness: 0.85)
            let seed = mat(0x6F593B, roughness: 0.92, metalness: 0.0)
            let pirWhite = mat(0xF4F2EB, roughness: 0.5, metalness: 0.0)

            // --- BIRD1: Stylized 3D Perched Northern Cardinal on the Perch! ---
            do {
                let bird = buildNorthernCardinalNode()
                birdNode = bird
                registerPart("BIRD1", node: bird, basePos: SIMD3(0, -3.55, 15.2))
            }

            // --- P1A: Upper-Front Hopper + Sealed Dry Camera Pod ---
            do {
                let g = SCNNode()
                let fp = frameBox(outerW: 14.4, outerH: 13.4, innerW: 5.4, innerH: 4.0, depth: 0.5, pla)
                fp.position = SCNVector3(0, 0, 3.65)
                g.addChildNode(fp)
                for sx: Float in [-1, 1] {
                    let side = frameBox(outerW: 7.8, outerH: 13.4, innerW: 3.4, innerH: 8.2, depth: 0.45, pla)
                    side.eulerAngles = SCNVector3(0, Float.pi / 2, 0)
                    side.position = SCNVector3(sx * 6.97, 0, 0)
                    g.addChildNode(side)
                }
                g.addChildNode(box(8.4, 6.2, 3.8, pla, pos: SIMD3(0, -0.9, 1.7)))
                g.addChildNode(box(8.4, 0.4, 4.6, pla, pos: SIMD3(0, 3.4, 1.8), rotX: Float.pi / 4))
                let pipe = SCNNode(geometry: SCNCylinder(radius: 0.92, height: 4.2))
                pipe.geometry?.firstMaterial = pla.copy() as? SCNMaterial
                pipe.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                pipe.position = SCNVector3(0, 1.4, -1.8)
                g.addChildNode(pipe)
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(1.1, 0.55, 6.4, pla, pos: SIMD3(sx * 5.7, 6.95, 0)))
                }
                g.addChildNode(box(12.2, 6.2, 3.2, seed, pos: SIMD3(0, -3.2, -1.9)))
                registerPart("P1A", node: g, basePos: SIMD3(0, 3.5, 2.6))
            }

            // --- P1C: Seamless Rear Electronics Box ---
            do {
                let g = SCNNode()
                g.addChildNode(box(14.4, 13.4, 0.65, pla, pos: SIMD3(0, 0, 2.27)))
                g.addChildNode(box(14.4, 0.55, 5.2, pla, pos: SIMD3(0, 6.42, 0)))
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(0.6, 13.4, 5.2, pla, pos: SIMD3(sx * 6.9, 0, 0)))
                    g.addChildNode(box(1.1, 0.55, 4.2, pla, pos: SIMD3(sx * 5.7, 6.95, 0.2)))
                }
                let rf = frameBox(outerW: 14.4, outerH: 13.4, innerW: 11.0, innerH: 10.6, depth: 0.6, pla)
                rf.position = SCNVector3(0, 0, -2.3)
                g.addChildNode(rf)
                registerPart("P1C", node: g, basePos: SIMD3(0, 3.5, -3.9))
            }

            // --- P1B: Lower Base Pedestal & 38° Seed Ramp ---
            do {
                let g = SCNNode()
                g.addChildNode(box(14.4, 1.0, 13.0, pla, pos: SIMD3(0, -1.9, 0)))
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(1.2, 4.8, 13.0, pla, pos: SIMD3(sx * 6.6, 0, 0)))
                }
                g.addChildNode(box(14.4, 4.8, 1.0, pla, pos: SIMD3(0, 0, -6.0)))
                g.addChildNode(box(11.4, 0.45, 7.6, pla, pos: SIMD3(0, 0.2, 2.5), rotX: 0.62))
                g.addChildNode(box(12.2, 4.4, 0.6, pla, pos: SIMD3(0, 0, -1.3)))
                registerPart("P1B", node: g, basePos: SIMD3(0, -5.6, 0))
            }

            // --- P1D: Quick-Detach Washable Seed Tray ---
            do {
                let g = SCNNode()
                let rim = frameBox(outerW: 13.6, outerH: 7.4, innerW: 11.8, innerH: 5.6, depth: 3.0, pla)
                rim.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                rim.position = SCNVector3(0, 0.2, 0)
                g.addChildNode(rim)
                var x: Float = -4.6
                while x <= 4.65 {
                    g.addChildNode(box(0.65, 0.45, 6.2, pla, pos: SIMD3(x, -1.3, 0)))
                    x += 1.15
                }
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(1.6, 2.8, 1.4, pla, pos: SIMD3(sx * 5.6, 0, 2.8)))
                }
                registerPart("P1D", node: g, basePos: SIMD3(0, -6.3, 10.1))
            }

            // --- P2: Slim-Eave Sliding Rain Roof ---
            do {
                let g = SCNNode()
                g.addChildNode(box(18.0, 0.9, 21.2, pla))
                g.addChildNode(box(17.6, 0.85, 19.6, pla, pos: SIMD3(0, 0.6, -0.4), rotX: 0.08))
                registerPart("P2", node: g, basePos: SIMD3(0, 10.8, 1.2))
            }

            // --- P3: Upper Rear Service Door ---
            do {
                let g = SCNNode()
                g.addChildNode(box(13.8, 12.2, 0.55, pla))
                let rib = frameBox(outerW: 11.0, outerH: 10.4, innerW: 10.2, innerH: 9.6, depth: 0.2, pla)
                rib.position = SCNVector3(0, 0, 0.35)
                g.addChildNode(rib)
                registerPart("P3", node: g, basePos: SIMD3(0, 3.5, -7.1))
            }

            // --- P4..P9: Matte Black PLA-CF Parts ---
            do {
                let g = SCNNode()
                g.addChildNode(frameBox(outerW: 8.4, outerH: 6.4, innerW: 5.4, innerH: 4.0, depth: 0.6, placf))
                let hood = frameBox(outerW: 6.8, outerH: 5.0, innerW: 5.2, innerH: 3.6, depth: 3.2, placf)
                hood.eulerAngles = SCNVector3(0.31, 0, 0)
                hood.position = SCNVector3(0, -0.2, 1.6)
                g.addChildNode(hood)
                registerPart("P4", node: g, basePos: SIMD3(0, 2.6, 7.0))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(9.8, 10.6, 0.35, placf))
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(0.4, 10.2, 2.2, placf, pos: SIMD3(sx * 4.7, 0, -1.0)))
                }
                registerPart("P5", node: g, basePos: SIMD3(0, 3.5, -3.5))
            }
            do {
                let g = SCNNode()
                g.addChildNode(frameBox(outerW: 8.2, outerH: 6.2, innerW: 5.2, innerH: 3.8, depth: 0.35, placf))
                g.addChildNode(box(3.2, 3.0, 1.6, placf, pos: SIMD3(0, 0.4, -0.8)))
                g.addChildNode(box(4.2, 1.4, 1.4, placf, pos: SIMD3(0, -1.4, -0.2)))
                registerPart("P6", node: g, basePos: SIMD3(0, 2.6, 6.2))
            }
            do {
                let g = SCNNode()
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(1.5, 1.2, 14.5, placf, pos: SIMD3(sx * 5.1, 0, 0)))
                }
                registerPart("P7", node: g, basePos: SIMD3(0, 12.2, 1.2))
            }
            do {
                let g = SCNNode()
                let rod = SCNNode(geometry: SCNCylinder(radius: 0.47, height: 12.2))
                rod.geometry?.firstMaterial = placf.copy() as? SCNMaterial
                rod.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
                g.addChildNode(rod)
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(1.5, 1.5, 2.4, placf, pos: SIMD3(sx * 5.6, 0, -1.0)))
                }
                registerPart("P8", node: g, basePos: SIMD3(0, -5.6, 15.2))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(8.4, 4.2, 0.8, placf))
                g.addChildNode(box(3.4, 4.2, 2.4, placf, pos: SIMD3(0, 0, -1.4)))
                registerPart("P9", node: g, basePos: SIMD3(0, -5.6, -6.9))
            }

            // --- P10..P14B: TPU 95A Gaskets & Ribbed Orange Perch Sleeve ---
            registerPart("P10", node: frameBox(outerW: 11.0, outerH: 10.4, innerW: 10.4, innerH: 9.8, depth: 0.28, tpuDark), basePos: SIMD3(0, 3.5, -6.6))
            registerPart("P11", node: frameBox(outerW: 8.4, outerH: 6.4, innerW: 5.4, innerH: 4.0, depth: 0.22, tpuDark), basePos: SIMD3(0, 2.6, 6.6))
            do {
                let g = SCNNode()
                let grom = SCNNode(geometry: SCNCylinder(radius: 0.65, height: 0.9))
                grom.geometry?.firstMaterial = tpuDark.copy() as? SCNMaterial
                grom.position = SCNVector3(-2.4, 0, 0)
                let collar = SCNNode(geometry: SCNTorus(ringRadius: 0.55, pipeRadius: 0.16))
                collar.geometry?.firstMaterial = tpuDark.copy() as? SCNMaterial
                collar.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                collar.position = SCNVector3(-1.0, 9.2, 12.6)
                g.addChildNode(grom)
                g.addChildNode(collar)
                registerPart("P12", node: g, basePos: SIMD3(0, -8.0, -4.2))
            }
            do {
                let g = SCNNode()
                let core = SCNNode(geometry: SCNCylinder(radius: 0.76, height: 9.6))
                core.geometry?.firstMaterial = tpuOrange.copy() as? SCNMaterial
                core.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
                g.addChildNode(core)
                for i in 0..<12 {
                    let a = (Float(i) / 12.0) * Float.pi * 2
                    let rib = SCNNode(geometry: SCNCylinder(radius: 0.11, height: 9.4))
                    rib.geometry?.firstMaterial = tpuOrange.copy() as? SCNMaterial
                    rib.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
                    rib.position = SCNVector3(0, cos(a) * 0.76, sin(a) * 0.76)
                    g.addChildNode(rib)
                }
                registerPart("P13", node: g, basePos: SIMD3(0, -5.6, 15.2))
            }
            do {
                let g = frameBox(outerW: 11.8, outerH: 4.4, innerW: 11.2, innerH: 3.8, depth: 0.28, tpuDark)
                g.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                registerPart("P14A", node: g, basePos: SIMD3(0, -3.2, -3.9))
            }
            do {
                let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.76, pipeRadius: 0.18))
                ring.geometry?.firstMaterial = tpuDark.copy() as? SCNMaterial
                ring.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                registerPart("P14B", node: ring, basePos: SIMD3(0, 4.9, -1.3))
            }

            // --- OPT1..OPT3: Acrylic Optics ---
            registerPart("OPT1", node: box(5.5, 4.0, 0.22, acrylic, rotX: 0.31), basePos: SIMD3(0, 2.3, 9.7), origAlpha: 0.42)
            registerPart("OPT2", node: box(1.2, 0.7, 0.10, acrylic, rotX: 0.31), basePos: SIMD3(1.0, 1.0, 9.4), origAlpha: 0.42)
            do {
                let g = SCNNode()
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(0.22, 8.6, 3.8, acrylic, pos: SIMD3(sx * 7.22, 0, 0)))
                }
                registerPart("OPT3", node: g, basePos: SIMD3(0, 3.5, 2.4), origAlpha: 0.42)
            }

            // --- Electronics: U1..U6, B1, PV1, SW1, ANT1, MSH1 ---
            do {
                let g = SCNNode()
                g.addChildNode(box(2.1, 1.8, 0.35, pcbBlack))
                g.addChildNode(box(0.9, 0.35, 0.6, steel, pos: SIMD3(0, -0.95, 0)))
                let barrel = SCNNode(geometry: SCNCylinder(radius: 0.46, height: 0.9))
                barrel.geometry?.firstMaterial = placf.copy() as? SCNMaterial
                barrel.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                barrel.position = SCNVector3(0, 0.15, 0.55)
                let lens = SCNNode(geometry: SCNCylinder(radius: 0.26, height: 0.16))
                lens.geometry?.firstMaterial = solar.copy() as? SCNMaterial
                lens.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                lens.position = SCNVector3(0, 0.15, 1.0)
                g.addChildNode(barrel)
                g.addChildNode(lens)
                g.eulerAngles = SCNVector3(0.31, 0, 0)
                registerPart("U1", node: g, basePos: SIMD3(0, 2.8, 6.7))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(1.3, 1.0, 0.22, pcbGreen))
                g.addChildNode(box(0.5, 0.3, 0.15, pcbBlack, pos: SIMD3(0, 0, 0.16)))
                g.eulerAngles = SCNVector3(0.31, 0, 0)
                registerPart("U2", node: g, basePos: SIMD3(1.0, 1.2, 6.9))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(1.0, 1.2, 0.2, pcbGreen))
                let dome = SCNNode(geometry: SCNSphere(radius: 0.52))
                dome.geometry?.firstMaterial = pirWhite.copy() as? SCNMaterial
                dome.position = SCNVector3(0, 0, 0.12)
                g.addChildNode(dome)
                g.eulerAngles = SCNVector3(0.31, 0, 0)
                registerPart("U3", node: g, basePos: SIMD3(-1.0, 1.2, 6.9))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(4.0, 2.8, 0.25, pcbBlue))
                g.addChildNode(box(0.75, 0.55, 0.5, pirWhite, pos: SIMD3(-1.3, -0.8, -0.3)))
                registerPart("U4", node: g, basePos: SIMD3(-1.4, 5.5, -4.1))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(2.4, 2.2, 0.22, pcbGreen))
                registerPart("U5/U6", node: g, basePos: SIMD3(2.4, 5.5, -4.1))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(7.4, 4.1, 1.8, pcbBlack))
                for sy: Float in [-0.95, 0.95] {
                    let c = SCNNode(geometry: SCNCylinder(radius: 0.92, height: 6.9))
                    c.geometry?.firstMaterial = cell.copy() as? SCNMaterial
                    c.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
                    c.position = SCNVector3(0, sy, -0.2)
                    g.addChildNode(c)
                }
                g.addChildNode(box(0.6, 0.8, 0.25, brass, pos: SIMD3(0, 0, -1.15)))
                registerPart("B1", node: g, basePos: SIMD3(0, 1.0, -4.4))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(13.5, 0.35, 16.5, placf))
                g.addChildNode(box(12.8, 0.1, 15.8, solar, pos: SIMD3(0, 0.18, 0)))
                for x: Float in [-4.2, 0, 4.2] {
                    g.addChildNode(box(0.08, 0.12, 15.6, steel, pos: SIMD3(x, 0.2, 0)))
                }
                for z: Float in [-6.0, -3.0, 0, 3.0, 6.0] {
                    g.addChildNode(box(12.6, 0.12, 0.06, steel, pos: SIMD3(0, 0.2, z)))
                }
                registerPart("PV1", node: g, basePos: SIMD3(0, 13.0, 1.2))
            }
            do {
                let g = SCNNode()
                let glass = SCNNode(geometry: SCNCylinder(radius: 0.14, height: 1.4))
                glass.geometry?.firstMaterial = acrylic.copy() as? SCNMaterial
                let lead = SCNNode(geometry: SCNCylinder(radius: 0.04, height: 2.2))
                lead.geometry?.firstMaterial = steel.copy() as? SCNMaterial
                g.addChildNode(glass)
                g.addChildNode(lead)
                registerPart("SW1", node: g, basePos: SIMD3(4.2, 6.9, -6.8))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(0.15, 3.8, 1.2, pcbBlack))
                g.addChildNode(box(0.18, 3.2, 0.5, brass))
                registerPart("ANT1", node: g, basePos: SIMD3(-6.4, 3.5, -4.0))
            }
            do {
                let disc = SCNNode(geometry: SCNCylinder(radius: 0.75, height: 0.12))
                disc.geometry?.firstMaterial = steel.copy() as? SCNMaterial
                registerPart("MSH1", node: disc, basePos: SIMD3(2.4, -7.2, -4.2))
            }

            // --- SCR1 & INS1: Stainless M3 Screws + Brass Heat-Set Inserts ---
            do {
                let scrGroup = SCNNode()
                func addScrew(_ pos: SIMD3<Float>, _ exp: SIMD3<Float>, axis: Character, dir: Float) {
                    let s = SCNNode()
                    let shaft = SCNNode(geometry: SCNCylinder(radius: 0.15, height: 1.4))
                    shaft.geometry?.firstMaterial = steel.copy() as? SCNMaterial
                    let head = SCNNode(geometry: SCNCylinder(radius: 0.28, height: 0.3))
                    head.geometry?.firstMaterial = steel.copy() as? SCNMaterial
                    head.position = SCNVector3(0, 0.85, 0)
                    s.addChildNode(shaft)
                    s.addChildNode(head)
                    if axis == "z" { s.eulerAngles = SCNVector3(dir > 0 ? Float.pi / 2 : -Float.pi / 2, 0, 0) }
                    else if axis == "y" { s.eulerAngles = SCNVector3(dir > 0 ? 0 : Float.pi, 0, 0) }
                    s.position = SCNVector3(pos.x, pos.y, pos.z)
                    scrGroup.addChildNode(s)
                    fastenerEntries.append((s, pos, exp))
                }
                for sx: Float in [-1, 1] {
                    for sy: Float in [-1, 1] {
                        addScrew(SIMD3(sx * 3.4, 2.6 + sy * 2.4, 7.6), SIMD3(0, 2.2, 18.5), axis: "z", dir: 1)
                    }
                    for dy: Float in [-4.7, 0, 4.7] {
                        addScrew(SIMD3(sx * 6.2, 3.5 + dy, -7.5), SIMD3(0, 2.2, -19.5), axis: "z", dir: -1)
                    }
                    addScrew(SIMD3(sx * 5.6, -5.6, 15.8), SIMD3(0, -5.2, 21.0), axis: "z", dir: 1)
                    for sz: Float in [-5.8, 5.8] {
                        addScrew(SIMD3(sx * 5.1, 12.8, 1.2 + sz), SIMD3(0, 17.5, 0), axis: "y", dir: 1)
                    }
                }
                registerPart("SCR1", node: scrGroup, basePos: .zero)
            }
            do {
                let insGroup = SCNNode()
                func addInsert(_ pos: SIMD3<Float>, _ exp: SIMD3<Float>, axis: Character) {
                    let ins = SCNNode(geometry: SCNCylinder(radius: 0.23, height: 0.57))
                    ins.geometry?.firstMaterial = brass.copy() as? SCNMaterial
                    if axis == "z" { ins.eulerAngles = SCNVector3(Float.pi / 2, 0, 0) }
                    ins.position = SCNVector3(pos.x, pos.y, pos.z)
                    insGroup.addChildNode(ins)
                    fastenerEntries.append((ins, pos, exp))
                }
                for sx: Float in [-1, 1] {
                    for sy: Float in [-1, 1] {
                        addInsert(SIMD3(sx * 3.4, 2.6 + sy * 2.4, 6.2), SIMD3(0, 2.2, 4.2), axis: "z")
                    }
                    for dy: Float in [-4.7, 0, 4.7] {
                        addInsert(SIMD3(sx * 6.2, 3.5 + dy, -6.2), SIMD3(0, 2.2, -6.5), axis: "z")
                    }
                    addInsert(SIMD3(sx * 5.6, -5.6, 13.6), SIMD3(0, -5.2, 11.2), axis: "z")
                }
                registerPart("INS1", node: insGroup, basePos: .zero)
            }
        }

        /// Sculpted stylized 3D Northern Cardinal perched on the ribbed orange perch facing the camera!
        private func buildNorthernCardinalNode() -> SCNNode {
            let bird = SCNNode()
            let crimson = mat(0xC92A2A, roughness: 0.62, metalness: 0.04)
            let darkCrimson = mat(0x9E1F1F, roughness: 0.68, metalness: 0.04)
            let jetBlack = mat(0x141618, roughness: 0.42, metalness: 0.08)
            let beakCoral = mat(0xF06529, roughness: 0.35, metalness: 0.05)
            let legBrown = mat(0x4E3829, roughness: 0.8, metalness: 0.02)

            // Plump Songbird Body (slightly pitched upward, facing -Z toward camera pod!)
            let body = SCNNode(geometry: SCNSphere(radius: 1.55))
            body.geometry?.firstMaterial = crimson
            body.scale = SCNVector3(0.85, 0.92, 1.32)
            body.eulerAngles = SCNVector3(-0.32, 0, 0)
            body.position = SCNVector3(0, 0.2, 0)
            bird.addChildNode(body)

            // Head
            let head = SCNNode(geometry: SCNSphere(radius: 1.02))
            head.geometry?.firstMaterial = crimson
            head.position = SCNVector3(0, 1.65, -0.85)
            bird.addChildNode(head)

            // Iconic Pointed Cardinal Crest
            let crest = SCNNode(geometry: SCNCone(topRadius: 0.04, bottomRadius: 0.58, height: 1.25))
            crest.geometry?.firstMaterial = crimson
            crest.eulerAngles = SCNVector3(0.45, 0, 0)
            crest.position = SCNVector3(0, 2.75, -0.52)
            bird.addChildNode(crest)

            // Jet-Black Facial Mask & Bib
            let mask = SCNNode(geometry: SCNSphere(radius: 0.64))
            mask.geometry?.firstMaterial = jetBlack
            mask.scale = SCNVector3(0.95, 0.85, 0.72)
            mask.position = SCNVector3(0, 1.48, -1.48)
            bird.addChildNode(mask)

            // Thick Conical Seed-Cracking Beak
            let beak = SCNNode(geometry: SCNCone(topRadius: 0.03, bottomRadius: 0.38, height: 0.95))
            beak.geometry?.firstMaterial = beakCoral
            beak.eulerAngles = SCNVector3(-Float.pi / 2 + 0.08, 0, 0)
            beak.position = SCNVector3(0, 1.55, -2.18)
            bird.addChildNode(beak)

            // Glossy Dark Eyes
            for sx: Float in [-1, 1] {
                let eye = SCNNode(geometry: SCNSphere(radius: 0.14))
                eye.geometry?.firstMaterial = jetBlack
                eye.position = SCNVector3(sx * 0.68, 1.82, -1.46)
                bird.addChildNode(eye)
            }

            // Folded Wings (left & right)
            for sx: Float in [-1, 1] {
                let wing = SCNNode(geometry: SCNSphere(radius: 1.15))
                wing.geometry?.firstMaterial = darkCrimson
                wing.scale = SCNVector3(0.36, 0.72, 1.45)
                wing.eulerAngles = SCNVector3(-0.36, sx * 0.12, sx * -0.14)
                wing.position = SCNVector3(sx * 1.18, 0.15, 0.35)
                bird.addChildNode(wing)
            }

            // Long Sweeping Tail Feathers
            let tail = SCNNode(geometry: SCNBox(width: 0.95, height: 0.16, length: 3.3, chamferRadius: 0.08))
            tail.geometry?.firstMaterial = darkCrimson
            tail.eulerAngles = SCNVector3(-0.55, 0, 0)
            tail.position = SCNVector3(0, -1.05, 2.35)
            bird.addChildNode(tail)

            // Legs & Perch-Gripping Claws
            for sx: Float in [-1, 1] {
                let leg = SCNNode(geometry: SCNCylinder(radius: 0.1, height: 1.2))
                leg.geometry?.firstMaterial = legBrown
                leg.position = SCNVector3(sx * 0.52, -1.1, -0.05)
                bird.addChildNode(leg)

                let foot = SCNNode(geometry: SCNTorus(ringRadius: 0.25, pipeRadius: 0.08))
                foot.geometry?.firstMaterial = legBrown
                foot.position = SCNVector3(sx * 0.52, -1.68, -0.05)
                bird.addChildNode(foot)
            }

            // Subtle breathing / head-tilt life animation!
            let bobUp = SCNAction.moveBy(x: 0, y: 0.08, z: 0, duration: 1.4)
            bobUp.timingMode = .easeInEaseOut
            let bobDown = bobUp.reversed()
            head.runAction(.repeatForever(.sequence([
                .rotateBy(x: 0, y: 0.22, z: 0.08, duration: 1.2),
                .wait(duration: 1.4),
                .rotateBy(x: 0, y: -0.44, z: -0.16, duration: 1.5),
                .wait(duration: 1.2),
                .rotateBy(x: 0, y: 0.22, z: 0.08, duration: 1.2)
            ])))
            body.runAction(.repeatForever(.sequence([bobUp, bobDown])))

            return bird
        }

        func applyState(
            explode: Float,
            xray: Bool,
            spin: Bool,
            showBird: Bool,
            category: String,
            selectedId: String?,
            resetTrigger: Int,
            view: SCNView
        ) {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.25

            for entry in partEntries {
                if entry.meta.id == "BIRD1" {
                    entry.node.isHidden = !showBird
                }
                if entry.meta.id != "SCR1" && entry.meta.id != "INS1" {
                    let pos = entry.basePos + entry.meta.explode * explode
                    entry.node.position = SCNVector3(pos.x, pos.y, pos.z)
                }

                let catMatch = (category == "All") || (entry.meta.category == category)
                let isSelected = (selectedId == entry.meta.id)
                let dimOthers = (selectedId != nil && !isSelected) || !catMatch
                let isXrayPLA = xray && entry.meta.category == "PLA" && !isSelected

                let targetAlpha: CGFloat
                if isSelected {
                    targetAlpha = entry.origAlpha
                } else if isXrayPLA {
                    targetAlpha = 0.18
                } else if dimOthers {
                    targetAlpha = 0.16
                } else {
                    targetAlpha = entry.origAlpha
                }

                applyVisualStyle(node: entry.node, alpha: targetAlpha, highlight: isSelected)
            }

            for f in fastenerEntries {
                let pos = f.basePos + f.explode * explode
                f.node.position = SCNVector3(pos.x, pos.y, pos.z)
            }

            SCNTransaction.commit()

            if spin != isSpinning {
                isSpinning = spin
                rootNode.removeAction(forKey: "turntable")
                if spin {
                    let rot = SCNAction.repeatForever(SCNAction.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 22))
                    rootNode.runAction(rot, forKey: "turntable")
                }
            }

            if resetTrigger != lastResetTrigger {
                lastResetTrigger = resetTrigger
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0.45
                cameraNode.position = SCNVector3(24, 14, 34)
                cameraNode.look(at: SCNVector3(0, 0.5, 2))
                rootNode.eulerAngles = SCNVector3Zero
                view.pointOfView = cameraNode
                SCNTransaction.commit()
            }
        }

        private func applyVisualStyle(node: SCNNode, alpha: CGFloat, highlight: Bool) {
            if let mat = node.geometry?.firstMaterial {
                mat.transparency = alpha
                mat.emission.contents = highlight
                    ? UIColor(red: 0.82, green: 0.30, blue: 0.18, alpha: 0.45)
                    : UIColor.black
            }
            for child in node.childNodes {
                applyVisualStyle(node: child, alpha: alpha, highlight: highlight)
            }
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let scnView = gesture.view as? SCNView else { return }
            let loc = gesture.location(in: scnView)
            let hits = scnView.hitTest(loc, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])
            if let first = hits.first {
                var cur: SCNNode? = first.node
                while let n = cur {
                    if let name = n.name, CADPartMeta.allParts.contains(where: { $0.id == name }) {
                        DispatchQueue.main.async {
                            self.parent.selectedPartId = name
                        }
                        return
                    }
                    cur = n.parent
                }
            }
            DispatchQueue.main.async {
                self.parent.selectedPartId = nil
            }
        }
    }
}
