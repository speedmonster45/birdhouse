import SwiftUI
import Combine

enum AppearanceSchedule: String, CaseIterable, Identifiable, Codable {
    case auto = "auto"
    case day = "light"
    case night = "dark"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "Auto — Night Mode 7 PM–7 AM (Time-Based)"
        case .day: return "Always Day (Morning Meadow)"
        case .night: return "Always Night (Twilight Canopy)"
        }
    }
}

struct SanctuaryPalette {
    let isDark: Bool
    let bg: Color
    let surface: Color
    let surfaceAlt: Color
    let ink: Color
    let inkSoft: Color
    let border: Color
    let brand: Color
    let brandDeep: Color
    let accent: Color
    let accentHover: Color
    let amber: Color
    let sageBg: Color
    let sageInk: Color
    let warnBg: Color
    let warnInk: Color
    let shadowColor: Color

    /// Morning Meadow (Daytime: 7:00 AM – 6:59 PM) — exact match to styles.css :root
    static let day = SanctuaryPalette(
        isDark: false,
        bg: Color(hex: 0xF6F4EE),
        surface: Color(hex: 0xFFFFFF),
        surfaceAlt: Color(hex: 0xEFECE3),
        ink: Color(hex: 0x16302B),
        inkSoft: Color(hex: 0x4F6660),
        border: Color(hex: 0xE4DFD3),
        brand: Color(hex: 0x1A433B),
        brandDeep: Color(hex: 0x102A25),
        accent: Color(hex: 0xD14D2F),
        accentHover: Color(hex: 0xB83E22),
        amber: Color(hex: 0xD98A1C),
        sageBg: Color(hex: 0xE4F3EC),
        sageInk: Color(hex: 0x166045),
        warnBg: Color(hex: 0xFFF3DE),
        warnInk: Color(hex: 0x8C5308),
        shadowColor: Color(hex: 0x16302B).opacity(0.08)
    )

    /// Twilight Canopy (Nighttime: 7:00 PM – 6:59 AM) — exact match to styles.css [data-theme="dark"]
    static let night = SanctuaryPalette(
        isDark: true,
        bg: Color(hex: 0x0D1715),
        surface: Color(hex: 0x152421),
        surfaceAlt: Color(hex: 0x1C302C),
        ink: Color(hex: 0xF2EFE9),
        inkSoft: Color(hex: 0x9BB2AC),
        border: Color(hex: 0x253D38),
        brand: Color(hex: 0x14332D),
        brandDeep: Color(hex: 0x0B1D1A),
        accent: Color(hex: 0xE86445),
        accentHover: Color(hex: 0xF2795C),
        amber: Color(hex: 0xF0AA3D),
        sageBg: Color(hex: 0x173B2E),
        sageInk: Color(hex: 0x7EE0B5),
        warnBg: Color(hex: 0x3A2B12),
        warnInk: Color(hex: 0xF6C571),
        shadowColor: Color.black.opacity(0.38)
    )
}

@MainActor
final class ThemeManager: ObservableObject {
    private static let storageKey = "avianlens_theme_mode_v2"

    @Published var schedule: AppearanceSchedule {
        didSet {
            UserDefaults.standard.set(schedule.rawValue, forKey: Self.storageKey)
            recomputePalette()
        }
    }

    @Published private(set) var isNightActive: Bool = false
    @Published private(set) var palette: SanctuaryPalette = .day

    private var timerCancellable: AnyCancellable?

    init() {
        let saved = UserDefaults.standard.string(forKey: Self.storageKey) ?? AppearanceSchedule.auto.rawValue
        self.schedule = AppearanceSchedule(rawValue: saved) ?? .auto
        recomputePalette()

        // Re-evaluate automatic Day/Night cycle every 60 seconds
        timerCancellable = Timer.publish(every: 60, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.recomputePalette()
            }
    }

    static func isNightTimeNow(date: Date = Date()) -> Bool {
        let hr = Calendar.current.component(.hour, from: date)
        return hr >= 19 || hr < 7 // Night mode 7:00 PM – 6:59 AM
    }

    func recomputePalette() {
        let night: Bool
        switch schedule {
        case .auto: night = Self.isNightTimeNow()
        case .day: night = false
        case .night: night = true
        }
        withAnimation(.easeInOut(duration: 0.35)) {
            self.isNightActive = night
            self.palette = night ? .night : .day
        }
    }

    func toggleManualTheme() {
        schedule = isNightActive ? .day : .night
    }

    var preferredColorScheme: ColorScheme {
        isNightActive ? .dark : .light
    }

    var statusDescription: String {
        switch schedule {
        case .auto:
            return isNightActive ? "Auto (Twilight Canopy)" : "Auto (Morning Meadow)"
        case .day:
            return "Manual Day (Morning Meadow)"
        case .night:
            return "Manual Night (Twilight Canopy)"
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

enum SanctuaryFont {
    static func serif(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
}
