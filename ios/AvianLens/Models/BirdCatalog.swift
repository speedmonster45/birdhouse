import Foundation

struct SongbirdAcousticProfile: Identifiable, Hashable {
    var id: String { commonName }
    let commonName: String
    let scientificName: String
    let peakFreqLowHz: Double
    let peakFreqHighHz: Double
    /// 0.0 = harsh broadband/raspy cry (e.g. Blue Jay), 1.0 = pure narrowband whistle (e.g. Northern Cardinal)
    let expectedTonality: Double
    let cadenceDescription: String
    let vocalizationType: String
    let fieldNote: String
    let accentHex: UInt32
}

final class BirdCatalog {
    static let shared = BirdCatalog()

    /// Curated acoustic signatures for honest offline field hints (tonality + frequency band)
    let acousticProfiles: [SongbirdAcousticProfile] = [
        SongbirdAcousticProfile(
            commonName: "Northern Cardinal",
            scientificName: "Cardinalis cardinalis",
            peakFreqLowHz: 1700,
            peakFreqHighHz: 4200,
            expectedTonality: 0.88,
            cadenceDescription: "Pure slurred whistles: cheer-cheer-cheer, purty-purty!",
            vocalizationType: "Territorial Whistle Song",
            fieldNote: "Both male and female Northern Cardinals sing pure, sweeping whistles from elevated perches.",
            accentHex: 0xD14D2F
        ),
        SongbirdAcousticProfile(
            commonName: "Black-capped Chickadee",
            scientificName: "Poecile atricapillus",
            peakFreqLowHz: 3100,
            peakFreqHighHz: 4600,
            expectedTonality: 0.90,
            cadenceDescription: "Pure two-note fee-bee whistle & chick-a-dee-dee-dee call",
            vocalizationType: "Fee-Bee Whistle / Flock Call",
            fieldNote: "The number of 'dee' notes in a chickadee's call increases with the threat level of nearby predators.",
            accentHex: 0x3D5A6C
        ),
        SongbirdAcousticProfile(
            commonName: "Carolina Wren",
            scientificName: "Thryothorus ludovicianus",
            peakFreqLowHz: 2200,
            peakFreqHighHz: 4800,
            expectedTonality: 0.72,
            cadenceDescription: "Loud ringing teakettle-teakettle-teakettle!",
            vocalizationType: "Loud Ringing Song",
            fieldNote: "For a tiny bird, the Carolina Wren packs one of the loudest songs per gram in North America.",
            accentHex: 0xB86228
        ),
        SongbirdAcousticProfile(
            commonName: "American Goldfinch",
            scientificName: "Spinus tristis",
            peakFreqLowHz: 3400,
            peakFreqHighHz: 6200,
            expectedTonality: 0.78,
            cadenceDescription: "Bouncy po-ta-to-chip flight call & sweet warbling trills",
            vocalizationType: "Flight Call / Twinkling Song",
            fieldNote: "Often announces itself mid-flight with a cheerful 'po-ta-to-chip' cadence in undulating swoops.",
            accentHex: 0xD9A31C
        ),
        SongbirdAcousticProfile(
            commonName: "American Robin",
            scientificName: "Turdus migratorius",
            peakFreqLowHz: 1900,
            peakFreqHighHz: 3800,
            expectedTonality: 0.80,
            cadenceDescription: "Cheerily, cheer-up, cheer-up, cheerily",
            vocalizationType: "Dawn Chorus Carol",
            fieldNote: "Among the first songbirds to begin the dawn chorus before sunrise with rich, rolling carols.",
            accentHex: 0xC45633
        ),
        SongbirdAcousticProfile(
            commonName: "Tufted Titmouse",
            scientificName: "Baeolophus bicolor",
            peakFreqLowHz: 2000,
            peakFreqHighHz: 3300,
            expectedTonality: 0.87,
            cadenceDescription: "Clear repeated peter-peter-peter whistle",
            vocalizationType: "Clear Territorial Whistle",
            fieldNote: "Bold woodland feeder regulars that echo a bright, steady 'peter-peter-peter' across the canopy.",
            accentHex: 0x6A7A85
        ),
        SongbirdAcousticProfile(
            commonName: "Blue Jay",
            scientificName: "Cyanocitta cristata",
            peakFreqLowHz: 1100,
            peakFreqHighHz: 3500,
            expectedTonality: 0.24,
            cadenceDescription: "Harsh raspy jeer-jeer call & squeaky-gate notes",
            vocalizationType: "Harsh Contact / Alarm Call",
            fieldNote: "Intelligent corvids with noisy, broadband alarm cries that alert the backyard to hawks.",
            accentHex: 0x2F6DA8
        ),
        SongbirdAcousticProfile(
            commonName: "Mourning Dove",
            scientificName: "Zenaida macroura",
            peakFreqLowHz: 420,
            peakFreqHighHz: 900,
            expectedTonality: 0.93,
            cadenceDescription: "Soft owl-like coo-OO-oo, coo, coo",
            vocalizationType: "Soft Cooing Song",
            fieldNote: "Produces a low, mournful 5-syllable coo and a distinctive whistling wing-flutter on takeoff.",
            accentHex: 0x8F7D6A
        ),
        SongbirdAcousticProfile(
            commonName: "Song Sparrow",
            scientificName: "Melospiza melodia",
            peakFreqLowHz: 2600,
            peakFreqHighHz: 6800,
            expectedTonality: 0.62,
            cadenceDescription: "2–3 crisp intro notes followed by a lively buzz & trill",
            vocalizationType: "Complex Trill Song",
            fieldNote: "Each male Song Sparrow learns a repertoire of 6 to 12 distinct melodies from neighboring birds.",
            accentHex: 0x7A573B
        ),
        SongbirdAcousticProfile(
            commonName: "White-throated Sparrow",
            scientificName: "Zonotrichia albicollis",
            peakFreqLowHz: 2900,
            peakFreqHighHz: 4400,
            expectedTonality: 0.94,
            cadenceDescription: "Pure sweet whistles: Old Sam Peabody, Peabody, Peabody",
            vocalizationType: "Pure-Tone Whistle Song",
            fieldNote: "A crisp, crystalline whistle that carries clearly through cool morning woods.",
            accentHex: 0x6E5D4B
        ),
        SongbirdAcousticProfile(
            commonName: "Red-winged Blackbird",
            scientificName: "Agelaius phoeniceus",
            peakFreqLowHz: 1700,
            peakFreqHighHz: 4700,
            expectedTonality: 0.50,
            cadenceDescription: "Iconic marshy conk-la-ree! trill",
            vocalizationType: "Marsh Display Song",
            fieldNote: "Males flare their crimson-and-gold epaulets while singing 'conk-la-ree!' from cattails and treetops.",
            accentHex: 0x9E2A2B
        ),
        SongbirdAcousticProfile(
            commonName: "Eastern Bluebird",
            scientificName: "Sialia sialis",
            peakFreqLowHz: 1700,
            peakFreqHighHz: 3200,
            expectedTonality: 0.82,
            cadenceDescription: "Gentle musical chur-wi warble",
            vocalizationType: "Soft Musical Warble",
            fieldNote: "Soft, low-pitched musical warbles often heard from fence posts and open meadow edges.",
            accentHex: 0x2A6F97
        ),
        SongbirdAcousticProfile(
            commonName: "House Finch",
            scientificName: "Haemorhous mexicanus",
            peakFreqLowHz: 2700,
            peakFreqHighHz: 5600,
            expectedTonality: 0.70,
            cadenceDescription: "Long cheerful jumbled warble ending in a raspy 'cheeer'",
            vocalizationType: "Warbling Song",
            fieldNote: "Energetic, bubbly 3-second warbles frequently ending in a distinctive rising nasal note.",
            accentHex: 0xC24938
        ),
        SongbirdAcousticProfile(
            commonName: "Downy Woodpecker",
            scientificName: "Dryobates pubescens",
            peakFreqLowHz: 2800,
            peakFreqHighHz: 5400,
            expectedTonality: 0.44,
            cadenceDescription: "Sharp 'pik!' note & descending whinny rattle",
            vocalizationType: "Pik Call / Whinny",
            fieldNote: "North America's smallest woodpecker — easily spotted by its crisp 'pik' call and rapid drumming.",
            accentHex: 0x3D4347
        ),
        SongbirdAcousticProfile(
            commonName: "Barred Owl",
            scientificName: "Strix varia",
            peakFreqLowHz: 350,
            peakFreqHighHz: 1100,
            expectedTonality: 0.86,
            cadenceDescription: "Eight-note hoot: Who cooks for you? Who cooks for you-all?",
            vocalizationType: "Nocturnal Territorial Hoot",
            fieldNote: "Unmistakable deep woodland hooting most active at dusk and throughout the Twilight Canopy hours.",
            accentHex: 0x5B4B3A
        )
    ]

