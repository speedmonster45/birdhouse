import SwiftUI

struct BentoStatsView: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var networkGuard: LocalNetworkGuard
    @EnvironmentObject var store: AvianLensStore

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        let p = theme.palette
        let confPct = Int(store.minConfidencePct.rounded())
        let batteryText: String = {
            if store.feederStatus.batteryPct > 0 {
                return "\(store.feederStatus.batteryPct)%"
            }
            return store.hubConnected ? "USB" : (networkGuard.isOnWiFi ? "LAN" : "Field")
        }()
        let powerHint: String = {
            if store.feederStatus.rssi != 0 {
                return "\(store.feederStatus.rssi) dBm Wi-Fi"
            }
            if !networkGuard.isOnWiFi {
                return "On-the-Go Mic Ready"
            }
            return store.hubConnected ? "Local Hub Connected" : "Awaiting Local Hub"
        }()

        LazyVGrid(columns: columns, spacing: 10) {
            statCard(
                label: "SPECIES DISCOVERED",
                value: "\(store.effectiveLifeList.count)",
                hint: "Seen & heard life list",
                palette: p
            )
            statCard(
                label: "VERIFIED VISITS",
                value: "\(store.effectiveSightings.count)",
                hint: "Strict ≥ \(confPct)% AI gate",
                palette: p
            )
            statCard(
                label: "NOISE FILTERED",
                value: "\(store.totalNoiseFiltered)",
                hint: "Low-match blocked",
                palette: p
            )
            statCard(
                label: "FEEDER POWER",
                value: batteryText,
                hint: powerHint,
                palette: p
            )
        }
        .tourTarget(.bentoStats)
    }

    private func statCard(label: String, value: String, hint: String, palette p: SanctuaryPalette) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10.5, weight: .bold))
                .tracking(0.5)
                .foregroundColor(p.inkSoft)
                .lineLimit(1)

            Text(value)
                .font(SanctuaryFont.serif(27, weight: .bold))
                .foregroundColor(p.ink)

            Text(hint)
                .font(.system(size: 11.5))
                .foregroundColor(p.inkSoft)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(p.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(p.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)
    }
}
