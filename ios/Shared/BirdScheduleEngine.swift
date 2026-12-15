import Foundation

// MARK: - Regional Bird Activity Schedule & Exact 3% Wake/Sleep Window Engine
// Shared across iOS & watchOS so both iPhone and Apple Watch know which birds
// should be active right now given Biome, Season, and Time of Day!

public struct TimeWindowMinutes: Codable, Equatable, Hashable {
    /// Minutes since midnight (0...1439)
    public let startMinute: Int
    /// Minutes since midnight (may exceed 1440 if crossing midnight)
    public let endMinute: Int

    public init(startHour: Int, startMinute: Int = 0, endHour: Int, endMinute: Int = 0) {
        self.startMinute = startHour * 60 + startMinute
        let rawEnd = endHour * 60 + endMinute
        self.endMinute = rawEnd <= self.startMinute ? rawEnd + 1440 : rawEnd
    }

    public var durationMinutes: Int {
        max(1, endMinute - startMinute)
    }

    /// Exact minute-of-day that is 3% of the way into this window!
    public var threePercentTriggerMinute: Int {
        let offset = Int((Double(durationMinutes) * 0.03).rounded())
        return (startMinute + max(1, offset)) % 1440
    }

    public var threePercentHour: Int { threePercentTriggerMinute / 60 }
    public var threePercentMinute: Int { threePercentTriggerMinute % 60 }

    public func contains(minuteOfDay: Int) -> Bool {
        if endMinute <= 1440 {
            return minuteOfDay >= startMinute && minuteOfDay <= endMinute
        }
        return minuteOfDay >= startMinute || minuteOfDay <= (endMinute - 1440)
    }

    public func progress(at minuteOfDay: Int) -> Double? {
        guard contains(minuteOfDay: minuteOfDay) else { return nil }
        let adjusted = (endMinute > 1440 && minuteOfDay < startMinute) ? (minuteOfDay + 1440) : minuteOfDay
        return max(0.0, min(1.0, Double(adjusted - startMinute) / Double(durationMinutes)))
    }

    public var formattedRange: String {
        "\(Self.format(startMinute % 1440))–\(Self.format(endMinute % 1440))"
    }

    public var formattedThreePercentTime: String {
        Self.format(threePercentTriggerMinute)
    }

    public static func format(_ minuteOfDay: Int) -> String {
        let m = ((minuteOfDay % 1440) + 1440) % 1440
        let h24 = m / 60
        let min = m % 60
        let h12 = h24 % 12 == 0 ? 12 : h24 % 12
        let ampm = h24 < 12 ? "AM" : "PM"
        return String(format: "%d:%02d %@", h12, min, ampm)
    }
}

public enum BirdActivityPhase: String, Codable {
    case wakeChorus = "Wake Chorus"
    case foraging = "Active Foraging"
    case roosting = "Evening Roost"
    case resting = "Quiet / Resting"

    public var emoji: String {
        switch self {
        case .wakeChorus: return "🌅"
        case .foraging: return "☀️"
        case .roosting: return "🌙"
        case .resting: return "💤"
        }
    }
}

public struct BirdScheduleProfile: Identifiable, Hashable {
    public let id: String
    public let species: String
    public let biomes: [SanctuaryBiome]
    public let seasons: [SanctuarySeason] // empty = year-round
    public let wakeWindow: TimeWindowMinutes
    public let sleepWindow: TimeWindowMinutes
    public let peakListeningTip: String
    public let bestSightingSpot: String
    public let isNocturnal: Bool
    public let accentHex: UInt32

    public func currentPhase(at date: Date = Date()) -> BirdActivityPhase {
        let cal = Calendar.current
        let mod = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
        if wakeWindow.contains(minuteOfDay: mod) { return .wakeChorus }
        if sleepWindow.contains(minuteOfDay: mod) { return .roosting }
        if !isNocturnal {
            if mod > (wakeWindow.endMinute % 1440) && mod < (sleepWindow.startMinute % 1440) {
                return .foraging
            }
        }
        return .resting
    }