    /// Full 964-species directory loaded from bundled Google AIY Birds V1 CSV + common names
    lazy var allSpeciesNames: [String] = {
        var names = acousticProfiles.map(\.commonName)
        if let url = Bundle.main.url(forResource: "birds_v1_labels", withExtension: "csv"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            let lines = text.components(separatedBy: .newlines).dropFirst()
            for line in lines {
                let parts = line.split(separator: ",", maxSplits: 1)
                guard parts.count == 2 else { continue }
                let sp = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !sp.isEmpty && sp.lowercased() != "background" {
                    names.append(sp)
                }
            }
        }
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }
    }()

    /// Matches offline acoustic features (dominant frequency + spectral tonality + bandwidth).
    /// Calibrated honestly: offline frequency/tonality hints are capped at <= 0.72 so pure-whistle
    /// birds (like Northern Cardinal) are separated from harsh broadband calls (like Blue Jay)
    /// without falsely reporting 91%+ certainty before Hub Gemini AI or user confirmation.
    func matchOfflineCandidates(
        dominantFreqHz: Double,
        bandwidthHz: Double,
        tonality: Double,
        birdScore: Double
    ) -> [Top3Candidate] {
        guard dominantFreqHz > 150 else {
            return [
                Top3Candidate(species: "Northern Cardinal", confidence: 0.45),
                Top3Candidate(species: "Black-capped Chickadee", confidence: 0.38),
                Top3Candidate(species: "American Robin", confidence: 0.32)
            ]
        }

        let clampedTonality = max(0.0, min(1.0, tonality))
        let scored: [(SongbirdAcousticProfile, Double)] = acousticProfiles.map { profile in
            let mid = (profile.peakFreqLowHz + profile.peakFreqHighHz) * 0.5
            let halfSpan = max(350.0, (profile.peakFreqHighHz - profile.peakFreqLowHz) * 0.5)
            let inRange = dominantFreqHz >= profile.peakFreqLowHz && dominantFreqHz <= profile.peakFreqHighHz
            let freqDist = abs(dominantFreqHz - mid) / halfSpan
            let freqScore = (inRange ? 0.15 : 0.0) + 0.85 * exp(-0.55 * freqDist * freqDist)

            // Strong penalty for mismatching pure tonal whistles vs harsh broadband cries (Cardinal vs Blue Jay!)
            let toneDiff = abs(clampedTonality - profile.expectedTonality)
            let toneScore = exp(-4.8 * toneDiff * toneDiff)

            let combined = 0.48 * freqScore + 0.52 * toneScore
            // Calibrated cap <= 0.72 for offline heuristic hints
            let calibrated = min(0.72, max(0.18, 0.22 + 0.44 * combined + 0.06 * min(1.0, birdScore)))
            return (profile, calibrated)
        }
        .sorted { $0.1 > $1.1 }

        return scored.prefix(3).map { item in
            Top3Candidate(species: item.0.commonName, confidence: (item.1 * 1000).rounded() / 1000)
        }
    }

    func profile(for speciesName: String) -> SongbirdAcousticProfile? {
        acousticProfiles.first { $0.commonName.caseInsensitiveCompare(speciesName) == .orderedSame }
    }
}
