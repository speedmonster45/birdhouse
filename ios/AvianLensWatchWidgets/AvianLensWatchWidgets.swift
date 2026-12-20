import WidgetKit
import SwiftUI

struct WatchComplicationEntry: TimelineEntry {
    let date: Date
    let snapshot: WatchSyncSnapshot
}

struct WatchComplicationProvider: TimelineProvider {
    private static let cacheKey = "avianlens_watch_snapshot_v1"

    func placeholder(in context: Context) -> WatchComplicationEntry {
        WatchComplicationEntry(date: Date(), snapshot: WatchSyncSnapshot())
    }

    func getSnapshot(in context: Context, completion: @escaping (WatchComplicationEntry) -> Void) {
        completion(WatchComplicationEntry(date: Date(), snapshot: loadCached()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchComplicationEntry>) -> Void) {
        let entry = WatchComplicationEntry(date: Date(), snapshot: loadCached())
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func loadCached() -> WatchSyncSnapshot {
        if let data = WatchSharedStorage.defaults.data(forKey: WatchSharedStorage.snapshotKey),
           let decoded = try? JSONDecoder().decode(WatchSyncSnapshot.self, from: data) {
            return decoded
        }
        return WatchSyncSnapshot()
    }
}

/// Watch Face Complication 1: One-Tap Bird Song Scanner Shortcut
struct AvianLensWatchMicWidget: Widget {
    let kind: String = "com.nathangillespie.avianlens.watch.mic"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchComplicationProvider()) { entry in
            let tokens = BiomeThemeRegistry.resolvedTokens(biome: entry.snapshot.biome, season: entry.snapshot.season, isNight: true)
            MicComplicationView(accent: Color(sharedHex: tokens.accent))
                .widgetURL(URL(string: "avianlenswatch://listen"))
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Catch Bird Song")
        .description("One tap on your Watch face to start recording wild bird songs.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner])
    }
}

struct MicComplicationView: View {
    @Environment(\.widgetFamily) var family
    let accent: Color

    var body: some View {
        switch family {
        case .accessoryCorner:
            Image(systemName: "waveform.badge.mic")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(accent)
                .widgetLabel {
                    Text("Catch Song")
                }
        default:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "waveform.badge.mic")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(accent)
            }
        }
    }
}

/// Watch Face Complication 2 & Smart Stack: Life List Count & Last Bird
struct AvianLensWatchStatsWidget: Widget {
    let kind: String = "com.nathangillespie.avianlens.watch.stats"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchComplicationProvider()) { entry in
            StatsComplicationView(entry: entry)
                .widgetURL(URL(string: "avianlenswatch://listen"))
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Sanctuary Life List")
        .description("Shows your species count, latest spotted bird, and active Biome theme.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct StatsComplicationView: View {
    @Environment(\.widgetFamily) var family
    let entry: WatchComplicationEntry

    var body: some View {
        let s = entry.snapshot
        let tokens = BiomeThemeRegistry.resolvedTokens(biome: s.biome, season: s.season, isNight: true)
        let accent = Color(sharedHex: tokens.accent)

        switch family {
        case .accessoryInline:
            Text("\(s.biome.emoji) \(s.speciesCount) sp · \(s.lastSpecies)")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "bird.fill").foregroundColor(accent)
                    Text("AVIANLENS · \(s.speciesCount) SP")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundColor(accent)
                }
                Text(s.lastSpecies)
                    .font(.system(size: 13, weight: .bold))
                    .lineLimit(1)
                Text("\(s.biome.emoji) \(s.biome.shortTitle) · \(s.season.shortName)")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        case .accessoryCorner:
            Text("\(s.speciesCount)")
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundColor(accent)
                .widgetLabel {
                    Text(s.lastSpecies)
                }
        default:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "bird.fill")
                        .font(.system(size: 11))
                        .foregroundColor(accent)
                    Text("\(s.speciesCount)")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                }
            }
        }
    }
}

@main
struct AvianLensWatchWidgetsBundle: WidgetBundle {
    var body: some Widget {
        AvianLensWatchMicWidget()
        AvianLensWatchStatsWidget()
    }
}
