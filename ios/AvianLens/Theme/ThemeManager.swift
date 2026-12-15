import SwiftUI
import Combine
import CoreLocation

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

    init(tokens: ThemeColorTokens, glassSurface: Bool = false) {
        self.isDark = tokens.isDark
        self.bg = Color(hex: tokens.bg)
        self.surface = Color(hex: tokens.surface, alpha: glassSurface ? 0.88 : 1.0)
        self.surfaceAlt = Color(hex: tokens.surfaceAlt, alpha: glassSurface ? 0.86 : 1.0)
        self.ink = Color(hex: tokens.ink)
        self.inkSoft = Color(hex: tokens.inkSoft)
        self.border = Color(hex: tokens.border)
        self.brand = Color(hex: tokens.brand)
        self.brandDeep = Color(hex: tokens.brandDeep)
        self.accent = Color(hex: tokens.accent)
        self.accentHover = Color(hex: tokens.accentHover)
        self.amber = Color(hex: tokens.amber)
        self.sageBg = Color(hex: tokens.sageBg)
        self.sageInk = Color(hex: tokens.sageInk)
        self.warnBg = Color(hex: tokens.warnBg)
        self.warnInk = Color(hex: tokens.warnInk)
        self.shadowColor = tokens.isDark ? Color.black.opacity(0.38) : Color(hex: tokens.ink).opacity(0.08)
    }

    static let day = SanctuaryPalette(tokens: BiomeThemeRegistry.pack(for: .classic).day)
    static let night = SanctuaryPalette(tokens: BiomeThemeRegistry.pack(for: .classic).night)
}

@MainActor
final class ThemeManager: NSObject, ObservableObject {
    private static let storageKey = "avianlens_theme_mode_v2"
    private static let biomeStorageKey = "avianlens_biome_mode_v1"
    private static let seasonStorageKey = "avianlens_season_mode_v1"
    private static let watchStyleStorageKey = "avianlens_watch_style_v1"

    @Published var schedule: AppearanceSchedule {
        didSet {
            UserDefaults.standard.set(schedule.rawValue, forKey: Self.storageKey)
            recomputePalette()
        }
    }

    @Published var selectedBiome: SanctuaryBiome {
        didSet {
            UserDefaults.standard.set(selectedBiome.rawValue, forKey: Self.biomeStorageKey)
            if selectedBiome == .auto {
                requestLocationBiomeRefresh()
            }
            recomputePalette()
        }
    }

    @Published var selectedSeason: SanctuarySeason {
        didSet {
            UserDefaults.standard.set(selectedSeason.rawValue, forKey: Self.seasonStorageKey)
            recomputePalette()
        }
    }

    @Published var watchStyle: WatchStylePack {
        didSet {
            UserDefaults.standard.set(watchStyle.rawValue, forKey: Self.watchStyleStorageKey)
            onThemeChanged?()
        }
    }

    /// Gate controlled by `FeatureFlagStore.devBiomeThemes` (OFF in Prod -> Classic Sanctuary; ON in Dev!)
    @Published var biomeThemesFeatureEnabled: Bool = false {
        didSet {
            recomputePalette()
        }
    }

    @Published private(set) var detectedLocationBiome: SanctuaryBiome = .ncBlueRidge
    @Published private(set) var detectedLocationLabel: String = "NC Piedmont & Blue Ridge"
    @Published private(set) var isNightActive: Bool = false
    @Published private(set) var palette: SanctuaryPalette = .day

    var onThemeChanged: (() -> Void)?

    private var timerCancellable: AnyCancellable?
    private let locationManager = CLLocationManager()

    override init() {
        let saved = UserDefaults.standard.string(forKey: Self.storageKey) ?? AppearanceSchedule.auto.rawValue
        self.schedule = AppearanceSchedule(rawValue: saved) ?? .auto

        let savedBiome = UserDefaults.standard.string(forKey: Self.biomeStorageKey) ?? SanctuaryBiome.auto.rawValue
        self.selectedBiome = SanctuaryBiome(rawValue: savedBiome) ?? .auto

        let savedSeason = UserDefaults.standard.string(forKey: Self.seasonStorageKey) ?? SanctuarySeason.auto.rawValue
        self.selectedSeason = SanctuarySeason(rawValue: savedSeason) ?? .auto

        let savedWatchStyle = UserDefaults.standard.string(forKey: Self.watchStyleStorageKey) ?? WatchStylePack.fieldCompass.rawValue
        self.watchStyle = WatchStylePack(rawValue: savedWatchStyle) ?? .fieldCompass

        super.init()

        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyKilometer // Battery-friendly coarse biome check

        recomputePalette()

        // Re-evaluate automatic Day/Night cycle every 60 seconds
        timerCancellable = Timer.publish(every: 60, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.recomputePalette()
            }
    }

    var effectiveBiome: SanctuaryBiome {
        guard biomeThemesFeatureEnabled else { return .classic }
        if selectedBiome == .auto {
            return detectedLocationBiome
        }
        return selectedBiome
    }

    var effectiveSeason: SanctuarySeason {
        selectedSeason.resolved
    }

    var activeBiomeBannerText: String {
        let b = effectiveBiome
        let s = effectiveSeason
        if selectedBiome == .auto {
            return "\(b.emoji) \(detectedLocationLabel) · \(s.emoji) \(s.shortName)"
        }
        return "\(b.emoji) \(b.shortTitle) · \(s.emoji) \(s.shortName)"
    }

    func requestLocationBiomeRefresh() {
        let status = locationManager.authorizationStatus
        if status == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        } else if status == .authorizedWhenInUse || status == .authorizedAlways {
            locationManager.requestLocation()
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
        let tokens = BiomeThemeRegistry.resolvedTokens(
            biome: effectiveBiome,
            season: effectiveSeason,
            isNight: night
        )
        withAnimation(.easeInOut(duration: 0.35)) {
            self.isNightActive = night
            self.palette = SanctuaryPalette(tokens: tokens, glassSurface: biomeThemesFeatureEnabled)
        }
        onThemeChanged?()
    }

    func toggleManualTheme() {
        schedule = isNightActive ? .day : .night
    }

    var preferredColorScheme: ColorScheme {
        isNightActive ? .dark : .light
    }

    var statusDescription: String {
        let cycle = isNightActive ? "Night" : "Day"
        if biomeThemesFeatureEnabled && effectiveBiome != .classic {
            return "\(effectiveBiome.shortTitle) · \(effectiveSeason.shortName) (\(cycle))"
        }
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

extension ThemeManager: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let st = manager.authorizationStatus
        if st == .authorizedWhenInUse || st == .authorizedAlways {
            manager.requestLocation()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let resolved = LocationBiomeResolver.resolve(
            latitude: loc.coordinate.latitude,
            longitude: loc.coordinate.longitude
        )
        Task { @MainActor in
            self.detectedLocationBiome = resolved.biome
            self.detectedLocationLabel = resolved.detailLabel
            self.recomputePalette()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Keep last detected / NC default gracefully when GPS is unavailable indoors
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
