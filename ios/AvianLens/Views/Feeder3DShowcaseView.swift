import SwiftUI
import SceneKit
import UIKit

enum CADCameraPreset: String, CaseIterable, Identifiable {
    case iso = "Iso"
    case front = "Front"
    case side = "Side"
    case rear = "Rear"

    var id: String { rawValue }
}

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
        // --- PLA (Matte Ivory, Bambu Lab P2S 0.20mm Layers) ---
        CADPartMeta(id: "P1A", name: "Upper-Front Hopper & Stepped Dry Camera Pod", category: "PLA", spec: "Matte Ivory PLA · 2.6 mm Shell · R=10 mm · <3h 45m", explode: SIMD3(0, 2.4, 2.8), purpose: "Rounded-front hopper with stepped sealed camera pod (84×64 mm flange → 61.2 mm housing for +25 mm wider seed channels), 45° seed deflector & bottom keel, 45° diamond side windows, teardrop wire conduit, and proud trapezoidal dovetail roof rails."),
        CADPartMeta(id: "P1C", name: "Seamless Rear Electronics Box + 6 mm Air Gap", category: "PLA", spec: "Matte Ivory PLA · 3.0 mm Wall · <3h 20m", explode: SIMD3(0, 2.4, -5.0), purpose: "1-piece seamless rear cavity isolating dual-18650 batteries & BQ24074 charger from rain and midday heat via a 6 mm vertical thermal air-gap barrier and proud top dovetail roof rails."),
        CADPartMeta(id: "P1B", name: "Lower Base Pedestal, 38° Ramp & Arched Mouth", category: "PLA", spec: "Matte Ivory PLA · R=10 mm · 76×23 mm Arch · <4h 20m", explode: SIMD3(0, -5.4, 0), purpose: "Weight-optimized vaulted lower base with an internal 38° gravity chute exiting cleanly through a support-free 76×23 mm arched front mouth into P1D, plus rear pole-bracket bulkhead."),
        CADPartMeta(id: "P1D", name: "Quick-Detach Washable Slotted Seed Tray", category: "PLA", spec: "Matte Ivory PLA · 78 mm Rear U-Notch · ~1h 40m", explode: SIMD3(0, -5.4, 9.6), purpose: "Rounded washable feeding basin with an open-top 78 mm rear U-notch, 10 storm-drainage weep slots, rear dovetail locks, and reinforced corner M3 bosses."),
        CADPartMeta(id: "P2", name: "Slim-Eave Sliding Rain Roof & Watershed Crown", category: "PLA", spec: "Matte Ivory PLA · 176×204 mm · ~3h 40m", explode: SIMD3(0, 11.4, 0), purpose: "Bridges P1A and P1C on captive dovetail tracks with a built-in front stop for tool-free top seed refills; 4.2 mm slim overhang eaves, pitched 9→13.5 mm crown, and shaded weight-relief coffer."),
        CADPartMeta(id: "P3", name: "Upper Rear Weatherproof Service Door", category: "PLA", spec: "Matte Ivory PLA · R=8 mm · 6× M3 · ~1h 30m", explode: SIMD3(0, 2.4, -17.5), purpose: "Clamps against the P10 TPU gasket via 6 counterbored M3 stainless screws; features a raised perimeter compression bead and a blind internal reed-switch magnet target with zero enclosure holes."),
        // --- PLA-CF (Matte Black Carbon-Fiber Reinforced) ---
        CADPartMeta(id: "P4", name: "18° Angled Camera Shroud & Glare Hood", category: "PLA-CF", spec: "Matte Black PLA-CF · 84×64 mm Flange · 18° Pitch", explode: SIMD3(0, 2.4, 14.2), purpose: "Light-absorbing matte carbon-filled hood pitched 18° downward for eye-level bird portraits; clamps the clear acrylic optical window and shields the lens from rain streaks."),
        CADPartMeta(id: "P5", name: "Internal Electronics & Dual-18650 Sled", category: "PLA-CF", spec: "Matte Black PLA-CF · High-Modulus 98×98 mm Sled", explode: SIMD3(0, 2.4, -10.5), purpose: "Slides cleanly into the rear dry bay carrying the BQ24074 charger, 3.3V LDO/load switch, and 7,000 mAh battery pack without thermal creep."),
        CADPartMeta(id: "P6", name: "Protective XIAO S3 Camera Holder & Shield", category: "PLA-CF", spec: "Matte Black PLA-CF · Flush Flange + USB-C Slot", explode: SIMD3(0, 2.4, 6.8), purpose: "Precision PCB cradle centering the OV2640 lens, VL53L1X ToF, and AM312 PIR at 18° with rear protection and a 13.5×9 mm USB-C cable relief slot."),
        CADPartMeta(id: "P7", name: "12 mm Vented Solar Standoff Rails (×2)", category: "PLA-CF", spec: "Matte Black PLA-CF · 3× Airflow Cutouts Each", explode: SIMD3(0, 15.6, 0), purpose: "Elevates the dark 65–75°C solar panel 12 mm off the Matte Ivory PLA roof with convective cross-ventilation cutouts so summer heat never warps the roof."),
        CADPartMeta(id: "P8", name: "3-Piece Hex Perch Spine & End Clevis Brackets", category: "PLA-CF", spec: "Matte Black PLA-CF · Ø9.5 mm Hex Core Rod", explode: SIMD3(0, -5.4, 15.8), purpose: "Straight Ø9.5 mm hexagonal core rod + twin bolt-on end clevis brackets — allows the TPU grip sleeve to slide on cleanly while resisting squirrels and creep."),
        CADPartMeta(id: "P9", name: "Lower Rear Universal Pole / Wall Bracket", category: "PLA-CF", spec: "Matte Black PLA-CF · 45° Pole V-Notch + Clamp Slots", explode: SIMD3(0, -5.4, -9.8), purpose: "Bolts onto P1B strictly below the service door with a 45° V-notch and hose-clamp slots for 1\"–2\" steel poles, letting you open the rear bay while mounted."),
        // --- TPU 95A ---
        CADPartMeta(id: "P10", name: "Rear Door Perimeter Compression Gasket", category: "TPU", spec: "Charcoal TPU 95A · 2.55 mm · ~24% Compression", explode: SIMD3(0, 2.4, -14.0), purpose: "Seats inside P1C's recessed groove and compresses against P3's raised bead for IP54–IP65 rain protection."),
        CADPartMeta(id: "P11", name: "Front Camera Shroud Flange Gasket", category: "TPU", spec: "Charcoal TPU 95A · 84×64×2.0 mm Flat Seal", explode: SIMD3(0, 2.4, 11.2), purpose: "Waterproofs the mating seam between the angled PLA-CF camera shroud (P4) and the ivory dry camera pod (P1A)."),
        CADPartMeta(id: "P12", name: "AM312 Fresnel Collar & Bottom Drip Grommet", category: "TPU", spec: "Charcoal TPU 95A · Dual IP65 Seals", explode: SIMD3(0, -8.2, -3.8), purpose: "Seals around the exposed AM312 PIR Fresnel dome and strain-relieves bottom-entry cables with a drip loop."),
        CADPartMeta(id: "P13", name: "12-Flute Anti-Slip Bird Perch Grip Sleeve", category: "TPU", spec: "Terracotta Orange TPU 95A · Ø16.5 mm · 12 Flutes", explode: SIMD3(0, -5.4, 19.2), purpose: "Textured Ø16.5 mm ergonomic grip sleeve sliding over the P8 hex spine — gives small songbirds secure claw traction in wet weather."),
        CADPartMeta(id: "P14A", name: "Base-to-Rear-Box Horizontal Seal Gasket", category: "TPU", spec: "Charcoal TPU 95A · Horizontal Joint Seal", explode: SIMD3(0, -1.8, -3.8), purpose: "Waterproofs the modular split between P1C rear electronics box and P1B lower pedestal."),
        CADPartMeta(id: "P14B", name: "Wire Conduit Compression O-Ring Seal", category: "TPU", spec: "Charcoal TPU 95A · Ø18.9 / 12.2 mm Collar", explode: SIMD3(0, 2.4, -1.2), purpose: "Seals the enclosed Ø12 mm wire conduit crossing from P1A's dry camera pod into P1C's rear electronics bay."),
        // --- Acrylic ---
        CADPartMeta(id: "OPT1", name: "Clear Cast Acrylic Camera Optical Window", category: "Acrylic", spec: "55 × 40 × 2.0 mm Clear Cast PMMA", explode: SIMD3(0, 2.4, 17.5), purpose: "Shields the refocused OV2640 lens from rain streaks and pecking with >92% light transmission."),
        CADPartMeta(id: "OPT2", name: "VL53L1X Thin ToF Optical Cover Window", category: "Acrylic", spec: "12 × 8 × 0.5 mm 940 nm Clear Cover", explode: SIMD3(0, 1.3, 17.5), purpose: "Ultra-thin 940 nm-transparent cover glass protecting the laser Time-of-Flight sensor."),
        CADPartMeta(id: "OPT3", name: "Side Acrylic Seed-Level Windows (×2)", category: "Acrylic", spec: "2× 38 × 86 × 2.0 mm Clear Cast PMMA", explode: SIMD3(5.6, 2.4, 2.8), purpose: "Lets you check remaining sunflower seed level at a glance through the 45° diamond side apertures."),
        // --- Electronics ---
        CADPartMeta(id: "U1", name: "Seeed Studio XIAO ESP32-S3 Sense + OV2640", category: "Electronics", spec: "ESP32-S3R8 · 8 MB PSRAM · 8 MB Flash", explode: SIMD3(0, 2.4, 9.0), purpose: "Main Wi-Fi/BLE brain and 1024×768 camera (refocused to 220 mm); uses SCCB software standby in deep sleep and dual-slot OTA."),
        CADPartMeta(id: "U2", name: "VL53L1X Time-of-Flight Distance Sensor", category: "Electronics", spec: "940 nm Laser · 4×4 Narrow Perch ROI", explode: SIMD3(1.6, 1.4, 9.6), purpose: "Verifies a bird is strictly on the perch (120–320 mm) before turning on Wi-Fi."),
        CADPartMeta(id: "U3", name: "AM312 Mini PIR Motion Sensor", category: "Electronics", spec: "15 µA Quiescent · EXT1 Hardware Wake", explode: SIMD3(-1.6, 1.4, 9.6), purpose: "Ultra-low-power passive infrared wake trigger that snaps the ESP32-S3 out of deep sleep when a warm bird lands."),
        CADPartMeta(id: "U4", name: "Adafruit BQ24074 Solar Li-Ion Charger", category: "Electronics", spec: "4.4V MPPT-like Reg · <50 µA Iq · NTC", explode: SIMD3(0, 3.8, -11.4), purpose: "Harvests 6V solar power with dynamic power path and 10 kΩ NTC cold-temperature cutoff."),
        CADPartMeta(id: "U5/U6", name: "XC6220 3.3V Low-Iq LDO + TPS22860 Switch", category: "Electronics", spec: "8 µA LDO + 10 nA High-Side Load Switch", explode: SIMD3(2.6, 3.8, -11.4), purpose: "Cuts 100% of power to the ToF sensor, I2C pull-ups, and VBAT divider during deep sleep."),
        CADPartMeta(id: "B1", name: "Dual Protected 18650 Battery Pack + NTC", category: "Electronics", spec: "2× 3500 mAh Parallel (7,000 mAh / 25.9 Wh)", explode: SIMD3(0, 0.2, -11.4), purpose: "Provides ~118 days of zero-sun autonomy with cold-weather lithium protection."),
        CADPartMeta(id: "PV1", name: "6V 5W Monocrystalline ETFE Solar Panel", category: "Electronics", spec: "165 × 135 × 3 mm · IP65 Waterproof", explode: SIMD3(0, 19.6, 0), purpose: "Delivers >17× daily winter energy surplus; elevated 12 mm on vented PLA-CF rails to prevent summer roof warp."),
        CADPartMeta(id: "SW1", name: "Glass Magnetic Reed Switch", category: "Electronics", spec: "2 × 14 mm NO · EXT0 Deep-Sleep Wake", explode: SIMD3(3.4, 5.4, -15.4), purpose: "Mounted inside rear door's sealed blind pocket — hold magnet 3s to trigger BLE/SoftAP pairing."),
        CADPartMeta(id: "ANT1", name: "2.4 GHz u.FL (IPEX) Wi-Fi Dipole Antenna", category: "Electronics", spec: "Adhesive External Dipole on White PLA", explode: SIMD3(-6.2, 2.4, -5.0), purpose: "Mounted on Matte Ivory PLA inner sidewall away from PLA-CF for +8 to +12 dB stronger yard Wi-Fi range."),
        CADPartMeta(id: "MSH1", name: "316 Stainless 100-Mesh Vent Screen", category: "Electronics", spec: "25 × 25 mm Insect & Pressure Breather", explode: SIMD3(2.4, -8.2, -3.8), purpose: "Covers the downward labyrinth breather port to equalize pressure without admitting rain or wasps."),
        // --- Fasteners ---
        CADPartMeta(id: "SCR1", name: "M3 316 Stainless Socket Cap Screws (×30)", category: "Fasteners", spec: "Marine-Grade A4 Stainless (M3×10 / 16 / 20)", explode: SIMD3(0, 0, 0), purpose: "Corrosion-proof mechanical clamping across all modular splits, optical hood, perch, solar rails, pole bracket, and rear door."),
        CADPartMeta(id: "INS1", name: "M3 × 5.7 mm Knurled Brass Heat-Set Inserts (×30)", category: "Fasteners", spec: "OD 4.6 mm Seated in ≥11.5 mm Solid Bosses", explode: SIMD3(0, 0, 0), purpose: "Heat-set into reinforced corner bosses for durable, repeatable metal-to-metal screw threads.")
    ]
}

