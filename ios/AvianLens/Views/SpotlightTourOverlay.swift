import SwiftUI

struct TourTargetPreferenceKey: PreferenceKey {
    static var defaultValue: [TourTargetID: Anchor<CGRect>] = [:]
    static func reduce(value: inout [TourTargetID: Anchor<CGRect>], nextValue: () -> [TourTargetID: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

extension View {
    func tourTarget(_ id: TourTargetID) -> some View {
        anchorPreference(key: TourTargetPreferenceKey.self, value: .bounds) { [id: $0] }
    }
}

/// Faithful native port of the AvianLens Spotlight Guided Tour:
/// Sharp non-blurred cutout around the highlighted component, scroll-locked dimming backdrop,
/// terracotta highlight ring, and compact floating popover with STEP X / N, dots, Close / Back / Next.
struct SpotlightTourOverlay: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var store: AvianLensStore

    let anchors: [TourTargetID: Anchor<CGRect>]

    var body: some View {
        let step = TourStep.allSteps[min(max(0, store.tourStep), TourStep.allSteps.count - 1)]
        let p = theme.palette

        GeometryReader { proxy in
            let rawRect: CGRect? = anchors[step.target].map { proxy[$0] }
            let pad: CGFloat = 6
            let minTop: CGFloat = step.target == .captureAction ? 4 : 68
            let maxBottom: CGFloat = proxy.size.height - 76

            let spotRect: CGRect? = rawRect.map { r in
                let top = max(minTop, min(maxBottom - 36, r.minY - pad))
                let bottom = max(top + 32, min(maxBottom, r.maxY + pad))
                let left = max(6, r.minX - pad)
                let width = min(proxy.size.width - left - 6, r.width + pad * 2)
                return CGRect(x: left, y: top, width: max(32, width), height: bottom - top)
            }

            ZStack(alignment: .topLeading) {
                // 1. Dimmed backdrop with sharp transparent spotlight cutout (blocks background scrolling/taps)
                SpotlightCutoutShape(cutout: spotRect, cornerRadius: 15)
                    .fill(Color(hex: 0x081210, alpha: 0.58), style: FillStyle(eoFill: true))
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { /* Scroll & background locked during tour */ }

                // 2. Terracotta glow ring around spotlight target
                if let rect = spotRect {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(p.accent, lineWidth: 2.5)
                        .shadow(color: p.accent.opacity(0.45), radius: 8)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .allowsHitTesting(false)
                        .animation(.easeInOut(duration: 0.24), value: rect)
                }

                // 3. Compact Floating Popover Card (automatically positioned below or above spotlight)
                let popWidth = min(336, proxy.size.width - 24)
                let estPopHeight: CGFloat = 178
                let popY: CGFloat = {
                    guard let rect = spotRect else { return proxy.size.height * 0.48 }
                    let spaceBelow = maxBottom - rect.maxY
                    let spaceAbove = rect.minY - minTop
                    if spaceBelow >= estPopHeight + 12 {
                        return rect.maxY + 12 + estPopHeight / 2
                    } else if spaceAbove >= estPopHeight + 12 {
                        return rect.minY - 12 - estPopHeight / 2
                    } else {
                        return maxBottom - estPopHeight / 2 - 8
                    }
                }()

                tourPopoverCard(step: step, palette: p)
                    .frame(width: popWidth)
                    .position(x: proxy.size.width / 2, y: max(minTop + estPopHeight / 2, min(maxBottom - estPopHeight / 2, popY)))
                    .animation(.easeInOut(duration: 0.24), value: store.tourStep)
            }
        }
    }

    @ViewBuilder
    private func tourPopoverCard(step: TourStep, palette p: SanctuaryPalette) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("STEP \(step.id + 1) / \(TourStep.allSteps.count)")
                    .font(.system(size: 10.5, weight: .heavy))
                    .tracking(0.6)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(p.sageBg)
                    .foregroundColor(p.sageInk)
                    .clipShape(Capsule())

                Spacer()

                HStack(spacing: 4) {
                    ForEach(TourStep.allSteps) { item in
                        Capsule()
                            .fill(item.id == step.id ? p.accent : p.border)
                            .frame(width: item.id == step.id ? 16 : 6, height: 6)
                    }
                }
            }

            Text(step.title)
                .font(SanctuaryFont.serif(16, weight: .bold))
                .foregroundColor(p.ink)

            Text(step.body)
                .font(.system(size: 13))
                .foregroundColor(p.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(2)

            HStack {
                Button("Close") {
                    store.closeTourOnly()
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(p.accent)

                Spacer()

                HStack(spacing: 8) {
                    if step.id > 0 {
                        Button("Back") {
                            store.stepTour(delta: -1)
                        }
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(p.surfaceAlt)
                        .foregroundColor(p.ink)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    }

                    Button(step.id == TourStep.allSteps.count - 1 ? "Done ✓" : "Next →") {
                        store.stepTour(delta: 1)
                    }
                    .font(.system(size: 13, weight: .bold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(p.accent)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
            }
            .padding(.top, 4)
        }
        .padding(14)
        .background(p.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(p.accent, lineWidth: 1.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.36), radius: 18, x: 0, y: 10)
    }
}

private struct SpotlightCutoutShape: Shape {
    let cutout: CGRect?
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        if let cutout {
            path.addRoundedRect(in: cutout, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
        }
        return path
    }
}