    public func isActiveNow(at date: Date = Date()) -> Bool {
        currentPhase(at: date) != .resting
    }

    public func currentWindowProgress(at date: Date = Date()) -> Double? {
        let cal = Calendar.current
        let mod = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
        if let p = wakeWindow.progress(at: mod) { return p }
        if let p = sleepWindow.progress(at: mod) { return p }
        return nil
    }
}

public enum BirdScheduleEngine {
    public static let catalog: [BirdScheduleProfile] = [
        // --- NC Blue Ridge, Piedmont & Classic Sanctuary ---
        BirdScheduleProfile(
            id: "northern-cardinal",
            species: "Northern Cardinal",
            biomes: [.classic, .ncBlueRidge, .nationalPark, .swampWetlands],
            seasons: [],
            wakeWindow: TimeWindowMinutes(startHour: 6, startMinute: 0, endHour: 9, endMinute: 0),
            sleepWindow: TimeWindowMinutes(startHour: 17, startMinute: 30, endHour: 19, endMinute: 30),
            peakListeningTip: "First to arrive at dawn and last at dusk — clear 'cheer-cheer-cheer' whistles.",
            bestSightingSpot: "Black-oil sunflower feeders & dense shrub edges",
            isNocturnal: false,
            accentHex: 0xD14D2F
        ),
        BirdScheduleProfile(
            id: "carolina-wren",
            species: "Carolina Wren",
            biomes: [.classic, .ncBlueRidge, .ncCoastOcean, .swampWetlands],
            seasons: [],
            wakeWindow: TimeWindowMinutes(startHour: 6, startMinute: 15, endHour: 9, endMinute: 30),
            sleepWindow: TimeWindowMinutes(startHour: 17, startMinute: 0, endHour: 18, endMinute: 45),
            peakListeningTip: "Loud, ringing 'tea-kettle, tea-kettle' song bursts right after sunrise.",
            bestSightingSpot: "Brush piles, porch eaves & mossy woodland trails",
            isNocturnal: false,
            accentHex: 0xB86B35
        ),
        BirdScheduleProfile(
            id: "tufted-titmouse",
            species: "Tufted Titmouse",
            biomes: [.classic, .ncBlueRidge, .nationalPark],
            seasons: [],
            wakeWindow: TimeWindowMinutes(startHour: 6, startMinute: 30, endHour: 10, endMinute: 0),
            sleepWindow: TimeWindowMinutes(startHour: 16, startMinute: 45, endHour: 18, endMinute: 30),
            peakListeningTip: "Clear 'peter-peter-peter' whistle echoing through oak & pine canopy.",
            bestSightingSpot: "Hardwood tree limbs & peanut/sunflower feeders",
            isNocturnal: false,
            accentHex: 0x6B7F8E
        ),
        BirdScheduleProfile(
            id: "barred-owl",
            species: "Barred Owl",
            biomes: [.ncBlueRidge, .swampWetlands, .nationalPark, .mnNorthwoods],
            seasons: [],
            wakeWindow: TimeWindowMinutes(startHour: 19, startMinute: 30, endHour: 23, endMinute: 0),
            sleepWindow: TimeWindowMinutes(startHour: 4, startMinute: 30, endHour: 6, endMinute: 30),
            peakListeningTip: "Classic 'Who cooks for you?' hooting right after dusk and before first light.",
            bestSightingSpot: "Old-growth hemlock hollows & cypress swamp edges",
            isNocturnal: true,
            accentHex: 0x7C6A58
        ),

        // --- MN Northwoods & Lake Superior North Shore ---
        BirdScheduleProfile(
            id: "common-loon",
            species: "Common Loon",
            biomes: [.mnNorthwoods, .mnNorthShore, .nationalPark],
            seasons: [.spring, .summer, .autumn],
            wakeWindow: TimeWindowMinutes(startHour: 5, startMinute: 30, endHour: 8, endMinute: 30),
            sleepWindow: TimeWindowMinutes(startHour: 19, startMinute: 0, endHour: 21, endMinute: 30),
            peakListeningTip: "Haunting wails & tremolos carry miles across calm lakes at dawn and dusk.",
            bestSightingSpot: "Quiet Northwoods lakeshores & Boundary Waters coves",
            isNocturnal: false,
            accentHex: 0x1F6180
        ),
        BirdScheduleProfile(
            id: "black-capped-chickadee",
            species: "Black-capped Chickadee",
            biomes: [.mnNorthwoods, .mnNorthShore, .classic, .nationalPark],
            seasons: [],
            wakeWindow: TimeWindowMinutes(startHour: 6, startMinute: 30, endHour: 10, endMinute: 30),
            sleepWindow: TimeWindowMinutes(startHour: 16, startMinute: 15, endHour: 18, endMinute: 0),
            peakListeningTip: "Sweet two-note 'fee-bee' whistle & 'chick-a-dee-dee' flock chatter.",
            bestSightingSpot: "Birch groves, spruce boughs & backyard feeders",
            isNocturnal: false,
            accentHex: 0x3A4F5A
        ),
        BirdScheduleProfile(
            id: "great-gray-owl",
            species: "Great Gray Owl",
            biomes: [.mnNorthwoods, .swampWetlands],
            seasons: [.winter, .spring, .autumn],
            wakeWindow: TimeWindowMinutes(startHour: 16, startMinute: 30, endHour: 20, endMinute: 0),
            sleepWindow: TimeWindowMinutes(startHour: 6, startMinute: 0, endHour: 8, endMinute: 30),
            peakListeningTip: "Deep, soft 'who-who-who' hoots along bog meadows at twilight (Sax-Zim Bog!).",
            bestSightingSpot: "Tamarack & black-spruce bog edges at dusk/dawn",
            isNocturnal: true,
            accentHex: 0x64748B
        ),

        // --- Carolina Coast & Ocean (≤ 10 mi) ---
        BirdScheduleProfile(
            id: "brown-pelican",
            species: "Brown Pelican",
            biomes: [.ncCoastOcean],
            seasons: [],
            wakeWindow: TimeWindowMinutes(startHour: 6, startMinute: 30, endHour: 10, endMinute: 30),
            sleepWindow: TimeWindowMinutes(startHour: 17, startMinute: 30, endHour: 19, endMinute: 30),
            peakListeningTip: "Low skimming V-lines over Atlantic surf; plunge-diving along baitfish tides.",
            bestSightingSpot: "Outer Banks, Wrightsville & Topsail piers & dunes",
            isNocturnal: false,
            accentHex: 0x0E5A6D
        ),
        BirdScheduleProfile(
            id: "painted-bunting",
            species: "Painted Bunting",
            biomes: [.ncCoastOcean, .swampWetlands],
            seasons: [.spring, .summer],
            wakeWindow: TimeWindowMinutes(startHour: 6, startMinute: 15, endHour: 9, endMinute: 15),
            sleepWindow: TimeWindowMinutes(startHour: 17, startMinute: 45, endHour: 19, endMinute: 15),
            peakListeningTip: "Bright, jumbled warbling from coastal maritime thickets in warm morning sun.",
            bestSightingSpot: "Coastal scrub edges & white proso millet feeders",
            isNocturnal: false,
            accentHex: 0x25A168
        ),

        // --- Swamps & Bogs ---
        BirdScheduleProfile(
            id: "prothonotary-warbler",
            species: "Prothonotary Warbler",
            biomes: [.swampWetlands, .ncBlueRidge],
            seasons: [.spring, .summer],
            wakeWindow: TimeWindowMinutes(startHour: 6, startMinute: 0, endHour: 9, endMinute: 30),
            sleepWindow: TimeWindowMinutes(startHour: 17, startMinute: 30, endHour: 19, endMinute: 0),
            peakListeningTip: "Ringing 'sweet-sweet-sweet-sweet!' over flooded cypress sloughs.",
            bestSightingSpot: "Bald-cypress knees & boardwalk blackwater creeks",
            isNocturnal: false,
            accentHex: 0xEAB308
        ),
        BirdScheduleProfile(
            id: "great-blue-heron",
            species: "Great Blue Heron",
            biomes: [.swampWetlands, .ncCoastOcean, .mnNorthwoods, .mnNorthShore],
            seasons: [],
            wakeWindow: TimeWindowMinutes(startHour: 6, startMinute: 0, endHour: 9, endMinute: 0),
            sleepWindow: TimeWindowMinutes(startHour: 18, startMinute: 0, endHour: 20, endMinute: 0),
            peakListeningTip: "Deep, prehistoric 'frahnk' squawk as it lifts off shallow marshes.",
            bestSightingSpot: "Still shallows, marsh creeks & calm lake coves",
            isNocturnal: false,
            accentHex: 0x4B6B82
        ),

        // --- Arizona Sonoran Desert ---
        BirdScheduleProfile(
            id: "gambels-quail",
            species: "Gambel's Quail",
            biomes: [.azDesert],
            seasons: [],
            wakeWindow: TimeWindowMinutes(startHour: 6, startMinute: 0, endHour: 8, endMinute: 45),
            sleepWindow: TimeWindowMinutes(startHour: 17, startMinute: 30, endHour: 19, endMinute: 15),
            peakListeningTip: "Lively 'chi-CA-go!' covey calls before desert heat builds.",
            bestSightingSpot: "Mesquite washes & backyard desert seed trays",
            isNocturnal: false,
            accentHex: 0xD45A28
        ),
        BirdScheduleProfile(
            id: "cactus-wren",
            species: "Cactus Wren",
            biomes: [.azDesert],
            seasons: [],
            wakeWindow: TimeWindowMinutes(startHour: 6, startMinute: 15, endHour: 9, endMinute: 30),
            sleepWindow: TimeWindowMinutes(startHour: 17, startMinute: 15, endHour: 19, endMinute: 0),
            peakListeningTip: "Rhythmic mechanical 'chug-chug-chug' call perched atop saguaro arms.",
            bestSightingSpot: "Cholla & saguaro cactus crowns at sunrise",
            isNocturnal: false,
            accentHex: 0xB8622E
        ),

        // --- National Park & Wide-Range ---
        BirdScheduleProfile(
            id: "american-goldfinch",
            species: "American Goldfinch",
            biomes: [.classic, .ncBlueRidge, .mnNorthwoods, .nationalPark],
            seasons: [],
            wakeWindow: TimeWindowMinutes(startHour: 7, startMinute: 0, endHour: 10, endMinute: 30),
            sleepWindow: TimeWindowMinutes(startHour: 17, startMinute: 0, endHour: 18, endMinute: 45),
            peakListeningTip: "Bouncy 'po-ta-to-chip' flight call in undulating flocks.",
            bestSightingSpot: "Nyjer thistle feeders & wildflower meadows",
            isNocturnal: false,
            accentHex: 0xD98A1C
        )
    ]

    /// Returns birds relevant to the active Biome & Season, sorted with "Active Right Now" birds first!
    public static func schedules(for biome: SanctuaryBiome, season: SanctuarySeason, at date: Date = Date()) -> [BirdScheduleProfile] {
        let resolvedBiome = (biome == .auto) ? .ncBlueRidge : biome
        let resolvedSeason = season.resolved

        let filtered = catalog.filter { prof in
            let biomeMatch = prof.biomes.contains(resolvedBiome) || (resolvedBiome == .classic && prof.biomes.contains(.ncBlueRidge))
            let seasonMatch = prof.seasons.isEmpty || prof.seasons.contains(resolvedSeason)
            return biomeMatch && seasonMatch
        }
        let pool = filtered.isEmpty ? Array(catalog.prefix(5)) : filtered

        return pool.sorted { a, b in
            let aScore = activityRank(a.currentPhase(at: date))
            let bScore = activityRank(b.currentPhase(at: date))
            if aScore != bScore { return aScore > bScore }
            return a.species < b.species
        }
    }

    private static func activityRank(_ phase: BirdActivityPhase) -> Int {
        switch phase {
        case .wakeChorus: return 3
        case .roosting: return 2
        case .foraging: return 1
        case .resting: return 0
        }
    }
}