struct Feeder3DShowcaseView: View {
    @EnvironmentObject var store: AvianLensStore
    @EnvironmentObject var flags: FeatureFlagStore

    @State private var explodeAmount: Double = 0.0
    @State private var blueprintMode: Bool = false
    @State private var cutawayEnabled: Bool = false
    @State private var xrayEnabled: Bool = false
    @State private var autoSpin: Bool = true
    @State private var showBird: Bool = true
    @State private var activeCategory: String = "All"
    @State private var selectedPartId: String? = "BIRD1"
    @State private var cameraPreset: CADCameraPreset = .iso
    @State private var cameraTrigger: Int = 0
    @State private var showPartDrawer: Bool = false

    private let categories = ["All", "Bird", "PLA", "PLA-CF", "TPU", "Acrylic", "Electronics", "Fasteners"]

    var body: some View {
        let bgColor = blueprintMode ? Color(hex: 0x081B2E) : Color(hex: 0x101D1A)
        let barColor = blueprintMode ? Color(hex: 0x061627) : Color(hex: 0x0B1815)
        let subBarColor = blueprintMode ? Color(hex: 0x091F36) : Color(hex: 0x0E1D19)
        let borderTint = blueprintMode ? Color(hex: 0x67C6FF).opacity(0.24) : Color.white.opacity(0.1)

        ZStack {
            bgColor.ignoresSafeArea()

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
                        Text(blueprintMode ? "AvianLens S3 — CAD Assembly Drawing" : "AvianLens S3 — 3D Printed Assembly")
                            .font(SanctuaryFont.serif(15, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(blueprintMode ? "v3.2 Technical Blueprint · 144×164×130 mm · 18° Pitch" : "0.20 mm Bambu P2S PLA / PLA-CF · Drag to orbit · Tap any part")
                            .font(.system(size: 10.5))
                            .foregroundColor(blueprintMode ? Color(hex: 0x7DD3FC) : Color(hex: 0x96B2AA))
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
                .background(barColor)
                .overlay(Rectangle().fill(borderTint).frame(height: 1), alignment: .bottom)

                // Quick Control Chips Row
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ctrlChip(
                            label: "📐 Blueprint",
                            active: blueprintMode,
                            activeHex: 0x0284C7
                        ) {
                            blueprintMode.toggle()
                            flags.trackEvent(experiment: "cad_default_view", eventName: blueprintMode ? "blueprint_on" : "studio_on")
                        }
                        ctrlChip(
                            label: explodeAmount > 0.5 ? "🧲 Assemble" : "💥 Explode",
                            active: explodeAmount > 0.5
                        ) {
                            withAnimation(.easeInOut(duration: 0.35)) {
                                explodeAmount = explodeAmount > 0.5 ? 0.0 : 1.0
                            }
                        }
                        ctrlChip(label: "✂️ Cutaway", active: cutawayEnabled) {
                            cutawayEnabled.toggle()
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
                            cameraPreset = .iso
                            cameraTrigger += 1
                            selectedPartId = nil
                            activeCategory = "All"
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .background(subBarColor)

                // Interactive SceneKit 3D Viewport
                ZStack(alignment: .top) {
                    FeederSceneKitView(
                        explodeAmount: explodeAmount,
                        blueprintMode: blueprintMode,
                        cutawayEnabled: cutawayEnabled,
                        xrayEnabled: xrayEnabled,
                        autoSpin: autoSpin,
                        showBird: showBird,
                        activeCategory: activeCategory,
                        selectedPartId: $selectedPartId,
                        cameraPreset: cameraPreset,
                        cameraTrigger: cameraTrigger
                    )
                    .ignoresSafeArea(edges: .horizontal)

                    // Blueprint Engineering Spec Callout Strip (Top HUD)
                    if blueprintMode {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                dimBadge("W 144 mm")
                                dimBadge("H 164 mm")
                                dimBadge("D 130 mm")
                                dimBadge("R=10 mm Shell")
                                dimBadge("18° Portrait Pitch")
                                dimBadge("220 mm Focal Zone")
                                dimBadge("38° Gravity Ramp")
                                dimBadge("12 mm Solar Gap")
                                dimBadge("6 mm Air Barrier")
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                        }
                    }

                    // Bottom Floating Engineering Annotation Card for Selected Part (or Cardinal!)
                    VStack {
                        Spacer()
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
                                        .font(.system(size: 12, weight: .heavy, design: blueprintMode ? .monospaced : .default))
                                        .foregroundColor(blueprintMode ? Color(hex: 0x7DD3FC) : Color(hex: 0xF5C26B))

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
                                    .font(SanctuaryFont.serif(15, weight: .bold))
                                    .foregroundColor(.white)

                                Text(meta.spec)
                                    .font(.system(size: 11, weight: .bold, design: blueprintMode ? .monospaced : .default))
                                    .foregroundColor(blueprintMode ? Color(hex: 0x7DD3FC) : Color(hex: 0xE89B2D))

                                Text(meta.purpose)
                                    .font(.system(size: 12))
                                    .foregroundColor(Color(hex: 0xD7E5E0))
                                    .lineLimit(3)
                            }
                            .padding(13)
                            .background((blueprintMode ? Color(hex: 0x0B2239, alpha: 0.94) : Color(hex: 0x162925, alpha: 0.94)))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(borderTint, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .padding(.horizontal, 12)
                            .padding(.bottom, 10)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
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
                                                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                                .foregroundColor(blueprintMode ? Color(hex: 0x7DD3FC) : Color(hex: 0xF5C26B))
                                                .frame(width: 46, alignment: .leading)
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
                        .frame(height: 164)
                    }
                    .padding(.vertical, 10)
                    .background(blueprintMode ? Color(hex: 0x0B2239) : Color(hex: 0x142521))
                    .overlay(Rectangle().fill(borderTint).frame(height: 1), alignment: .top)
                }

                // Bottom Explode Slider + Ortho Camera Presets Bar
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        Text("Assembled")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Color(hex: 0xBFD4CE))
                        Slider(value: $explodeAmount, in: 0...1)
                            .tint(blueprintMode ? Color(hex: 0x38BDF8) : Color(hex: 0xD14D2F))
                        Text("Exploded")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Color(hex: 0xBFD4CE))
                    }

                    HStack(spacing: 6) {
                        Text("VIEW:")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .foregroundColor(Color(hex: 0x8EA9A1))
                        ForEach(CADCameraPreset.allCases) { preset in
                            Button(preset.rawValue) {
                                autoSpin = false
                                cameraPreset = preset
                                cameraTrigger += 1
                            }
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(cameraPreset == preset ? (blueprintMode ? Color(hex: 0x0284C7) : Color(hex: 0xD14D2F)) : Color.white.opacity(0.09))
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                        }
                        Spacer()
                        Text("34 Parts · Bambu P2S")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(Color(hex: 0x8EA9A1))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(barColor.ignoresSafeArea(edges: .bottom))
                .overlay(Rectangle().fill(borderTint).frame(height: 1), alignment: .top)
            }
        }
        .onAppear {
            let startBlueprint = flags.devCadBlueprint && flags.variant(for: "cad_default_view") == "B"
            blueprintMode = startBlueprint
            flags.trackEvent(experiment: "cad_default_view", eventName: "cad_open")
        }
    }

    private func dimBadge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundColor(Color(hex: 0x7DD3FC))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(hex: 0x06182A, alpha: 0.90))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0x7DD3FC).opacity(0.55), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func ctrlChip(label: String, active: Bool, activeHex: UInt32 = 0xD14D2F, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11.5, weight: .bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(active ? Color(hex: activeHex) : Color.white.opacity(0.11))
                .foregroundColor(.white)
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(active ? Color(hex: activeHex) : Color.white.opacity(0.16), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }
    }
}

