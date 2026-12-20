import SwiftUI

/// Multi-layer Z-depth living scenic backdrop drawn smoothly on Metal via SwiftUI Canvas.
/// Renders biome-specific drawn landscapes (forests, Blue Ridge peaks, MN boreal spruce & aurora,
/// Carolina ocean waves & dunes, Superior cliffs, draped cypress swamps, AZ saguaro & red-rock mesas),
/// slow horizontal parallax drift + vertical scroll Z-offset, seasonal particles, and animated
/// biome-native birds flapping across the sky!
struct BiomeParallaxBackdropView: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var flags: FeatureFlagStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Vertical scroll offset (points) from foreground ScrollViews for true Z-depth parallax
    var scrollOffsetY: CGFloat = 0

    private var shouldAnimate: Bool {
        scenePhase == .active
            && !reduceMotion
            && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        let biome = theme.effectiveBiome
        let season = theme.effectiveSeason
        let isNight = theme.isNightActive
        let p = theme.palette

        if !flags.devBiomeThemes {
            p.bg.ignoresSafeArea()
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !shouldAnimate)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    drawBackdrop(
                        ctx: &ctx,
                        size: size,
                        time: t,
                        scrollY: scrollOffsetY,
                        biome: biome,
                        season: season,
                        isNight: isNight,
                        palette: p
                    )
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    // MARK: - Master Scenic Renderer

    private func drawBackdrop(
        ctx: inout GraphicsContext,
        size: CGSize,
        time t: Double,
        scrollY: CGFloat,
        biome: SanctuaryBiome,
        season: SanctuarySeason,
        isNight: Bool,
        palette p: SanctuaryPalette
    ) {
        let w = size.width
        let h = size.height
        guard w > 10, h > 10 else { return }

        // 1. Atmospheric Sky Gradient
        let skyColors = skyGradientColors(biome: biome, season: season, isNight: isNight, palette: p)
        ctx.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(
                Gradient(colors: skyColors),
                startPoint: CGPoint(x: w * 0.5, y: 0),
                endPoint: CGPoint(x: w * 0.5, y: h)
            )
        )

        // 2. Celestial Layer (Sun / Moon / Stars / MN Aurora — slowest Z-depth!)
        let zCelestial = clampScroll(scrollY * 0.05)
        if isNight {
            drawStarsAndMoon(ctx: &ctx, size: size, time: t, yOffset: zCelestial, biome: biome)
            if biome == .mnNorthwoods || biome == .mnNorthShore {
                drawAuroraRibbons(ctx: &ctx, size: size, time: t, yOffset: zCelestial)
            }
        } else {
            drawSunAndClouds(ctx: &ctx, size: size, time: t, yOffset: zCelestial, biome: biome, palette: p)
        }

        // 3. Far Horizon Layer (Mountains / Mesas / Ocean Horizon / Lake Superior — Z = 0.14)
        let zFar = clampScroll(scrollY * 0.14)
        let farDrift = CGFloat((t * 6.0).truncatingRemainder(dividingBy: Double(w)))
        drawFarLayer(ctx: &ctx, size: size, drift: farDrift, yOffset: zFar, biome: biome, isNight: isNight, palette: p)

        // 4. Midground Biome Layer (Forest Pines / Boreal Spruce / Cypress / Saguaro / Dunes — Z = 0.28)
        let zMid = clampScroll(scrollY * 0.28)
        let midDrift = CGFloat((t * 14.0).truncatingRemainder(dividingBy: Double(w)))
        drawMidLayer(ctx: &ctx, size: size, drift: midDrift, yOffset: zMid, time: t, biome: biome, season: season, isNight: isNight, palette: p)

        // 5. Biome-Specific Animated Birds Flying Across the Z-Space!
        drawBiomeBirds(ctx: &ctx, size: size, time: t, scrollY: scrollY, biome: biome, isNight: isNight, palette: p)

        // 6. Foreground Framing Silhouette Layer (Near Pine Tops / Sea Oats / Cypress Reeds — Z = 0.44)
        let zNear = clampScroll(scrollY * 0.44)
        let nearDrift = CGFloat((t * 24.0).truncatingRemainder(dividingBy: Double(w)))
        drawNearLayer(ctx: &ctx, size: size, drift: nearDrift, yOffset: zNear, biome: biome, season: season, isNight: isNight, palette: p)

        // 7. Seasonal Atmospheric Particles (Spring Petals, Summer Fireflies, Autumn Leaves, Winter Snow)
        drawSeasonalParticles(ctx: &ctx, size: size, time: t, season: season, isNight: isNight, palette: p)

        // 8. Soft Readability Veil so foreground cards & text stay crystal-clear
        let veilColor = isNight ? Color(hex: 0x07100E).opacity(0.28) : p.bg.opacity(0.32)
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(veilColor))
    }

    private func clampScroll(_ v: CGFloat) -> CGFloat {
        max(-90, min(90, v))
    }

    private func skyGradientColors(biome: SanctuaryBiome, season: SanctuarySeason, isNight: Bool, palette p: SanctuaryPalette) -> [Color] {
        if isNight {
            switch biome {
            case .azDesert:
                return [Color(hex: 0x0D0A1A), Color(hex: 0x1D1530), Color(hex: 0x2B1D36)]
            case .ncCoastOcean, .mnNorthShore:
                return [Color(hex: 0x05101B), Color(hex: 0x0C2236), Color(hex: 0x133249)]
            case .mnNorthwoods:
                return [Color(hex: 0x051014), Color(hex: 0x0B2329), Color(hex: 0x112E34)]
            case .swampWetlands:
                return [Color(hex: 0x0A100A), Color(hex: 0x162116), Color(hex: 0x1D2B1B)]
            default:
                return [Color(hex: 0x081312), Color(hex: 0x112422), Color(hex: 0x172F2B)]
            }
        } else {
            switch biome {
            case .azDesert:
                return [Color(hex: 0xE8B98E), Color(hex: 0xF5DAC0), Color(hex: 0xFAF3EA)]
            case .ncCoastOcean:
                return [Color(hex: 0xA9D9E8), Color(hex: 0xDCF0F4), Color(hex: 0xF7F4EC)]
            case .mnNorthShore:
                return [Color(hex: 0xB3CFE6), Color(hex: 0xDDEAF5), Color(hex: 0xF2F5F8)]
            case .swampWetlands:
                return [Color(hex: 0xCBD6BC), Color(hex: 0xE5EBDC), Color(hex: 0xF4F3EB)]
            case .ncBlueRidge:
                return season == .autumn
                    ? [Color(hex: 0xC6D5E3), Color(hex: 0xE7DFD3), Color(hex: 0xF3F2EE)]
                    : [Color(hex: 0xB6CFE0), Color(hex: 0xDCE8F0), Color(hex: 0xF2F5F7)]
            case .mnNorthwoods:
                return [Color(hex: 0xBBD7D0), Color(hex: 0xDFECE8), Color(hex: 0xF4F6F3)]
            default:
                return [Color(hex: 0xCBE2D6), Color(hex: 0xE8EFE8), p.bg]
            }
        }
    }

    // MARK: - Celestial & Aurora Layer

    private func drawStarsAndMoon(ctx: inout GraphicsContext, size: CGSize, time t: Double, yOffset: CGFloat, biome: SanctuaryBiome) {
        for i in 0..<34 {
            let sx = CGFloat(((i * 97 + 19) % 100)) / 100.0 * size.width
            let sy = CGFloat(((i * 53 + 7) % 52)) / 100.0 * size.height + yOffset * 0.4
            let twinkle = 0.35 + 0.55 * (0.5 + 0.5 * sin(t * (1.2 + Double(i % 5) * 0.35) + Double(i)))
            let r: CGFloat = (i % 6 == 0) ? 1.8 : 1.1
            ctx.fill(
                Path(ellipseIn: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2)),
                with: .color(Color.white.opacity(twinkle))
            )
        }
        // Soft crescent moon
        let mx = size.width * 0.80
        let my = size.height * 0.16 + yOffset
        let glow = Path(ellipseIn: CGRect(x: mx - 38, y: my - 38, width: 76, height: 76))
        ctx.fill(glow, with: .color(Color(hex: 0xFFF4D4).opacity(0.11)))
        let moon = Path(ellipseIn: CGRect(x: mx - 15, y: my - 15, width: 30, height: 30))
        ctx.fill(moon, with: .color(Color(hex: 0xFFF7E0).opacity(0.82)))
        let cut = Path(ellipseIn: CGRect(x: mx - 8, y: my - 18, width: 26, height: 26))
        ctx.fill(cut, with: .color(biome == .azDesert ? Color(hex: 0x161026) : Color(hex: 0x091A22)))
    }

    private func drawAuroraRibbons(ctx: inout GraphicsContext, size: CGSize, time t: Double, yOffset: CGFloat) {
        for band in 0..<2 {
            var path = Path()
            let baseY = size.height * (0.14 + CGFloat(band) * 0.08) + yOffset
            path.move(to: CGPoint(x: 0, y: baseY))
            for step in stride(from: 0.0, through: Double(size.width), by: 24.0) {
                let wave = sin(step * 0.014 + t * (0.55 + Double(band) * 0.25) + Double(band) * 1.4) * 18.0
                path.addLine(to: CGPoint(x: CGFloat(step), y: baseY + CGFloat(wave)))
            }
            let color = band == 0 ? Color(hex: 0x34D399).opacity(0.22) : Color(hex: 0x38BDF8).opacity(0.18)
            ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 22, lineCap: .round))
        }
    }

    private func drawSunAndClouds(ctx: inout GraphicsContext, size: CGSize, time t: Double, yOffset: CGFloat, biome: SanctuaryBiome, palette p: SanctuaryPalette) {
        let sx = size.width * 0.78
        let sy = size.height * 0.16 + yOffset
        let sunColor = biome == .azDesert ? Color(hex: 0xF59E0B) : Color(hex: 0xFFE8A3)
        ctx.fill(Path(ellipseIn: CGRect(x: sx - 54, y: sy - 54, width: 108, height: 108)), with: .color(sunColor.opacity(0.16)))
        ctx.fill(Path(ellipseIn: CGRect(x: sx - 24, y: sy - 24, width: 48, height: 48)), with: .color(sunColor.opacity(0.42)))

        // Slow drifting soft clouds
        for i in 0..<3 {
            let speed = 5.5 + Double(i) * 2.2
            let span = Double(size.width) + 180.0
            let cx = CGFloat((t * speed + Double(i) * 170.0).truncatingRemainder(dividingBy: span)) - 90.0
            let cy = size.height * (0.13 + CGFloat(i) * 0.065) + yOffset * 0.7
            let cloudCol = Color.white.opacity(0.35)
            ctx.fill(Path(roundedRect: CGRect(x: cx, y: cy, width: 88, height: 22), cornerRadius: 11), with: .color(cloudCol))
            ctx.fill(Path(ellipseIn: CGRect(x: cx + 14, y: cy - 12, width: 42, height: 28)), with: .color(cloudCol))
            ctx.fill(Path(ellipseIn: CGRect(x: cx + 42, y: cy - 8, width: 32, height: 22)), with: .color(cloudCol))
        }
    }

    // MARK: - Far Horizon Layer

    private func drawFarLayer(
        ctx: inout GraphicsContext,
        size: CGSize,
        drift: CGFloat,
        yOffset: CGFloat,
        biome: SanctuaryBiome,
        isNight: Bool,
        palette p: SanctuaryPalette
    ) {
        let w = size.width
        let h = size.height
        let baseH = h * 0.60 + yOffset

        switch biome {
        case .azDesert:
            // Layered Red-Rock Mesas & Buttes
            let mesaColor = isNight ? Color(hex: 0x352236).opacity(0.85) : Color(hex: 0xC9886B).opacity(0.45)
            for tile in [-1, 0, 1] {
                let ox = CGFloat(tile) * w - drift
                var path = Path()
                path.move(to: CGPoint(x: ox, y: h))
                path.addLine(to: CGPoint(x: ox, y: baseH + 10))
                path.addLine(to: CGPoint(x: ox + w * 0.16, y: baseH - 42))
                path.addLine(to: CGPoint(x: ox + w * 0.36, y: baseH - 42))
                path.addLine(to: CGPoint(x: ox + w * 0.44, y: baseH + 4))
                path.addLine(to: CGPoint(x: ox + w * 0.62, y: baseH - 58))
                path.addLine(to: CGPoint(x: ox + w * 0.80, y: baseH - 58))
                path.addLine(to: CGPoint(x: ox + w * 0.90, y: baseH + 6))
                path.addLine(to: CGPoint(x: ox + w, y: baseH + 10))
                path.addLine(to: CGPoint(x: ox + w, y: h))
                path.closeSubpath()
                ctx.fill(path, with: .color(mesaColor))
            }

        case .ncCoastOcean, .mnNorthShore:
            // Distant Ocean / Lake Superior Water Band + Basalt Cliffs (North Shore) or Lighthouse
            let waterColor = isNight
                ? (biome == .ncCoastOcean ? Color(hex: 0x0C3547).opacity(0.85) : Color(hex: 0x132F52).opacity(0.85))
                : (biome == .ncCoastOcean ? Color(hex: 0x2F8CA3).opacity(0.35) : Color(hex: 0x2F669E).opacity(0.36))
            ctx.fill(
                Path(CGRect(x: 0, y: baseH - 12, width: w, height: h - baseH + 20)),
                with: .color(waterColor)
            )
            // Subtle shimmer waves
            for row in 0..<4 {
                let wy = baseH + CGFloat(row) * 22
                var wp = Path()
                wp.move(to: CGPoint(x: 0, y: wy))
                for x in stride(from: 0.0, through: Double(w), by: 20.0) {
                    let y = wy + CGFloat(sin(x * 0.035 + Double(drift) * 0.06 + Double(row)) * 3.5)
                    wp.addLine(to: CGPoint(x: CGFloat(x), y: y))
                }
                ctx.stroke(wp, with: .color(Color.white.opacity(isNight ? 0.14 : 0.34)), lineWidth: 1.5)
            }

            if biome == .mnNorthShore {
                // Iconic Split Rock Basalt Bluff on the far shore
                let cliffColor = isNight ? Color(hex: 0x1A293B).opacity(0.9) : Color(hex: 0x526A82).opacity(0.45)
                var bluff = Path()
                let bx = w * 0.65 - drift * 0.3
                bluff.move(to: CGPoint(x: bx - 40, y: baseH - 10))
                bluff.addLine(to: CGPoint(x: bx + 10, y: baseH - 64))
                bluff.addLine(to: CGPoint(x: bx + 90, y: baseH - 58))
                bluff.addLine(to: CGPoint(x: bx + 115, y: baseH - 10))
                bluff.closeSubpath()
                ctx.fill(bluff, with: .color(cliffColor))
            }

        default:
            // Rolling Blue Ridge / National Park / Northwoods Mountain Ridges
            let ridgeColor = isNight
                ? p.brand.opacity(0.65)
                : (biome == .ncBlueRidge ? Color(hex: 0x5F84A2).opacity(0.34) : p.brand.opacity(0.22))
            for tile in [-1, 0, 1] {
                let ox = CGFloat(tile) * w - drift
                var path = Path()
                path.move(to: CGPoint(x: ox, y: h))
                path.addLine(to: CGPoint(x: ox, y: baseH))
                path.addQuadCurve(to: CGPoint(x: ox + w * 0.35, y: baseH - 22), control: CGPoint(x: ox + w * 0.18, y: baseH - 72))
                path.addQuadCurve(to: CGPoint(x: ox + w * 0.72, y: baseH - 12), control: CGPoint(x: ox + w * 0.54, y: baseH - 64))
                path.addQuadCurve(to: CGPoint(x: ox + w, y: baseH), control: CGPoint(x: ox + w * 0.88, y: baseH - 42))
                path.addLine(to: CGPoint(x: ox + w, y: h))
                path.closeSubpath()
                ctx.fill(path, with: .color(ridgeColor))
            }
        }
    }

    // MARK: - Midground Biome Flora Layer (Trees, Cypress, Saguaro, Dunes!)

    private func drawMidLayer(
        ctx: inout GraphicsContext,
        size: CGSize,
        drift: CGFloat,
        yOffset: CGFloat,
        time t: Double,
        biome: SanctuaryBiome,
        season: SanctuarySeason,
        isNight: Bool,
        palette p: SanctuaryPalette
    ) {
        let w = size.width
        let h = size.height
        let groundY = h * 0.74 + yOffset

        switch biome {
        case .azDesert:
            // Desert Floor + Towering Saguaro Cacti Silhouettes
            let floorCol = isNight ? Color(hex: 0x261B30).opacity(0.92) : Color(hex: 0xD9A97E).opacity(0.42)
            let cactusCol = isNight ? Color(hex: 0x1E332B).opacity(0.92) : Color(hex: 0x4E7A56).opacity(0.55)
            ctx.fill(Path(CGRect(x: 0, y: groundY, width: w, height: h - groundY + 40)), with: .color(floorCol))

            for tile in [-1, 0, 1] {
                let ox = CGFloat(tile) * w - drift
                let specs: [(CGFloat, CGFloat)] = [(0.14, 62), (0.38, 48), (0.64, 72), (0.86, 54)]
                for (frac, ch) in specs {
                    drawSaguaro(ctx: &ctx, x: ox + w * frac, baseY: groundY + 6, height: ch, color: cactusCol)
                }
            }

        case .ncCoastOcean:
            // Rolling Sea-Oat Sand Dunes + Beach Grass
            let duneCol = isNight ? Color(hex: 0x162C38).opacity(0.9) : Color(hex: 0xDFCFAF).opacity(0.68)
            for tile in [-1, 0, 1] {
                let ox = CGFloat(tile) * w - drift
                var dune = Path()
                dune.move(to: CGPoint(x: ox, y: h))
                dune.addLine(to: CGPoint(x: ox, y: groundY))
                dune.addQuadCurve(to: CGPoint(x: ox + w * 0.5, y: groundY - 8), control: CGPoint(x: ox + w * 0.25, y: groundY - 34))
                dune.addQuadCurve(to: CGPoint(x: ox + w, y: groundY), control: CGPoint(x: ox + w * 0.75, y: groundY - 28))
                dune.addLine(to: CGPoint(x: ox + w, y: h))
                dune.closeSubpath()
                ctx.fill(dune, with: .color(duneCol))
            }

        case .swampWetlands:
            // Blackwater Reflection + Bald Cypress Trunks with Spanish Moss Drapes!
            let waterCol = isNight ? Color(hex: 0x111C13).opacity(0.94) : Color(hex: 0x7A8C6E).opacity(0.35)
            let treeCol = isNight ? Color(hex: 0x1B2B1B).opacity(0.92) : Color(hex: 0x415C3C).opacity(0.45)
            ctx.fill(Path(CGRect(x: 0, y: groundY, width: w, height: h - groundY + 40)), with: .color(waterCol))

            for tile in [-1, 0, 1] {
                let ox = CGFloat(tile) * w - drift
                for i in 0..<5 {
                    let tx = ox + w * (0.08 + CGFloat(i) * 0.21)
                    let th: CGFloat = 68 + CGFloat((i * 19) % 34)
                    drawCypressTree(ctx: &ctx, x: tx, baseY: groundY + 10, height: th, time: t, color: treeCol)
                }
            }

        default:
            // Layered Pine / Hemlock / Birch Forest (NC Blue Ridge, MN Northwoods, National Park, Classic)
            let treeColor: Color = {
                if isNight {
                    return p.brandDeep.opacity(0.92)
                }
                switch season {
                case .autumn:
                    return biome == .ncBlueRidge
                        ? Color(hex: 0xB85D32).opacity(0.34)
                        : Color(hex: 0xC48A2F).opacity(0.32)
                case .winter:
                    return Color(hex: 0x4C6B75).opacity(0.34)
                default:
                    return p.brand.opacity(0.30)
                }
            }()

            for tile in [-1, 0, 1] {
                let ox = CGFloat(tile) * w - drift
                for i in 0..<9 {
                    let tx = ox + w * (CGFloat(i) / 9.0 + 0.04)
                    let th: CGFloat = 56 + CGFloat((i * 23) % 44)
                    let tw: CGFloat = 24 + CGFloat((i * 13) % 16)
                    drawPineTree(ctx: &ctx, x: tx, baseY: groundY + 26, width: tw, height: th, color: treeColor)
                }
            }
            ctx.fill(Path(CGRect(x: 0, y: groundY + 22, width: w, height: h - groundY)), with: .color(treeColor))
        }
    }

    private func drawNearLayer(
        ctx: inout GraphicsContext,
        size: CGSize,
        drift: CGFloat,
        yOffset: CGFloat,
        biome: SanctuaryBiome,
        season: SanctuarySeason,
        isNight: Bool,
        palette p: SanctuaryPalette
    ) {
        let w = size.width
        let h = size.height
        let baseY = h * 0.89 + yOffset
        let col = isNight ? p.brandDeep.opacity(0.75) : p.brand.opacity(0.18)

        for tile in [-1, 0, 1] {
            let ox = CGFloat(tile) * w - drift
            if biome == .ncCoastOcean || biome == .swampWetlands {
                // Swaying Sea Oats / Marsh Reeds along bottom edge
                for i in 0..<14 {
                    let rx = ox + w * (CGFloat(i) / 14.0)
                    var reed = Path()
                    reed.move(to: CGPoint(x: rx, y: h + 10))
                    reed.addQuadCurve(to: CGPoint(x: rx + 10, y: baseY - CGFloat((i * 11) % 24)), control: CGPoint(x: rx + 3, y: baseY + 10))
                    ctx.stroke(reed, with: .color(col), lineWidth: 2.0)
                }
            } else {
                // Nearer silhouetted conifer crowns along bottom border
                for i in 0..<6 {
                    let tx = ox + w * (CGFloat(i) / 6.0 + 0.08)
                    drawPineTree(ctx: &ctx, x: tx, baseY: h + 12, width: 34, height: 64 + CGFloat((i * 17) % 28), color: col)
                }
            }
        }
    }

    // MARK: - Drawn Vector Flora Primitives

    private func drawPineTree(ctx: inout GraphicsContext, x: CGFloat, baseY: CGFloat, width: CGFloat, height: CGFloat, color: Color) {
        var path = Path()
        // 3-tier conifer silhouette
        path.move(to: CGPoint(x: x, y: baseY - height))
        path.addLine(to: CGPoint(x: x + width * 0.36, y: baseY - height * 0.62))
        path.addLine(to: CGPoint(x: x + width * 0.22, y: baseY - height * 0.62))
        path.addLine(to: CGPoint(x: x + width * 0.46, y: baseY - height * 0.30))
        path.addLine(to: CGPoint(x: x + width * 0.30, y: baseY - height * 0.30))
        path.addLine(to: CGPoint(x: x + width * 0.56, y: baseY))
        path.addLine(to: CGPoint(x: x - width * 0.56, y: baseY))
        path.addLine(to: CGPoint(x: x - width * 0.30, y: baseY - height * 0.30))
        path.addLine(to: CGPoint(x: x - width * 0.46, y: baseY - height * 0.30))
        path.addLine(to: CGPoint(x: x - width * 0.22, y: baseY - height * 0.62))
        path.addLine(to: CGPoint(x: x - width * 0.36, y: baseY - height * 0.62))
        path.closeSubpath()
        ctx.fill(path, with: .color(color))
    }

    private func drawSaguaro(ctx: inout GraphicsContext, x: CGFloat, baseY: CGFloat, height: CGFloat, color: Color) {
        let trunkW: CGFloat = 9
        ctx.fill(Path(roundedRect: CGRect(x: x - trunkW / 2, y: baseY - height, width: trunkW, height: height), cornerRadius: trunkW / 2), with: .color(color))
        // Left arm
        var leftArm = Path()
        leftArm.move(to: CGPoint(x: x - 2, y: baseY - height * 0.48))
        leftArm.addLine(to: CGPoint(x: x - 14, y: baseY - height * 0.48))
        leftArm.addLine(to: CGPoint(x: x - 14, y: baseY - height * 0.78))
        ctx.stroke(leftArm, with: .color(color), style: StrokeStyle(lineWidth: 6.5, lineCap: .round, lineJoin: .round))
        // Right arm
        var rightArm = Path()
        rightArm.move(to: CGPoint(x: x + 2, y: baseY - height * 0.36))
        rightArm.addLine(to: CGPoint(x: x + 13, y: baseY - height * 0.36))
        rightArm.addLine(to: CGPoint(x: x + 13, y: baseY - height * 0.64))
        ctx.stroke(rightArm, with: .color(color), style: StrokeStyle(lineWidth: 6.5, lineCap: .round, lineJoin: .round))
    }

    private func drawCypressTree(ctx: inout GraphicsContext, x: CGFloat, baseY: CGFloat, height: CGFloat, time t: Double, color: Color) {
        // Buttressed cypress trunk
        var trunk = Path()
        trunk.move(to: CGPoint(x: x - 10, y: baseY))
        trunk.addLine(to: CGPoint(x: x - 3, y: baseY - height))
        trunk.addLine(to: CGPoint(x: x + 3, y: baseY - height))
        trunk.addLine(to: CGPoint(x: x + 10, y: baseY))
        trunk.closeSubpath()
        ctx.fill(trunk, with: .color(color))
        // Flat canopy crown
        ctx.fill(Path(ellipseIn: CGRect(x: x - 28, y: baseY - height - 12, width: 56, height: 22)), with: .color(color))
        // Gently swaying Spanish moss drapes
        let sway = CGFloat(sin(t * 0.9 + Double(x) * 0.05) * 3.0)
        for dx: CGFloat in [-16, -5, 8, 18] {
            var moss = Path()
            moss.move(to: CGPoint(x: x + dx, y: baseY - height + 4))
            moss.addQuadCurve(to: CGPoint(x: x + dx + sway, y: baseY - height + 24), control: CGPoint(x: x + dx + sway * 0.5, y: baseY - height + 14))
            ctx.stroke(moss, with: .color(color.opacity(0.75)), lineWidth: 1.8)
        }
    }

    // MARK: - Biome-Specific Animated Birds!

    private struct BirdFlockSpec {
        let speed: Double
        let yFraction: CGFloat
        let scale: CGFloat
        let flapHz: Double
        let color: Color
        let style: BirdSilhouetteStyle
        let phase: Double
        let goingRight: Bool
    }

    private enum BirdSilhouetteStyle {
        case songbird      // Compact undulating songbird (Cardinal / Tanager / Warbler)
        case soaringHawk   // Broad soaring wings (Red-tailed Hawk / Bald Eagle / Harris's Hawk)
        case loon          // Sleek outstretched neck & fast direct wingbeats (MN Common Loon)
        case pelican       // Long bill + deep gliding dihedral wings (NC Coast Brown Pelican)
        case heron         // Slow majestic curved wings + long trailing legs (Great Blue Heron)
    }

    private func birdsForBiome(_ biome: SanctuaryBiome, isNight: Bool) -> [BirdFlockSpec] {
        switch biome {
        case .ncBlueRidge:
            // Red-tailed Hawks soaring high + Scarlet Tanager / Indigo Bunting songbirds
            return [
                BirdFlockSpec(speed: 22, yFraction: 0.22, scale: 1.35, flapHz: 0.9, color: isNight ? Color(hex: 0x99AFC2) : Color(hex: 0x4A3728), style: .soaringHawk, phase: 0.2, goingRight: true),
                BirdFlockSpec(speed: 36, yFraction: 0.36, scale: 0.85, flapHz: 5.2, color: Color(hex: 0xD14D2F), style: .songbird, phase: 2.1, goingRight: false),
                BirdFlockSpec(speed: 32, yFraction: 0.43, scale: 0.80, flapHz: 4.8, color: Color(hex: 0x2563EB), style: .songbird, phase: 4.7, goingRight: true)
            ]
        case .mnNorthwoods:
            // Common Loons flying in sleek formation + Bald Eagle soaring!
            return [
                BirdFlockSpec(speed: 44, yFraction: 0.28, scale: 1.15, flapHz: 3.4, color: isNight ? Color(hex: 0xA7F3D0) : Color(hex: 0x1B2B26), style: .loon, phase: 0.4, goingRight: true),
                BirdFlockSpec(speed: 43, yFraction: 0.32, scale: 1.05, flapHz: 3.4, color: isNight ? Color(hex: 0xA7F3D0) : Color(hex: 0x1B2B26), style: .loon, phase: 0.85, goingRight: true),
                BirdFlockSpec(speed: 20, yFraction: 0.19, scale: 1.45, flapHz: 0.8, color: isNight ? Color(hex: 0xE2E8F0) : Color(hex: 0x2B2118), style: .soaringHawk, phase: 3.3, goingRight: false)
            ]
        case .ncCoastOcean:
            // Brown Pelicans gliding in a coastal line + Laughing Gulls!
            return [
                BirdFlockSpec(speed: 28, yFraction: 0.34, scale: 1.25, flapHz: 1.5, color: isNight ? Color(hex: 0xBAE6FD) : Color(hex: 0x4A433B), style: .pelican, phase: 0.0, goingRight: true),
                BirdFlockSpec(speed: 28, yFraction: 0.36, scale: 1.18, flapHz: 1.5, color: isNight ? Color(hex: 0xBAE6FD) : Color(hex: 0x4A433B), style: .pelican, phase: 0.6, goingRight: true),
                BirdFlockSpec(speed: 34, yFraction: 0.23, scale: 0.92, flapHz: 2.9, color: Color.white.opacity(isNight ? 0.65 : 0.90), style: .pelican, phase: 3.9, goingRight: false)
            ]
        case .mnNorthShore:
            // Herring Gulls + Peregrine Falcon patrolling Lake Superior cliffs!
            return [
                BirdFlockSpec(speed: 31, yFraction: 0.27, scale: 1.05, flapHz: 2.4, color: Color.white.opacity(isNight ? 0.70 : 0.92), style: .pelican, phase: 1.1, goingRight: true),
                BirdFlockSpec(speed: 52, yFraction: 0.21, scale: 1.10, flapHz: 3.8, color: isNight ? Color(hex: 0x93C5FD) : Color(hex: 0x1E293B), style: .loon, phase: 2.6, goingRight: false),
                BirdFlockSpec(speed: 29, yFraction: 0.35, scale: 0.95, flapHz: 2.6, color: Color.white.opacity(isNight ? 0.65 : 0.88), style: .pelican, phase: 4.9, goingRight: true)
            ]
        case .swampWetlands:
            // Great Blue Heron with slow wingbeats & trailing legs + golden Prothonotary Warblers!
            return [
                BirdFlockSpec(speed: 19, yFraction: 0.26, scale: 1.40, flapHz: 1.2, color: isNight ? Color(hex: 0xA3E685) : Color(hex: 0x465C6E), style: .heron, phase: 0.5, goingRight: true),
                BirdFlockSpec(speed: 38, yFraction: 0.42, scale: 0.78, flapHz: 5.5, color: Color(hex: 0xEAB308), style: .songbird, phase: 2.2, goingRight: false),
                BirdFlockSpec(speed: 35, yFraction: 0.46, scale: 0.74, flapHz: 5.2, color: Color(hex: 0xF59E0B), style: .songbird, phase: 5.0, goingRight: true)
            ]
        case .azDesert:
            // Harris's Hawk soaring thermal spirals + Vermilion Flycatcher / Cactus Wren
            return [
                BirdFlockSpec(speed: 21, yFraction: 0.20, scale: 1.38, flapHz: 0.85, color: isNight ? Color(hex: 0xF07B4A) : Color(hex: 0x542B1D), style: .soaringHawk, phase: 0.3, goingRight: true),
                BirdFlockSpec(speed: 37, yFraction: 0.38, scale: 0.84, flapHz: 5.0, color: Color(hex: 0xE11D48), style: .songbird, phase: 2.8, goingRight: false),
                BirdFlockSpec(speed: 24, yFraction: 0.27, scale: 1.22, flapHz: 1.0, color: isNight ? Color(hex: 0xF4B44E) : Color(hex: 0x6B3A26), style: .soaringHawk, phase: 4.6, goingRight: true)
            ]
        case .nationalPark:
            // Golden Eagle + Mountain Bluebirds
            return [
                BirdFlockSpec(speed: 20, yFraction: 0.19, scale: 1.48, flapHz: 0.75, color: isNight ? Color(hex: 0xF5C66E) : Color(hex: 0x3D2B1F), style: .soaringHawk, phase: 0.9, goingRight: true),
                BirdFlockSpec(speed: 35, yFraction: 0.35, scale: 0.85, flapHz: 4.8, color: Color(hex: 0x38BDF8), style: .songbird, phase: 3.1, goingRight: false),
                BirdFlockSpec(speed: 33, yFraction: 0.40, scale: 0.80, flapHz: 5.0, color: Color(hex: 0xD97706), style: .songbird, phase: 5.2, goingRight: true)
            ]
        case .classic, .auto:
            // Northern Cardinals & Chickadees!
            return [
                BirdFlockSpec(speed: 34, yFraction: 0.28, scale: 0.92, flapHz: 4.8, color: Color(hex: 0xD14D2F), style: .songbird, phase: 0.3, goingRight: true),
                BirdFlockSpec(speed: 39, yFraction: 0.37, scale: 0.78, flapHz: 5.4, color: isNight ? Color(hex: 0x9BB2AC) : Color(hex: 0x263834), style: .songbird, phase: 2.7, goingRight: false),
                BirdFlockSpec(speed: 31, yFraction: 0.22, scale: 0.88, flapHz: 4.4, color: Color(hex: 0xE89B2D), style: .songbird, phase: 4.4, goingRight: true)
            ]
        }
    }

    private func drawBiomeBirds(
        ctx: inout GraphicsContext,
        size: CGSize,
        time t: Double,
        scrollY: CGFloat,
        biome: SanctuaryBiome,
        isNight: Bool,
        palette p: SanctuaryPalette
    ) {
        let span = Double(size.width) + 120.0
        let specs = birdsForBiome(biome, isNight: isNight)

        for spec in specs {
            let rawX = (t * spec.speed + spec.phase * 68.0).truncatingRemainder(dividingBy: span)
            let x = spec.goingRight ? CGFloat(rawX - 60.0) : CGFloat(size.width + 60.0 - rawX)
            let bob = CGFloat(sin(t * 2.1 + spec.phase) * (spec.style == .songbird ? 10.0 : 5.0))
            let y = size.height * spec.yFraction + bob + clampScroll(scrollY * 0.20)
            let flap = CGFloat(sin(t * spec.flapHz * Double.pi * 2.0 + spec.phase))
            let dir: CGFloat = spec.goingRight ? 1.0 : -1.0
            let s = spec.scale

            var bird = Path()
            switch spec.style {
            case .soaringHawk:
                // Broad gently arched soaring wings
                let tipY = flap * 4.5 * s
                bird.move(to: CGPoint(x: x - 18 * s, y: y + tipY))
                bird.addQuadCurve(to: CGPoint(x: x, y: y - 3 * s), control: CGPoint(x: x - 9 * s, y: y - 7 * s))
                bird.addQuadCurve(to: CGPoint(x: x + 18 * s, y: y + tipY), control: CGPoint(x: x + 9 * s, y: y - 7 * s))
                ctx.stroke(bird, with: .color(spec.color.opacity(0.82)), style: StrokeStyle(lineWidth: 2.8 * s, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: x - 4 * s, y: y - 2 * s, width: 8 * s, height: 4 * s)), with: .color(spec.color.opacity(0.85)))

            case .heron:
                // Deep graceful curved wings + outstretched neck + trailing legs!
                let tipY = flap * 9.0 * s
                bird.move(to: CGPoint(x: x - 16 * s, y: y + tipY))
                bird.addQuadCurve(to: CGPoint(x: x, y: y - 2 * s), control: CGPoint(x: x - 7 * s, y: y - 8 * s))
                bird.addQuadCurve(to: CGPoint(x: x + 16 * s, y: y + tipY), control: CGPoint(x: x + 7 * s, y: y - 8 * s))
                ctx.stroke(bird, with: .color(spec.color.opacity(0.85)), style: StrokeStyle(lineWidth: 2.4 * s, lineCap: .round))
                var bodyLine = Path()
                bodyLine.move(to: CGPoint(x: x - dir * 13 * s, y: y + 2 * s)) // trailing legs
                bodyLine.addLine(to: CGPoint(x: x + dir * 10 * s, y: y - 1 * s)) // neck & bill
                ctx.stroke(bodyLine, with: .color(spec.color.opacity(0.85)), style: StrokeStyle(lineWidth: 1.8 * s, lineCap: .round))

            case .pelican:
                // Swept gull/pelican M-wing silhouette
                let tipY = flap * 6.5 * s
                bird.move(to: CGPoint(x: x - 15 * s, y: y + tipY))
                bird.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - 7 * s, y: y - 7 * s))
                bird.addQuadCurve(to: CGPoint(x: x + 15 * s, y: y + tipY), control: CGPoint(x: x + 7 * s, y: y - 7 * s))
                ctx.stroke(bird, with: .color(spec.color.opacity(0.85)), style: StrokeStyle(lineWidth: 2.3 * s, lineCap: .round))

            case .loon:
                // Sleek straight-body waterbird with brisk wingbeats
                let tipY = flap * 7.5 * s
                bird.move(to: CGPoint(x: x - 11 * s, y: y + tipY))
                bird.addLine(to: CGPoint(x: x, y: y - 1 * s))
                bird.addLine(to: CGPoint(x: x + 11 * s, y: y + tipY))
                ctx.stroke(bird, with: .color(spec.color.opacity(0.85)), style: StrokeStyle(lineWidth: 2.2 * s, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: x - 6 * s, y: y - 1.5 * s, width: 12 * s, height: 3 * s)), with: .color(spec.color.opacity(0.9)))

            case .songbird:
                // Quick lively flapping songbird
                let tipY = flap * 7.0 * s
                bird.move(to: CGPoint(x: x - 9 * s, y: y + tipY))
                bird.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - 4 * s, y: y - 5 * s))
                bird.addQuadCurve(to: CGPoint(x: x + 9 * s, y: y + tipY), control: CGPoint(x: x + 4 * s, y: y - 5 * s))
                ctx.stroke(bird, with: .color(spec.color.opacity(0.88)), style: StrokeStyle(lineWidth: 2.2 * s, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: x - 3 * s, y: y - 1.5 * s, width: 6 * s, height: 3 * s)), with: .color(spec.color.opacity(0.92)))
            }
        }
    }

    // MARK: - Seasonal Particles (Blossoms, Fireflies, Falling Leaves, Snowflakes)

    private func drawSeasonalParticles(
        ctx: inout GraphicsContext,
        size: CGSize,
        time t: Double,
        season: SanctuarySeason,
        isNight: Bool,
        palette p: SanctuaryPalette
    ) {
        let count = 16
        for i in 0..<count {
            let seed = Double(i) * 37.3
            switch season.resolved {
            case .winter:
                let x = CGFloat((seed * 19.0 + sin(t * 0.9 + seed) * 18.0).truncatingRemainder(dividingBy: Double(size.width) + 20.0))
                let y = CGFloat((t * (20.0 + Double(i % 4) * 5.0) + seed * 13.0).truncatingRemainder(dividingBy: Double(size.height)))
                let r: CGFloat = (i % 3 == 0) ? 2.4 : 1.5
                ctx.fill(Path(ellipseIn: CGRect(x: abs(x), y: y, width: r * 2, height: r * 2)), with: .color(Color.white.opacity(isNight ? 0.55 : 0.72)))

            case .autumn:
                let x = CGFloat((seed * 23.0 + t * 12.0 + sin(t * 1.4 + seed) * 22.0).truncatingRemainder(dividingBy: Double(size.width)))
                let y = CGFloat((t * (16.0 + Double(i % 4) * 4.0) + seed * 17.0).truncatingRemainder(dividingBy: Double(size.height)))
                let leafCol = (i % 2 == 0) ? Color(hex: 0xD96B27).opacity(0.55) : Color(hex: 0xEAB308).opacity(0.55)
                ctx.fill(Path(ellipseIn: CGRect(x: abs(x), y: y, width: 6, height: 3.5)), with: .color(leafCol))

            case .spring:
                let x = CGFloat((seed * 29.0 + t * 14.0 + cos(t * 1.2 + seed) * 16.0).truncatingRemainder(dividingBy: Double(size.width)))
                let y = CGFloat((t * (14.0 + Double(i % 3) * 4.0) + seed * 15.0).truncatingRemainder(dividingBy: Double(size.height)))
                ctx.fill(Path(ellipseIn: CGRect(x: abs(x), y: y, width: 5, height: 3)), with: .color(Color(hex: 0xF9A8D4).opacity(0.55)))

            case .summer, .auto:
                if isNight {
                    // Warm summer fireflies gently pulsing!
                    let fx = CGFloat(((i * 73 + 21) % 96)) / 100.0 * size.width + CGFloat(sin(t * 0.7 + seed) * 14.0)
                    let fy = size.height * (0.48 + CGFloat((i * 31) % 44) / 100.0) + CGFloat(cos(t * 0.8 + seed) * 10.0)
                    let pulse = max(0.0, sin(t * 1.8 + seed))
                    ctx.fill(Path(ellipseIn: CGRect(x: fx - 3, y: fy - 3, width: 6, height: 6)), with: .color(Color(hex: 0xFDE047).opacity(pulse * 0.55)))
                }
            }
        }
    }
}