// MARK: - Procedural 0.20 mm Bambu Lab P2S FDM Layer-Line & Blueprint Grid Textures

private enum PrintedTextureFactory {
    static func makeFDMTexture(baseColor: UIColor, carbonSpeckle: Bool) -> UIImage {
        let size = CGSize(width: 256, height: 256)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            baseColor.setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            // Horizontal 0.20 mm FDM print layer striations
            for y in stride(from: 0, to: 256, by: 3) {
                let shade: CGFloat = (y % 6 == 0) ? 0.055 : 0.025
                UIColor(white: 0, alpha: shade).setFill()
                cg.fill(CGRect(x: 0, y: y, width: 256, height: 1))
                UIColor(white: 1, alpha: 0.035).setFill()
                cg.fill(CGRect(x: 0, y: y + 1, width: 256, height: 1))
            }

            if carbonSpeckle {
                // Micro chopped carbon-fiber glints for Matte Black PLA-CF
                var seed: UInt64 = 42091
                for _ in 0..<700 {
                    seed = (seed &* 6364136223846793005) &+ 1
                    let x = Int(seed % 256)
                    seed = (seed &* 6364136223846793005) &+ 1
                    let y = Int(seed % 256)
                    UIColor(white: 0.72, alpha: 0.14).setFill()
                    cg.fill(CGRect(x: x, y: y, width: 2, height: 1))
                }
            }
        }
    }

    static func makeBlueprintGridTexture() -> UIImage {
        let size = CGSize(width: 512, height: 512)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor(red: 0.031, green: 0.106, blue: 0.180, alpha: 1.0).setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            // Minor 16px CAD drafting lines
            UIColor(red: 0.18, green: 0.56, blue: 0.88, alpha: 0.22).setStroke()
            cg.setLineWidth(1)
            for p in stride(from: 0, through: 512, by: 16) {
                cg.move(to: CGPoint(x: p, y: 0))
                cg.addLine(to: CGPoint(x: p, y: 512))
                cg.move(to: CGPoint(x: 0, y: p))
                cg.addLine(to: CGPoint(x: 512, y: p))
            }
            cg.strokePath()

            // Major 64px drafting lines
            UIColor(red: 0.40, green: 0.78, blue: 1.0, alpha: 0.45).setStroke()
            cg.setLineWidth(1.5)
            for p in stride(from: 0, through: 512, by: 64) {
                cg.move(to: CGPoint(x: p, y: 0))
                cg.addLine(to: CGPoint(x: p, y: 512))
                cg.move(to: CGPoint(x: 0, y: p))
                cg.addLine(to: CGPoint(x: 512, y: p))
            }
            cg.strokePath()
        }
    }
}

// MARK: - Native SceneKit High-Detail 3D Printed & Blueprint CAD Builder

struct FeederSceneKitView: UIViewRepresentable {
    let explodeAmount: Double
    let blueprintMode: Bool
    let cutawayEnabled: Bool
    let xrayEnabled: Bool
    let autoSpin: Bool
    let showBird: Bool
    let activeCategory: String
    @Binding var selectedPartId: String?
    let cameraPreset: CADCameraPreset
    let cameraTrigger: Int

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
            blueprint: blueprintMode,
            cutaway: cutawayEnabled,
            xray: xrayEnabled,
            spin: autoSpin,
            showBird: showBird,
            category: activeCategory,
            selectedId: selectedPartId,
            cameraPreset: cameraPreset,
            cameraTrigger: cameraTrigger,
            view: uiView
        )
    }

    final class Coordinator: NSObject {
        var parent: FeederSceneKitView
        private var rootNode = SCNNode()
        private var cameraNode = SCNNode()
        private var studioFloorNode = SCNNode()
        private var blueprintFloorNode = SCNNode()

        private struct PartEntry {
            let meta: CADPartMeta
            let node: SCNNode
            let basePos: SIMD3<Float>
            let origAlpha: CGFloat
            let meshPairs: [(node: SCNNode, studioMat: SCNMaterial, blueprintMat: SCNMaterial)]
            let wireframeNodes: [SCNNode]
            let leaderLineNode: SCNNode?
        }

        private var partEntries: [PartEntry] = []
        private var fastenerEntries: [(node: SCNNode, basePos: SIMD3<Float>, explode: SIMD3<Float>)] = []
        private var birdNode: SCNNode?
        private var lastCameraTrigger = 0
        private var isSpinning = false
        private var lastBlueprintMode: Bool? = nil

        // Cached procedural 3D-printed textures
        private lazy var plaTex = PrintedTextureFactory.makeFDMTexture(
            baseColor: UIColor(red: 0.925, green: 0.906, blue: 0.855, alpha: 1.0),
            carbonSpeckle: false
        )
        private lazy var placfTex = PrintedTextureFactory.makeFDMTexture(
            baseColor: UIColor(red: 0.145, green: 0.165, blue: 0.185, alpha: 1.0),
            carbonSpeckle: true
        )
        private lazy var tpuOrangeTex = PrintedTextureFactory.makeFDMTexture(
            baseColor: UIColor(red: 0.85, green: 0.337, blue: 0.212, alpha: 1.0),
            carbonSpeckle: false
        )
        private lazy var tpuDarkTex = PrintedTextureFactory.makeFDMTexture(
            baseColor: UIColor(red: 0.22, green: 0.24, blue: 0.265, alpha: 1.0),
            carbonSpeckle: false
        )

        init(parent: FeederSceneKitView) {
            self.parent = parent
        }

        func setupScene(scene: SCNScene, view: SCNView) {
            let cam = SCNCamera()
            cam.fieldOfView = 39
            cam.zNear = 0.5
            cam.zFar = 400
            cameraNode.camera = cam
            cameraNode.position = SCNVector3(24, 14, 34)
            cameraNode.look(at: SCNVector3(0, 0.8, 1.5))
            scene.rootNode.addChildNode(cameraNode)
            view.pointOfView = cameraNode

            // 3-Point Studio Lighting
            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.color = UIColor(white: 0.58, alpha: 1)
            scene.rootNode.addChildNode(ambient)

            let key = SCNNode()
            key.light = SCNLight()
            key.light?.type = .directional
            key.light?.intensity = 1200
            key.light?.color = UIColor(red: 1.0, green: 0.97, blue: 0.92, alpha: 1.0)
            key.position = SCNVector3(24, 34, 28)
            key.look(at: SCNVector3Zero)
            scene.rootNode.addChildNode(key)

            let rim = SCNNode()
            rim.light = SCNLight()
            rim.light?.type = .directional
            rim.light?.intensity = 560
            rim.light?.color = UIColor(red: 0.49, green: 0.78, blue: 0.71, alpha: 1.0)
            rim.position = SCNVector3(-24, 14, -22)
            rim.look(at: SCNVector3Zero)
            scene.rootNode.addChildNode(rim)

            // Studio Floor Disk
            let floorDisk = SCNCylinder(radius: 26, height: 0.12)
            floorDisk.firstMaterial?.diffuse.contents = UIColor(red: 0.085, green: 0.165, blue: 0.145, alpha: 1.0)
            floorDisk.firstMaterial?.roughness.contents = 0.85
            studioFloorNode = SCNNode(geometry: floorDisk)
            studioFloorNode.position = SCNVector3(0, -10.4, 0)
            scene.rootNode.addChildNode(studioFloorNode)

            // Blueprint CAD Drafting Grid Plane
            let gridPlane = SCNPlane(width: 58, height: 58)
            let gridMat = SCNMaterial()
            gridMat.diffuse.contents = PrintedTextureFactory.makeBlueprintGridTexture()
            gridMat.diffuse.wrapS = .repeat
            gridMat.diffuse.wrapT = .repeat
            gridMat.diffuse.contentsTransform = SCNMatrix4MakeScale(3, 3, 1)
            gridMat.isDoubleSided = true
            gridMat.lightingModel = .constant
            gridPlane.firstMaterial = gridMat
            blueprintFloorNode = SCNNode(geometry: gridPlane)
            blueprintFloorNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
            blueprintFloorNode.position = SCNVector3(0, -10.35, 0)
            blueprintFloorNode.isHidden = true
            scene.rootNode.addChildNode(blueprintFloorNode)

            rootNode.position = SCNVector3(0, -1.0, 0)
            scene.rootNode.addChildNode(rootNode)

            buildAllParts()
        }

        private func mat(_ hex: UInt32, roughness: CGFloat = 0.6, metalness: CGFloat = 0.08, alpha: CGFloat = 1.0, texture: UIImage? = nil) -> SCNMaterial {
            let m = SCNMaterial()
            m.lightingModel = .physicallyBased
            if let tex = texture {
                m.diffuse.contents = tex
                m.diffuse.wrapS = .repeat
                m.diffuse.wrapT = .repeat
                m.diffuse.contentsTransform = SCNMatrix4MakeScale(2.5, 2.5, 1)
            } else {
                let r = CGFloat((hex >> 16) & 0xFF) / 255.0
                let g = CGFloat((hex >> 8) & 0xFF) / 255.0
                let b = CGFloat(hex & 0xFF) / 255.0
                m.diffuse.contents = UIColor(red: r, green: g, blue: b, alpha: alpha)
            }
            m.roughness.contents = roughness
            m.metalness.contents = metalness
            m.transparency = alpha
            return m
        }

        private func box(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ m: SCNMaterial, pos: SIMD3<Float> = .zero, rotX: Float = 0, rotY: Float = 0, rotZ: Float = 0) -> SCNNode {
            let geom = SCNBox(width: w, height: h, length: d, chamferRadius: min(w, h, d) * 0.07)
            geom.firstMaterial = m.copy() as? SCNMaterial
            let n = SCNNode(geometry: geom)
            n.position = SCNVector3(pos.x, pos.y, pos.z)
            n.eulerAngles = SCNVector3(rotX, rotY, rotZ)
            return n
        }

        /// True rounded-corner extruded 3D-printed shell (matches OpenSCAD R=10mm corner radii + chamfered edges!)
        private func extrudedRoundedShell(
            w: CGFloat,
            d: CGFloat,
            height: CGFloat,
            wall: CGFloat,
            cornerR: CGFloat,
            _ m: SCNMaterial
        ) -> SCNNode {
            let path = UIBezierPath(roundedRect: CGRect(x: -w / 2, y: -d / 2, width: w, height: d), cornerRadius: cornerR)
            if wall > 0 {
                let iw = max(0.2, w - 2 * wall)
                let id = max(0.2, d - 2 * wall)
                let ir = max(0.1, cornerR - wall)
                let hole = UIBezierPath(roundedRect: CGRect(x: -iw / 2, y: -id / 2, width: iw, height: id), cornerRadius: ir)
                path.append(hole.reversing())
                path.usesEvenOddFillRule = true
            }
            let shape = SCNShape(path: path, extrusionDepth: height)
            shape.chamferRadius = 0.07
            shape.firstMaterial = m.copy() as? SCNMaterial
            let n = SCNNode(geometry: shape)
            // Extrudes along Z; rotateX(-pi/2) stands it vertically along Y
            n.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
            return n
        }

        /// Extruded rounded rectangular frame facing Z (doors, shrouds, gaskets)
        private func extrudedRoundedFrame(
            outerW: CGFloat,
            outerH: CGFloat,
            innerW: CGFloat,
            innerH: CGFloat,
            depth: CGFloat,
            cornerR: CGFloat,
            _ m: SCNMaterial
        ) -> SCNNode {
            let path = UIBezierPath(roundedRect: CGRect(x: -outerW / 2, y: -outerH / 2, width: outerW, height: outerH), cornerRadius: cornerR)
            let hole = UIBezierPath(roundedRect: CGRect(x: -innerW / 2, y: -innerH / 2, width: innerW, height: innerH), cornerRadius: max(0.1, cornerR * 0.45))
            path.append(hole.reversing())
            path.usesEvenOddFillRule = true
            let shape = SCNShape(path: path, extrusionDepth: depth)
            shape.chamferRadius = 0.05
            shape.firstMaterial = m.copy() as? SCNMaterial
            return SCNNode(geometry: shape)
        }

        /// Upward trapezoidal dovetail roof rail matching feeder_parametric.scad
        private func dovetailRail(length: CGFloat, _ m: SCNMaterial) -> SCNNode {
            let p = UIBezierPath()
            p.move(to: CGPoint(x: -0.5, y: 0))
            p.addLine(to: CGPoint(x: 0.5, y: 0))
            p.addLine(to: CGPoint(x: 0.82, y: 0.62))
            p.addLine(to: CGPoint(x: -0.82, y: 0.62))
            p.close()
            let shape = SCNShape(path: p, extrusionDepth: length)
            shape.chamferRadius = 0.04
            shape.firstMaterial = m.copy() as? SCNMaterial
            return SCNNode(geometry: shape)
        }

        /// Side wall with a crisp 45° diamond seed-viewing window cutout
        private func diamondWindowPanel(width: CGFloat, height: CGFloat, thickness: CGFloat, _ m: SCNMaterial) -> SCNNode {
            let p = UIBezierPath(rect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
            let dw: CGFloat = 1.9
            let dh: CGFloat = 3.6
            let d = UIBezierPath()
            d.move(to: CGPoint(x: 0, y: dh))
            d.addLine(to: CGPoint(x: dw, y: 0))
            d.addLine(to: CGPoint(x: 0, y: -dh))
            d.addLine(to: CGPoint(x: -dw, y: 0))
            d.close()
            p.append(d.reversing())
            p.usesEvenOddFillRule = true
            let shape = SCNShape(path: p, extrusionDepth: thickness)
            shape.chamferRadius = 0.03
            shape.firstMaterial = m.copy() as? SCNMaterial
            return SCNNode(geometry: shape)
        }

        /// Front base wall with support-free 76×23 mm arched seed mouth
        private func archedMouthWall(_ m: SCNMaterial) -> SCNNode {
            let p = UIBezierPath(rect: CGRect(x: -6.2, y: -2.1, width: 12.4, height: 4.2))
            let arch = UIBezierPath()
            arch.move(to: CGPoint(x: -3.8, y: -2.1))
            arch.addLine(to: CGPoint(x: -3.8, y: -0.6))
            arch.addQuadCurve(to: CGPoint(x: 3.8, y: -0.6), controlPoint: CGPoint(x: 0, y: 1.0))
            arch.addLine(to: CGPoint(x: 3.8, y: -2.1))
            arch.close()
            p.append(arch.reversing())
            p.usesEvenOddFillRule = true
            let shape = SCNShape(path: p, extrusionDepth: 0.45)
            shape.chamferRadius = 0.04
            shape.firstMaterial = m.copy() as? SCNMaterial
            return SCNNode(geometry: shape)
        }

        /// Thin blueprint trajectory guide line between assembled & exploded positions
        private func makeLeaderLine(from start: SIMD3<Float>, to end: SIMD3<Float>) -> SCNNode {
            let diff = end - start
            let dist = simd_length(diff)
            let cyl = SCNCylinder(radius: 0.045, height: CGFloat(max(0.1, dist)))
            let lm = SCNMaterial()
            lm.lightingModel = .constant
            lm.diffuse.contents = UIColor(red: 0.40, green: 0.78, blue: 1.0, alpha: 0.65)
            cyl.firstMaterial = lm
            let node = SCNNode(geometry: cyl)
            let mid = (start + end) * 0.5
            node.position = SCNVector3(mid.x, mid.y, mid.z)
            let up = SIMD3<Float>(0, 1, 0)
            let dir = simd_normalize(diff)
            let dot = simd_dot(up, dir)
            if abs(dot) < 0.9999 {
                let axis = simd_normalize(simd_cross(up, dir))
                let angle = acos(max(-1, min(1, dot)))
                node.simdOrientation = simd_quatf(angle: angle, axis: axis)
            } else if dot < 0 {
                node.eulerAngles = SCNVector3(Float.pi, 0, 0)
            }
            node.isHidden = true
            return node
        }

        private func registerPart(_ id: String, node: SCNNode, basePos: SIMD3<Float>, origAlpha: CGFloat = 1.0) {
            guard let meta = CADPartMeta.allParts.first(where: { $0.id == id }) else { return }
            node.name = id
            node.position = SCNVector3(basePos.x, basePos.y, basePos.z)

            let isFastener = (id == "SCR1" || id == "INS1")
            let bpFillColor: UIColor = (id == "BIRD1")
                ? UIColor(red: 0.94, green: 0.44, blue: 0.30, alpha: 0.9)
                : (meta.category == "PLA-CF"
                    ? UIColor(red: 0.08, green: 0.25, blue: 0.44, alpha: 0.80)
                    : UIColor(red: 0.07, green: 0.21, blue: 0.36, alpha: 0.74))

            var pairs: [(SCNNode, SCNMaterial, SCNMaterial)] = []
            var wireframes: [SCNNode] = []

            func walk(_ cur: SCNNode) {
                cur.name = id
                if let geom = cur.geometry, let studioMat = geom.firstMaterial {
                    let bpMat = SCNMaterial()
                    bpMat.lightingModel = .physicallyBased
                    bpMat.diffuse.contents = bpFillColor
                    bpMat.roughness.contents = 0.42
                    bpMat.metalness.contents = 0.08
                    bpMat.transparency = (id == "BIRD1") ? 0.92 : 0.76
                    pairs.append((cur, studioMat, bpMat))

                    if !isFastener {
                        if let wfGeom = geom.copy() as? SCNGeometry {
                            let wfMat = SCNMaterial()
                            wfMat.lightingModel = .constant
                            wfMat.diffuse.contents = (id == "BIRD1")
                                ? UIColor(red: 1.0, green: 0.78, blue: 0.65, alpha: 0.85)
                                : UIColor(red: 0.48, green: 0.84, blue: 1.0, alpha: 0.78)
                            wfMat.fillMode = .lines
                            wfMat.isDoubleSided = true
                            wfGeom.materials = [wfMat]
                            let wfNode = SCNNode(geometry: wfGeom)
                            wfNode.scale = SCNVector3(1.003, 1.003, 1.003)
                            wfNode.isHidden = true
                            wfNode.name = id
                            cur.addChildNode(wfNode)
                            wireframes.append(wfNode)
                        }
                    }
                }
                for child in cur.childNodes where !wireframes.contains(child) {
                    walk(child)
                }
            }
            walk(node)

            var leader: SCNNode? = nil
            if !isFastener && simd_length_squared(meta.explode) > 0.25 {
                let line = makeLeaderLine(from: basePos, to: basePos + meta.explode)
                rootNode.addChildNode(line)
                leader = line
            }

            rootNode.addChildNode(node)
            partEntries.append(PartEntry(
                meta: meta,
                node: node,
                basePos: basePos,
                origAlpha: origAlpha,
                meshPairs: pairs,
                wireframeNodes: wireframes,
                leaderLineNode: leader
            ))
        }

        private func buildAllParts() {
            let pla = mat(0xECE7DA, roughness: 0.64, metalness: 0.04, texture: plaTex)
            let placf = mat(0x24292E, roughness: 0.48, metalness: 0.24, texture: placfTex)
            let tpuDark = mat(0x383D43, roughness: 0.86, metalness: 0.02, texture: tpuDarkTex)
            let tpuOrange = mat(0xD95636, roughness: 0.72, metalness: 0.04, texture: tpuOrangeTex)
            let acrylic = mat(0xB8ECFF, roughness: 0.08, metalness: 0.05, alpha: 0.40)
            let pcbGreen = mat(0x1B6E44, roughness: 0.45, metalness: 0.15)
            let pcbBlack = mat(0x161A1D, roughness: 0.40, metalness: 0.22)
            let pcbBlue = mat(0x1B4B7A, roughness: 0.42, metalness: 0.18)
            let solar = mat(0x111822, roughness: 0.22, metalness: 0.50)
            let cell = mat(0x4CA683, roughness: 0.35, metalness: 0.20)
            let steel = mat(0xD4DBE0, roughness: 0.25, metalness: 0.88)
            let brass = mat(0xD4A438, roughness: 0.30, metalness: 0.85)
            let seed = mat(0x6F593B, roughness: 0.92, metalness: 0.0)
            let pirWhite = mat(0xF4F2EB, roughness: 0.50, metalness: 0.0)

            // --- BIRD1: Sculpted 3D Perched Northern Cardinal ---
            do {
                let bird = buildNorthernCardinalNode()
                birdNode = bird
                registerPart("BIRD1", node: bird, basePos: SIMD3(0, -3.55, 15.2))
            }

            // --- P1A: Rounded Upper-Front Hopper + 45° Diamond Windows + Stepped Dry Camera Pod + Dovetail Rails ---
            do {
                let g = SCNNode()
                // Rounded perimeter hopper shell (R=10 mm corners!)
                g.addChildNode(extrudedRoundedShell(w: 14.4, d: 7.8, height: 12.2, wall: 0.34, cornerR: 1.0, pla))

                // 45° Diamond Side Window Bezels (left & right)
                for sx: Float in [-1, 1] {
                    let dp = diamondWindowPanel(width: 5.4, height: 11.4, thickness: 0.32, pla)
                    dp.eulerAngles = SCNVector3(0, Float.pi / 2, 0)
                    dp.position = SCNVector3(sx * 7.04, 0, 0)
                    g.addChildNode(dp)
                }

                // Stepped Sealed Dry Camera Pod (84×64 front flange -> 61.2 mm inner housing)
                let flange = extrudedRoundedFrame(outerW: 8.4, outerH: 6.4, innerW: 5.4, innerH: 4.0, depth: 0.65, cornerR: 0.45, pla)
                flange.position = SCNVector3(0, -0.7, 3.62)
                g.addChildNode(flange)
                g.addChildNode(box(6.12, 5.4, 3.4, pla, pos: SIMD3(0, -0.7, 1.8)))
                // 45° Top Seed Deflector Roof + Bottom Keel
                g.addChildNode(box(6.2, 0.38, 4.4, pla, pos: SIMD3(0, 2.75, 1.85), rotX: Float.pi / 4))
                g.addChildNode(box(6.2, 0.38, 3.8, pla, pos: SIMD3(0, -3.9, 1.85), rotX: -Float.pi / 4))

                // Teardrop Wire Conduit crossing to P1C
                let pipe = SCNNode(geometry: SCNCylinder(radius: 0.88, height: 4.1))
                pipe.geometry?.firstMaterial = pla.copy() as? SCNMaterial
                pipe.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                pipe.position = SCNVector3(0, 1.1, -1.7)
                g.addChildNode(pipe)

                // Upward Trapezoidal Dovetail Roof Rails
                for sx: Float in [-1, 1] {
                    let rail = dovetailRail(length: 6.8, pla)
                    rail.position = SCNVector3(sx * 5.75, 6.1, 0)
                    g.addChildNode(rail)
                }

                // Sunflower seed level visible inside hopper
                g.addChildNode(box(12.2, 5.4, 3.0, seed, pos: SIMD3(0, -3.1, -1.9)))
                registerPart("P1A", node: g, basePos: SIMD3(0, 3.3, 2.6))
            }

            // --- P1C: Seamless Rear Electronics Box + 6 mm Thermal Air-Gap Divider + Dovetail Rails ---
            do {
                let g = SCNNode()
                g.addChildNode(extrudedRoundedShell(w: 14.4, d: 4.6, height: 12.2, wall: 0.36, cornerR: 1.0, pla))
                // 6 mm Thermal Shadow Air-Gap Front Wall + Roof Cap
                g.addChildNode(box(13.6, 11.8, 0.4, pla, pos: SIMD3(0, 0, 2.15)))
                g.addChildNode(box(13.8, 0.42, 4.4, pla, pos: SIMD3(0, 5.9, 0)))
                // Rear TPU gasket seat frame
                let rf = extrudedRoundedFrame(outerW: 13.6, outerH: 11.4, innerW: 10.8, innerH: 9.2, depth: 0.45, cornerR: 0.7, pla)
                rf.position = SCNVector3(0, 0, -2.15)
                g.addChildNode(rf)
                for sx: Float in [-1, 1] {
                    let rail = dovetailRail(length: 4.2, pla)
                    rail.position = SCNVector3(sx * 5.75, 6.1, 0.1)
                    g.addChildNode(rail)
                }
                registerPart("P1C", node: g, basePos: SIMD3(0, 3.3, -4.1))
            }

            // --- P1B: Rounded Lower Base Pedestal + 38° Seed Ramp + 76×23 mm Arched Mouth ---
            do {
                let g = SCNNode()
                g.addChildNode(extrudedRoundedShell(w: 14.4, d: 13.0, height: 4.2, wall: 0.52, cornerR: 1.0, pla))
                g.addChildNode(box(13.4, 0.45, 12.0, pla, pos: SIMD3(0, -1.9, 0)))
                // 76×23 mm Support-Free Arched Front Seed Mouth
                let mouth = archedMouthWall(pla)
                mouth.position = SCNVector3(0, 0, 6.2)
                g.addChildNode(mouth)
                // 38° Internal Gravity Seed Ramp
                g.addChildNode(box(11.4, 0.42, 7.6, pla, pos: SIMD3(0, 0.25, 2.3), rotX: 0.66))
                // Rear electronics bulkhead
                g.addChildNode(box(12.2, 3.8, 0.5, pla, pos: SIMD3(0, 0, -1.4)))
                // Twin Front Dovetail Tray Locks
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(1.1, 2.2, 0.85, pla, pos: SIMD3(sx * 4.8, -0.4, 6.6)))
                }
                registerPart("P1B", node: g, basePos: SIMD3(0, -5.0, 0))
            }

            // --- P1D: Rounded Quick-Detach Washable Seed Tray + 10 Weep Slots + Rear U-Notch ---
            do {
                let g = SCNNode()
                g.addChildNode(extrudedRoundedShell(w: 13.6, d: 7.6, height: 3.4, wall: 0.72, cornerR: 1.0, pla))
                // 10 Storm-Drainage Weep Slots Floor
                var x: Float = -4.6
                while x <= 4.65 {
                    g.addChildNode(box(0.52, 0.45, 6.4, pla, pos: SIMD3(x, -1.42, 0)))
                    x += 0.92
                }
                // Reinforced front perch M3 bosses & rear U-notch flanking locks
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(1.6, 3.0, 1.4, pla, pos: SIMD3(sx * 5.6, -0.1, 2.9)))
                    g.addChildNode(box(1.6, 3.0, 1.2, pla, pos: SIMD3(sx * 4.8, -0.1, -3.2)))
                }
                registerPart("P1D", node: g, basePos: SIMD3(0, -5.5, 10.2))
            }

            // --- P2: Rounded Slim-Eave Sliding Rain Roof + Coffered Watershed Crown ---
            do {
                let g = SCNNode()
                let eave = extrudedRoundedShell(w: 17.6, d: 20.4, height: 0.46, wall: 0, cornerR: 1.0, pla)
                let crown = extrudedRoundedShell(w: 14.6, d: 15.8, height: 0.84, wall: 2.1, cornerR: 0.85, pla)
                crown.position = SCNVector3(0, 0.65, -0.3)
                crown.eulerAngles = SCNVector3(-Float.pi / 2 + 0.05, 0, 0)
                g.addChildNode(eave)
                g.addChildNode(crown)
                registerPart("P2", node: g, basePos: SIMD3(0, 10.1, 1.1))
            }

            // --- P3: Rounded Rear Weatherproof Service Door + Blind Magnet Target ---
            do {
                let g = SCNNode()
                let door = extrudedRoundedShell(w: 13.6, d: 10.8, height: 0.52, wall: 0, cornerR: 0.8, pla)
                door.eulerAngles = SCNVector3(0, 0, 0) // stands vertically facing Z
                let bead = extrudedRoundedFrame(outerW: 11.0, outerH: 9.2, innerW: 10.3, innerH: 8.5, depth: 0.22, cornerR: 0.45, pla)
                bead.position = SCNVector3(0, 0, 0.34)
                let magRing = SCNNode(geometry: SCNTorus(ringRadius: 0.62, pipeRadius: 0.08))
                magRing.geometry?.firstMaterial = tpuOrange.copy() as? SCNMaterial
                magRing.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                magRing.position = SCNVector3(4.1, 3.0, -0.32)
                g.addChildNode(door)
                g.addChildNode(bead)
                g.addChildNode(magRing)
                registerPart("P3", node: g, basePos: SIMD3(0, 3.3, -7.0))
            }

            // --- P4..P9: Matte Black PLA-CF Carbon-Fiber Parts ---
            do {
                let g = SCNNode()
                g.addChildNode(extrudedRoundedFrame(outerW: 8.4, outerH: 6.4, innerW: 5.4, innerH: 4.0, depth: 0.7, cornerR: 0.4, placf))
                let hood = extrudedRoundedFrame(outerW: 6.8, outerH: 5.0, innerW: 5.2, innerH: 3.6, depth: 3.4, cornerR: 0.35, placf)
                hood.eulerAngles = SCNVector3(0.314, 0, 0) // exact 18 deg
                hood.position = SCNVector3(0, -0.2, 1.7)
                g.addChildNode(hood)
                g.addChildNode(box(5.2, 0.32, 2.2, placf, pos: SIMD3(0, -0.9, 1.4), rotX: 0.314))
                registerPart("P4", node: g, basePos: SIMD3(0, 2.4, 7.0))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(9.8, 9.8, 0.34, placf))
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(0.4, 9.4, 2.3, placf, pos: SIMD3(sx * 4.7, 0, -1.1)))
                }
                registerPart("P5", node: g, basePos: SIMD3(0, 3.3, -3.5))
            }
            do {
                let g = SCNNode()
                g.addChildNode(extrudedRoundedFrame(outerW: 8.3, outerH: 6.3, innerW: 5.2, innerH: 3.8, depth: 0.34, cornerR: 0.3, placf))
                g.addChildNode(box(3.0, 2.8, 1.9, placf, pos: SIMD3(0, 0.4, -0.9), rotX: 0.314))
                g.addChildNode(box(4.2, 1.4, 1.5, placf, pos: SIMD3(0, -1.2, -0.5), rotX: 0.314))
                registerPart("P6", node: g, basePos: SIMD3(0, 2.4, 6.2))
            }
            // P7: 12 mm Vented Solar Standoff Rails with 3 convective airflow windows each!
            do {
                let g = SCNNode()
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(1.6, 0.28, 14.7, placf, pos: SIMD3(sx * 5.15, 0.46, 0)))
                    g.addChildNode(box(1.6, 0.28, 14.7, placf, pos: SIMD3(sx * 5.15, -0.46, 0)))
                    for z: Float in [-6.0, -1.9, 1.9, 6.0] {
                        g.addChildNode(box(1.6, 0.72, 1.7, placf, pos: SIMD3(sx * 5.15, 0, z)))
                    }
                }
                registerPart("P7", node: g, basePos: SIMD3(0, 11.7, 1.1))
            }
            // P8: True 6-sided Hex Core Rod + Twin End Clevis Brackets
            do {
                let g = SCNNode()
                let hexGeom = SCNCylinder(radius: 0.475, height: 12.2)
                hexGeom.radialSegmentCount = 6
                hexGeom.firstMaterial = placf.copy() as? SCNMaterial
                let rod = SCNNode(geometry: hexGeom)
                rod.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
                g.addChildNode(rod)
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(1.6, 1.6, 2.4, placf, pos: SIMD3(sx * 5.6, 0, -1.1)))
                }
                registerPart("P8", node: g, basePos: SIMD3(0, -5.5, 15.2))
            }
            // P9: Lower Rear Pole Bracket with 45° V-Notch Wings
            do {
                let g = SCNNode()
                g.addChildNode(box(8.4, 4.0, 0.8, placf))
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(1.2, 4.0, 2.4, placf, pos: SIMD3(sx * 1.15, 0, -1.4), rotY: sx * 0.22))
                }
                registerPart("P9", node: g, basePos: SIMD3(0, -5.0, -6.9))
            }

            // --- P10..P14B: TPU 95A Gaskets & 12-Flute Ribbed Orange Perch Sleeve ---
            registerPart("P10", node: extrudedRoundedFrame(outerW: 11.0, outerH: 9.2, innerW: 10.45, innerH: 8.65, depth: 0.26, cornerR: 0.48, tpuDark), basePos: SIMD3(0, 3.3, -6.55))
            registerPart("P11", node: extrudedRoundedFrame(outerW: 8.4, outerH: 6.4, innerW: 5.4, innerH: 4.0, depth: 0.22, cornerR: 0.35, tpuDark), basePos: SIMD3(0, 2.4, 6.55))
            do {
                let g = SCNNode()
                let grom = SCNNode(geometry: SCNCylinder(radius: 0.65, height: 0.9))
                grom.geometry?.firstMaterial = tpuDark.copy() as? SCNMaterial
                grom.position = SCNVector3(-2.4, 0, 0)
                let collar = SCNNode(geometry: SCNTorus(ringRadius: 0.55, pipeRadius: 0.16))
                collar.geometry?.firstMaterial = tpuDark.copy() as? SCNMaterial
                collar.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                collar.position = SCNVector3(-1.0, 8.8, 12.6)
                g.addChildNode(grom)
                g.addChildNode(collar)
                registerPart("P12", node: g, basePos: SIMD3(0, -7.2, -4.2))
            }
            do {
                let g = SCNNode()
                let core = SCNNode(geometry: SCNCylinder(radius: 0.76, height: 9.4))
                core.geometry?.firstMaterial = tpuOrange.copy() as? SCNMaterial
                core.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
                g.addChildNode(core)
                for i in 0..<12 {
                    let a = (Float(i) / 12.0) * Float.pi * 2
                    let rib = SCNNode(geometry: SCNCylinder(radius: 0.11, height: 9.2))
                    rib.geometry?.firstMaterial = tpuOrange.copy() as? SCNMaterial
                    rib.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
                    rib.position = SCNVector3(0, cos(a) * 0.76, sin(a) * 0.76)
                    g.addChildNode(rib)
                }
                registerPart("P13", node: g, basePos: SIMD3(0, -5.5, 15.2))
            }
            do {
                let g = extrudedRoundedFrame(outerW: 11.8, outerH: 4.4, innerW: 11.2, innerH: 3.8, depth: 0.26, cornerR: 0.48, tpuDark)
                g.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                registerPart("P14A", node: g, basePos: SIMD3(0, -2.9, -3.9))
            }
            do {
                let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.76, pipeRadius: 0.18))
                ring.geometry?.firstMaterial = tpuDark.copy() as? SCNMaterial
                ring.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                registerPart("P14B", node: ring, basePos: SIMD3(0, 4.2, -1.3))
            }

            // --- OPT1..OPT3: Acrylic Optics ---
            registerPart("OPT1", node: box(5.5, 4.0, 0.22, acrylic, rotX: 0.314), basePos: SIMD3(0, 2.2, 9.7), origAlpha: 0.40)
            registerPart("OPT2", node: box(1.2, 0.7, 0.10, acrylic, rotX: 0.314), basePos: SIMD3(1.0, 0.9, 9.4), origAlpha: 0.40)
            do {
                let g = SCNNode()
                for sx: Float in [-1, 1] {
                    g.addChildNode(box(0.22, 8.2, 3.6, acrylic, pos: SIMD3(sx * 7.22, 0, 0)))
                }
                registerPart("OPT3", node: g, basePos: SIMD3(0, 3.3, 2.6), origAlpha: 0.40)
            }

            // --- Electronics: U1..U6, B1, PV1, SW1, ANT1, MSH1 ---
            do {
                let g = SCNNode()
                g.addChildNode(box(2.1, 1.8, 0.35, pcbBlack))
                g.addChildNode(box(0.9, 0.35, 0.6, steel, pos: SIMD3(0, -0.95, 0)))
                let barrel = SCNNode(geometry: SCNCylinder(radius: 0.46, height: 0.9))
                barrel.geometry?.firstMaterial = pcbBlack.copy() as? SCNMaterial
                barrel.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                barrel.position = SCNVector3(0, 0.15, 0.55)
                let lens = SCNNode(geometry: SCNCylinder(radius: 0.26, height: 0.16))
                lens.geometry?.firstMaterial = solar.copy() as? SCNMaterial
                lens.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
                lens.position = SCNVector3(0, 0.15, 1.0)
                g.addChildNode(barrel)
                g.addChildNode(lens)
                g.eulerAngles = SCNVector3(0.314, 0, 0)
                registerPart("U1", node: g, basePos: SIMD3(0, 2.6, 6.7))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(1.3, 1.0, 0.22, pcbGreen))
                g.addChildNode(box(0.5, 0.3, 0.15, pcbBlack, pos: SIMD3(0, 0, 0.16)))
                g.eulerAngles = SCNVector3(0.314, 0, 0)
                registerPart("U2", node: g, basePos: SIMD3(1.0, 1.1, 6.9))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(1.0, 1.2, 0.2, pcbGreen))
                let dome = SCNNode(geometry: SCNSphere(radius: 0.52))
                dome.geometry?.firstMaterial = pirWhite.copy() as? SCNMaterial
                dome.position = SCNVector3(0, 0, 0.12)
                g.addChildNode(dome)
                g.eulerAngles = SCNVector3(0.314, 0, 0)
                registerPart("U3", node: g, basePos: SIMD3(-1.0, 1.1, 6.9))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(4.0, 2.8, 0.25, pcbBlue))
                g.addChildNode(box(0.75, 0.55, 0.5, pirWhite, pos: SIMD3(-1.3, -0.8, -0.3)))
                registerPart("U4", node: g, basePos: SIMD3(-1.4, 5.2, -4.1))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(2.4, 2.2, 0.22, pcbGreen))
                registerPart("U5/U6", node: g, basePos: SIMD3(2.4, 5.2, -4.1))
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
                registerPart("PV1", node: g, basePos: SIMD3(0, 12.5, 1.1))
            }
            do {
                let g = SCNNode()
                let glass = SCNNode(geometry: SCNCylinder(radius: 0.14, height: 1.4))
                glass.geometry?.firstMaterial = acrylic.copy() as? SCNMaterial
                let lead = SCNNode(geometry: SCNCylinder(radius: 0.04, height: 2.2))
                lead.geometry?.firstMaterial = steel.copy() as? SCNMaterial
                g.addChildNode(glass)
                g.addChildNode(lead)
                registerPart("SW1", node: g, basePos: SIMD3(4.1, 6.3, -6.7))
            }
            do {
                let g = SCNNode()
                g.addChildNode(box(0.15, 3.8, 1.2, pcbBlack))
                g.addChildNode(box(0.18, 3.2, 0.5, brass))
                registerPart("ANT1", node: g, basePos: SIMD3(-6.4, 3.3, -4.1))
            }
            do {
                let disc = SCNNode(geometry: SCNCylinder(radius: 0.75, height: 0.12))
                disc.geometry?.firstMaterial = steel.copy() as? SCNMaterial
                registerPart("MSH1", node: disc, basePos: SIMD3(2.4, -7.0, -4.2))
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
                        addScrew(SIMD3(sx * 3.4, 2.4 + sy * 2.4, 7.6), SIMD3(0, 2.4, 18.8), axis: "z", dir: 1)
                    }
                    for dy: Float in [-4.5, 0, 4.5] {
                        addScrew(SIMD3(sx * 6.1, 3.3 + dy, -7.4), SIMD3(0, 2.4, -20.0), axis: "z", dir: -1)
                    }
                    addScrew(SIMD3(sx * 5.6, -5.5, 15.8), SIMD3(0, -5.4, 21.6), axis: "z", dir: 1)
                    for sz: Float in [-5.8, 5.8] {
                        addScrew(SIMD3(sx * 5.15, 12.4, 1.1 + sz), SIMD3(0, 17.8, 0), axis: "y", dir: 1)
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
                        addInsert(SIMD3(sx * 3.4, 2.4 + sy * 2.4, 6.2), SIMD3(0, 2.4, 4.4), axis: "z")
                    }
                    for dy: Float in [-4.5, 0, 4.5] {
                        addInsert(SIMD3(sx * 6.1, 3.3 + dy, -6.1), SIMD3(0, 2.4, -6.8), axis: "z")
                    }
                    addInsert(SIMD3(sx * 5.6, -5.5, 13.6), SIMD3(0, -5.4, 11.4), axis: "z")
                }
                registerPart("INS1", node: insGroup, basePos: .zero)
            }
        }

        private func buildNorthernCardinalNode() -> SCNNode {
            let bird = SCNNode()
            let crimson = mat(0xC92A2A, roughness: 0.62, metalness: 0.04)
            let darkCrimson = mat(0x9E1F1F, roughness: 0.68, metalness: 0.04)
            let jetBlack = mat(0x141618, roughness: 0.42, metalness: 0.08)
            let beakCoral = mat(0xF06529, roughness: 0.35, metalness: 0.05)
            let legBrown = mat(0x4E3829, roughness: 0.80, metalness: 0.02)

            let body = SCNNode(geometry: SCNSphere(radius: 1.55))
            body.geometry?.firstMaterial = crimson.copy() as? SCNMaterial
            body.scale = SCNVector3(0.85, 0.92, 1.32)
            body.eulerAngles = SCNVector3(-0.32, 0, 0)
            body.position = SCNVector3(0, 0.2, 0)
            bird.addChildNode(body)

            let head = SCNNode(geometry: SCNSphere(radius: 1.02))
            head.geometry?.firstMaterial = crimson.copy() as? SCNMaterial
            head.position = SCNVector3(0, 1.65, -0.85)
            bird.addChildNode(head)

            let crest = SCNNode(geometry: SCNCone(topRadius: 0.04, bottomRadius: 0.58, height: 1.25))
            crest.geometry?.firstMaterial = crimson.copy() as? SCNMaterial
            crest.eulerAngles = SCNVector3(0.45, 0, 0)
            crest.position = SCNVector3(0, 2.75, -0.52)
            bird.addChildNode(crest)

            let mask = SCNNode(geometry: SCNSphere(radius: 0.64))
            mask.geometry?.firstMaterial = jetBlack.copy() as? SCNMaterial
            mask.scale = SCNVector3(0.95, 0.85, 0.72)
            mask.position = SCNVector3(0, 1.48, -1.48)
            bird.addChildNode(mask)

            let beak = SCNNode(geometry: SCNCone(topRadius: 0.03, bottomRadius: 0.38, height: 0.95))
            beak.geometry?.firstMaterial = beakCoral.copy() as? SCNMaterial
            beak.eulerAngles = SCNVector3(-Float.pi / 2 + 0.08, 0, 0)
            beak.position = SCNVector3(0, 1.55, -2.18)
            bird.addChildNode(beak)

            for sx: Float in [-1, 1] {
                let eye = SCNNode(geometry: SCNSphere(radius: 0.14))
                eye.geometry?.firstMaterial = jetBlack.copy() as? SCNMaterial
                eye.position = SCNVector3(sx * 0.68, 1.82, -1.46)
                bird.addChildNode(eye)

                let wing = SCNNode(geometry: SCNSphere(radius: 1.15))
                wing.geometry?.firstMaterial = darkCrimson.copy() as? SCNMaterial
                wing.scale = SCNVector3(0.36, 0.72, 1.45)
                wing.eulerAngles = SCNVector3(-0.36, sx * 0.12, sx * -0.14)
                wing.position = SCNVector3(sx * 1.18, 0.15, 0.35)
                bird.addChildNode(wing)

                let leg = SCNNode(geometry: SCNCylinder(radius: 0.1, height: 1.2))
                leg.geometry?.firstMaterial = legBrown.copy() as? SCNMaterial
                leg.position = SCNVector3(sx * 0.52, -1.1, -0.05)
                bird.addChildNode(leg)

                let foot = SCNNode(geometry: SCNTorus(ringRadius: 0.25, pipeRadius: 0.08))
                foot.geometry?.firstMaterial = legBrown.copy() as? SCNMaterial
                foot.position = SCNVector3(sx * 0.52, -1.68, -0.05)
                bird.addChildNode(foot)
            }

            let tail = SCNNode(geometry: SCNBox(width: 0.95, height: 0.16, length: 3.3, chamferRadius: 0.08))
            tail.geometry?.firstMaterial = darkCrimson.copy() as? SCNMaterial
            tail.eulerAngles = SCNVector3(-0.55, 0, 0)
            tail.position = SCNVector3(0, -1.05, 2.35)
            bird.addChildNode(tail)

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
            blueprint: Bool,
            cutaway: Bool,
            xray: Bool,
            spin: Bool,
            showBird: Bool,
            category: String,
            selectedId: String?,
            cameraPreset: CADCameraPreset,
            cameraTrigger: Int,
            view: SCNView
        ) {
            if lastBlueprintMode != blueprint {
                lastBlueprintMode = blueprint
                view.backgroundColor = blueprint
                    ? UIColor(red: 0.031, green: 0.106, blue: 0.180, alpha: 1.0)
                    : UIColor(red: 0.063, green: 0.114, blue: 0.102, alpha: 1.0)
                studioFloorNode.isHidden = blueprint
                blueprintFloorNode.isHidden = !blueprint
            }

            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.24

            for entry in partEntries {
                if entry.meta.id == "BIRD1" {
                    entry.node.isHidden = !showBird
                }
                if entry.meta.id != "SCR1" && entry.meta.id != "INS1" {
                    let pos = entry.basePos + entry.meta.explode * explode
                    entry.node.position = SCNVector3(pos.x, pos.y, pos.z)
                }

                if let leader = entry.leaderLineNode {
                    leader.isHidden = !((blueprint || explode > 0.12) && explode > 0.04)
                }

                let catMatch = (category == "All") || (entry.meta.category == category)
                let isSelected = (selectedId == entry.meta.id)
                let dimOthers = (selectedId != nil && !isSelected) || !catMatch
                let isCutawayShell = cutaway && ["P1A", "P1C", "P2", "P3"].contains(entry.meta.id) && !isSelected
                let isXrayPLA = (xray && entry.meta.category == "PLA" && !isSelected) || isCutawayShell

                let targetAlpha: CGFloat
                if isSelected {
                    targetAlpha = blueprint ? 0.94 : entry.origAlpha
                } else if isCutawayShell {
                    targetAlpha = 0.13
                } else if isXrayPLA {
                    targetAlpha = 0.18
                } else if dimOthers {
                    targetAlpha = 0.15
                } else {
                    targetAlpha = blueprint ? (entry.meta.id == "BIRD1" ? 0.92 : 0.74) : entry.origAlpha
                }

                for pair in entry.meshPairs {
                    let activeMat = blueprint ? pair.blueprintMat : pair.studioMat
                    pair.node.geometry?.firstMaterial = activeMat
                    activeMat.transparency = targetAlpha
                    activeMat.emission.contents = isSelected
                        ? (blueprint
                            ? UIColor(red: 0.22, green: 0.74, blue: 0.97, alpha: 0.45)
                            : UIColor(red: 0.82, green: 0.30, blue: 0.18, alpha: 0.45))
                        : UIColor.black
                }

                for wf in entry.wireframeNodes {
                    wf.isHidden = !blueprint
                }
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

            if cameraTrigger != lastCameraTrigger {
                lastCameraTrigger = cameraTrigger
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0.45
                switch cameraPreset {
                case .iso:
                    cameraNode.position = SCNVector3(24, 14, 34)
                case .front:
                    cameraNode.position = SCNVector3(0, 2, 40)
                case .side:
                    cameraNode.position = SCNVector3(40, 2, 2)
                case .rear:
                    cameraNode.position = SCNVector3(0, 3, -38)
                }
                cameraNode.look(at: SCNVector3(0, 0.8, 1.5))
                rootNode.eulerAngles = SCNVector3Zero
                view.pointOfView = cameraNode
                SCNTransaction.commit()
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
