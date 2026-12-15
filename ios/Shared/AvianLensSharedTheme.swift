import Foundation
import SwiftUI

// MARK: - Upgradeable Seasonal, Location Biome & Watch Style Token Engine
// Shared across AvianLens iOS, Control Center Extension, Apple Watch App, and Watch Complications.
// To add a new region, park, season, or Watch style later, append one descriptor entry here!

public enum SanctuarySeason: String, CaseIterable, Identifiable, Codable {
    case auto = "auto"
    case spring = "spring"
    case summer = "summer"
    case autumn = "autumn"
    case winter = "winter"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .auto: return "Auto (Calendar Season)"
        case .spring: return "Spring · Migration & Blossom"
        case .summer: return "Summer · Lush Canopy"
        case .autumn: return "Autumn · Ridge & Birch Foliage"
        case .winter: return "Winter · Frost & Northwoods"
        }
    }

    public var shortName: String {
        switch self {
        case .auto: return Self.currentCalendarSeason().shortName
        case .spring: return "Spring"
        case .summer: return "Summer"
        case .autumn: return "Autumn"
        case .winter: return "Winter"
        }
    }

    public var emoji: String {
        switch resolved {
        case .spring: return "🌸"
        case .summer: return "☀️"
        case .autumn: return "🍁"
        case .winter: return "❄️"
        case .auto: return "🌿"
        }
    }

    public var resolved: SanctuarySeason {
        self == .auto ? Self.currentCalendarSeason() : self
    }

    public static func currentCalendarSeason(date: Date = Date()) -> SanctuarySeason {
        let month = Calendar.current.component(.month, from: date)
        switch month {
        case 3, 4, 5: return .spring
        case 6, 7, 8: return .summer
        case 9, 10, 11: return .autumn
        default: return .winter
        }
    }

    /// Subtle seasonal accent shift hex (blended or used as seasonal badge accent)
    public var seasonalAccentHex: UInt32 {
        switch resolved {
        case .spring: return 0xE07A8B // Dogwood / Trillium blossom
        case .summer: return 0x2FA36B // Lush canopy emerald
        case .autumn: return 0xD96B27 // Blue Ridge / Birch amber-maple
        case .winter: return 0x5EA8D6 // Smoky frost / Ice blue
        case .auto: return 0xD14D2F
        }
    }
}

public enum SanctuaryBiome: String, CaseIterable, Identifiable, Codable {
    case auto = "auto"
    case classic = "classic"
    case ncBlueRidge = "nc_blue_ridge"
    case mnNorthwoods = "mn_northwoods"
    case ncCoastOcean = "nc_coast_ocean"
    case mnNorthShore = "mn_north_shore"
    case swampWetlands = "swamp_wetlands"
    case azDesert = "az_desert"
    case nationalPark = "national_park"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "Auto (Location & 10-mi Biome)"
        case .classic: return "Classic Sanctuary"
        case .ncBlueRidge: return "NC Blue Ridge & Piedmont Woods"
        case .mnNorthwoods: return "MN Northwoods & Boundary Waters"
        case .ncCoastOcean: return "Carolina Coast & Ocean (≤10 mi)"
        case .mnNorthShore: return "MN Lake Superior North Shore"
        case .swampWetlands: return "NC & MN Swamps / Sax-Zim Bog"
        case .azDesert: return "Arizona Sonoran Desert"
        case .nationalPark: return "National Park Woods"
        }
    }

    public var shortTitle: String {
        switch self {
        case .auto: return "Auto"
        case .classic: return "Sanctuary"
        case .ncBlueRidge: return "NC Blue Ridge"
        case .mnNorthwoods: return "MN Northwoods"
        case .ncCoastOcean: return "Carolina Coast"
        case .mnNorthShore: return "North Shore MN"
        case .swampWetlands: return "Swamp & Bog"
        case .azDesert: return "AZ Desert"
        case .nationalPark: return "National Park"
        }
    }

    public var emoji: String {
        switch self {
        case .auto: return "🧭"
        case .classic: return "🏡"
        case .ncBlueRidge: return "🏔️"
        case .mnNorthwoods: return "🌲"
        case .ncCoastOcean: return "🌊"
        case .mnNorthShore: return "⛵"
        case .swampWetlands: return "🌿"
        case .azDesert: return "🌵"
        case .nationalPark: return "🏞️"
        }
    }

    public var symbolName: String {
        switch self {
        case .auto: return "location.north.circle.fill"
        case .classic: return "bird.fill"
        case .ncBlueRidge: return "mountain.2.fill"
        case .mnNorthwoods: return "tree.fill"
        case .ncCoastOcean: return "water.waves"
        case .mnNorthShore: return "water.waves.and.arrow.up"
        case .swampWetlands: return "leaf.fill"
        case .azDesert: return "sun.dust.fill"
        case .nationalPark: return "signpost.right.and.left.fill"
        }
    }

    public var regionSubtitle: String {
        switch self {
        case .auto: return "Auto-detects National Parks, Coast (≤10 mi), Swamps, Desert, NC & MN"
        case .classic: return "Morning Meadow & Twilight Canopy"
        case .ncBlueRidge: return "Smokies · Pisgah · Piedmont Hemlock & Rhododendron"
        case .mnNorthwoods: return "Boundary Waters · Voyageurs · Boreal Spruce & Loon Lakes"
        case .ncCoastOcean: return "Outer Banks · Wrightsville · Topsail Atlantic Dunes"
        case .mnNorthShore: return "Duluth · Split Rock · Basalt Cliffs & Superior Cobalt"
        case .swampWetlands: return "Great Dismal Swamp · Congaree · Sax-Zim Bog Wetlands"
        case .azDesert: return "Saguaro · Sedona Red Rock · Sonoran Starlight"
        case .nationalPark: return "US National Park Woodland Preserve"
        }
    }
}

/// Upgradeable Apple Watch visual presentation style descriptor.
public enum WatchStylePack: String, CaseIterable, Identifiable, Codable {
    case sanctuary = "sanctuary"
    case fieldCompass = "field_compass"
    case trailInstrument = "trail_instrument"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .sanctuary: return "Sanctuary"
        case .fieldCompass: return "Field Compass"
        case .trailInstrument: return "Trail Instrument"
        }
    }

    public var subtitle: String {
        switch self {
        case .sanctuary: return "Warm serif cards matching iPhone"
        case .fieldCompass: return "High-contrast acoustic radar ring"
        case .trailInstrument: return "Monospace Hz/dB OLED telemetry"
        }
    }

    public var icon: String {
        switch self {
        case .sanctuary: return "bird.fill"
        case .fieldCompass: return "scope"
        case .trailInstrument: return "gauge.with.dots.needle.67percent"
        }
    }
}

/// Pure RGB hex token set for one lighting state (Day or Night) of any Biome Theme Pack.
public struct ThemeColorTokens: Codable, Equatable {
    public let isDark: Bool
    public let bg: UInt32
    public let surface: UInt32
    public let surfaceAlt: UInt32
    public let ink: UInt32
    public let inkSoft: UInt32
    public let border: UInt32
    public let brand: UInt32
    public let brandDeep: UInt32
    public let accent: UInt32
    public let accentHover: UInt32
    public let amber: UInt32
    public let sageBg: UInt32
    public let sageInk: UInt32
    public let warnBg: UInt32
    public let warnInk: UInt32
}

public struct BiomeThemePack {
    public let biome: SanctuaryBiome
    public let day: ThemeColorTokens
    public let night: ThemeColorTokens
}

/// Central data-driven theme registry — add new states/biomes here without touching any UI views!
public enum BiomeThemeRegistry {
    public static func pack(for biome: SanctuaryBiome) -> BiomeThemePack {
        switch biome {
        case .auto, .classic:
            return BiomeThemePack(
                biome: .classic,
                day: ThemeColorTokens(
                    isDark: false, bg: 0xF6F4EE, surface: 0xFFFFFF, surfaceAlt: 0xEFECE3,
                    ink: 0x16302B, inkSoft: 0x4F6660, border: 0xE4DFD3,
                    brand: 0x1A433B, brandDeep: 0x102A25, accent: 0xD14D2F, accentHover: 0xB83E22,
                    amber: 0xD98A1C, sageBg: 0xE4F3EC, sageInk: 0x166045, warnBg: 0xFFF3DE, warnInk: 0x8C5308
                ),
                night: ThemeColorTokens(
                    isDark: true, bg: 0x0D1715, surface: 0x152421, surfaceAlt: 0x1C302C,
                    ink: 0xF2EFE9, inkSoft: 0x9BB2AC, border: 0x253D38,
                    brand: 0x14332D, brandDeep: 0x0B1D1A, accent: 0xE86445, accentHover: 0xF2795C,
                    amber: 0xF0AA3D, sageBg: 0x173B2E, sageInk: 0x7EE0B5, warnBg: 0x3A2B12, warnInk: 0xF6C571
                )
            )

        case .ncBlueRidge:
            // Blue Ridge misty slate-blue + hemlock evergreen + rhododendron rose-crimson
            return BiomeThemePack(
                biome: .ncBlueRidge,
                day: ThemeColorTokens(
                    isDark: false, bg: 0xF2F5F7, surface: 0xFFFFFF, surfaceAlt: 0xE6EDF2,
                    ink: 0x1B2B38, inkSoft: 0x4F6475, border: 0xD4DFE8,
                    brand: 0x264860, brandDeep: 0x172D3F, accent: 0xC4455A, accentHover: 0xA63549,
                    amber: 0xD4882A, sageBg: 0xE1EFEA, sageInk: 0x1E5E4A, warnBg: 0xFDF2DF, warnInk: 0x8A5210
                ),
                night: ThemeColorTokens(
                    isDark: true, bg: 0x0D141C, surface: 0x15202C, surfaceAlt: 0x1D2C3C,
                    ink: 0xEFF4F8, inkSoft: 0x99AFC2, border: 0x293D52,
                    brand: 0x1C374D, brandDeep: 0x0E1E2B, accent: 0xE36278, accentHover: 0xF2798E,
                    amber: 0xF0AC4A, sageBg: 0x173530, sageInk: 0x7FDCC2, warnBg: 0x382914, warnInk: 0xF5C476
                )
            )

        case .mnNorthwoods:
            // Boreal spruce pine + birch bark cream + loon slate + aurora emerald night!
            return BiomeThemePack(
                biome: .mnNorthwoods,
                day: ThemeColorTokens(
                    isDark: false, bg: 0xF4F6F3, surface: 0xFFFFFF, surfaceAlt: 0xE8EEE8,
                    ink: 0x152922, inkSoft: 0x4B625A, border: 0xD5E0D7,
                    brand: 0x19473A, brandDeep: 0x0E2B23, accent: 0x2B7A9E, accentHover: 0x1F6180,
                    amber: 0xC98A28, sageBg: 0xDFEFE8, sageInk: 0x155A42, warnBg: 0xFBF2DE, warnInk: 0x85530C
                ),
                night: ThemeColorTokens(
                    isDark: true, bg: 0x091316, surface: 0x102026, surfaceAlt: 0x172E36,
                    ink: 0xEDF5F4, inkSoft: 0x8FB3B8, border: 0x21404A,
                    brand: 0x12383D, brandDeep: 0x081E24, accent: 0x34D399, accentHover: 0x5EEAD4,
                    amber: 0xEAB348, sageBg: 0x123B34, sageInk: 0x6EE7B7, warnBg: 0x332A14, warnInk: 0xF6C76E
                )
            )

        case .ncCoastOcean:
            // Outer Banks & Carolina Coast (≤10 mi): warm dune sand + Atlantic teal + pelican coral
            return BiomeThemePack(
                biome: .ncCoastOcean,
                day: ThemeColorTokens(
                    isDark: false, bg: 0xF8F5EE, surface: 0xFFFFFF, surfaceAlt: 0xEFEAE0,
                    ink: 0x12323D, inkSoft: 0x4A6B75, border: 0xDDD6C7,
                    brand: 0x0E5A6D, brandDeep: 0x093A47, accent: 0xE06246, accentHover: 0xC44E34,
                    amber: 0xE09B2D, sageBg: 0xDCF2F2, sageInk: 0x0D5C63, warnBg: 0xFFF3DE, warnInk: 0x8A550B
                ),
                night: ThemeColorTokens(
                    isDark: true, bg: 0x08151D, surface: 0x0F222E, surfaceAlt: 0x163040,
                    ink: 0xF0F6F8, inkSoft: 0x8FB4C4, border: 0x1F4154,
                    brand: 0x0E3D4F, brandDeep: 0x07232E, accent: 0x38BDF8, accentHover: 0x7DD3FC,
                    amber: 0xF5B547, sageBg: 0x113A42, sageInk: 0x67E8F9, warnBg: 0x3A2C14, warnInk: 0xF7C978
                )
            )

        case .mnNorthShore:
            // Lake Superior North Shore: basalt cliff charcoal + Superior cobalt + Lake Superior agate rust
            return BiomeThemePack(
                biome: .mnNorthShore,
                day: ThemeColorTokens(
                    isDark: false, bg: 0xF2F5F8, surface: 0xFFFFFF, surfaceAlt: 0xE5ECF3,
                    ink: 0x172636, inkSoft: 0x4D6073, border: 0xCFDCE8,
                    brand: 0x1B4978, brandDeep: 0x102D4C, accent: 0xC65632, accentHover: 0xA84323,
                    amber: 0xD68B24, sageBg: 0xDFECF7, sageInk: 0x1A4F7A, warnBg: 0xFCF1DF, warnInk: 0x8A5212
                ),
                night: ThemeColorTokens(
                    isDark: true, bg: 0x0A121C, surface: 0x121E2E, surfaceAlt: 0x1B2B40,
                    ink: 0xEDF3FA, inkSoft: 0x90A9C4, border: 0x263C57,
                    brand: 0x183A61, brandDeep: 0x0B1E36, accent: 0xE57A4E, accentHover: 0xF4936A,
                    amber: 0xF0AE43, sageBg: 0x15314F, sageInk: 0x7CC4FA, warnBg: 0x382814, warnInk: 0xF5C270
                )
            )

        case .swampWetlands:
            // Great Dismal Swamp / Congaree / Sax-Zim Bog: Spanish moss olive + blackwater amber + warbler gold
            return BiomeThemePack(
                biome: .swampWetlands,
                day: ThemeColorTokens(
                    isDark: false, bg: 0xF4F3EB, surface: 0xFFFFFF, surfaceAlt: 0xE9E8DC,
                    ink: 0x222D1E, inkSoft: 0x56634F, border: 0xD8D7C6,
                    brand: 0x344E32, brandDeep: 0x20321F, accent: 0xC88A16, accentHover: 0xA8720E,
                    amber: 0xD99B1E, sageBg: 0xE5EEDF, sageInk: 0x2D5428, warnBg: 0xFAF0D7, warnInk: 0x7D5308
                ),
                night: ThemeColorTokens(
                    isDark: true, bg: 0x0F140E, surface: 0x182017, surfaceAlt: 0x212D1F,
                    ink: 0xF0F1E8, inkSoft: 0xA2AE9A, border: 0x2F3F2C,
                    brand: 0x253B24, brandDeep: 0x142113, accent: 0xEAB308, accentHover: 0xFACC15,
                    amber: 0xF2B83B, sageBg: 0x20361E, sageInk: 0xA3E685, warnBg: 0x3B2E10, warnInk: 0xF8CF6A
                )
            )

        case .azDesert:
            // Arizona Sonoran Desert: sun-baked sandstone + saguaro sage + Sedona terracotta + starlight indigo
            return BiomeThemePack(
                biome: .azDesert,
                day: ThemeColorTokens(
                    isDark: false, bg: 0xFAF4EC, surface: 0xFFFFFF, surfaceAlt: 0xF2E7D8,
                    ink: 0x332018, inkSoft: 0x735648, border: 0xE6D6C3,
                    brand: 0x7D3B26, brandDeep: 0x4E2215, accent: 0xD45A28, accentHover: 0xB84618,
                    amber: 0xE09224, sageBg: 0xE5EFE4, sageInk: 0x35613B, warnBg: 0xFDF0D5, warnInk: 0x8F530C
                ),
                night: ThemeColorTokens(
                    isDark: true, bg: 0x14101B, surface: 0x1E1829, surfaceAlt: 0x292138,
                    ink: 0xF7EFE8, inkSoft: 0xB5A4BA, border: 0x3A2F4D,
                    brand: 0x4A2838, brandDeep: 0x281421, accent: 0xF07B4A, accentHover: 0xFA966B,
                    amber: 0xF4B44E, sageBg: 0x21382A, sageInk: 0x8EE0A6, warnBg: 0x3D2B17, warnInk: 0xF7C679
                )
            )

        case .nationalPark:
            // US National Park Woods: ranger parchment + deep park evergreen + arrowhead bronze-rust
            return BiomeThemePack(
                biome: .nationalPark,
                day: ThemeColorTokens(
                    isDark: false, bg: 0xF5F2E9, surface: 0xFFFFFF, surfaceAlt: 0xEBE5D7,
                    ink: 0x1D2B1F, inkSoft: 0x4E6150, border: 0xDBD3C0,
                    brand: 0x1F4A2E, brandDeep: 0x122E1C, accent: 0xB85627, accentHover: 0x9A441B,
                    amber: 0xC98B27, sageBg: 0xE0EFE2, sageInk: 0x1D5C2E, warnBg: 0xFBF0D9, warnInk: 0x87520A
                ),
                night: ThemeColorTokens(
                    isDark: true, bg: 0x0C140F, surface: 0x142119, surfaceAlt: 0x1C2E23,
                    ink: 0xF2EFE6, inkSoft: 0x9AB0A0, border: 0x284031,
                    brand: 0x183B24, brandDeep: 0x0C2113, accent: 0xDE743E, accentHover: 0xF08B56,
                    amber: 0xEBB046, sageBg: 0x163823, sageInk: 0x7CE09B, warnBg: 0x382A12, warnInk: 0xF5C66E
                )
            )
        }
    }

    public static func resolvedTokens(biome: SanctuaryBiome, season: SanctuarySeason, isNight: Bool) -> ThemeColorTokens {
        let base = isNight ? pack(for: biome).night : pack(for: biome).day
        // Subtle seasonal adaptation: keeps every biome legible while shifting autumn/winter/spring accents
        guard biome != .classic else { return base }
        switch season.resolved {
        case .autumn:
            return ThemeColorTokens(
                isDark: base.isDark, bg: base.bg, surface: base.surface, surfaceAlt: base.surfaceAlt,
                ink: base.ink, inkSoft: base.inkSoft, border: base.border,
                brand: base.brand, brandDeep: base.brandDeep,
                accent: isNight ? 0xEE7E38 : 0xCC5B1E,
                accentHover: isNight ? 0xF59656 : 0xAD4812,
                amber: 0xE09624, sageBg: base.sageBg, sageInk: base.sageInk,
                warnBg: base.warnBg, warnInk: base.warnInk
            )
        case .winter:
            return ThemeColorTokens(
                isDark: base.isDark, bg: base.bg, surface: base.surface, surfaceAlt: base.surfaceAlt,
                ink: base.ink, inkSoft: base.inkSoft, border: base.border,
                brand: base.brand, brandDeep: base.brandDeep,
                accent: isNight ? 0x60B8F0 : 0x2F78A8,
                accentHover: isNight ? 0x86CCFA : 0x22608A,
                amber: base.amber, sageBg: base.sageBg, sageInk: base.sageInk,
                warnBg: base.warnBg, warnInk: base.warnInk
            )
        case .spring:
            return ThemeColorTokens(
                isDark: base.isDark, bg: base.bg, surface: base.surface, surfaceAlt: base.surfaceAlt,
                ink: base.ink, inkSoft: base.inkSoft, border: base.border,
                brand: base.brand, brandDeep: base.brandDeep,
                accent: base.accent, accentHover: base.accentHover,
                amber: 0xE08C3E, sageBg: base.sageBg, sageInk: base.sageInk,
                warnBg: base.warnBg, warnInk: base.warnInk
            )
        case .summer, .auto:
            return base
        }
    }
}

// MARK: - Offline Coordinate -> Biome Resolver (NC & MN Centric + National Parks + AZ Desert + ≤10 mi Ocean)

public struct ResolvedLocationBiome: Equatable {
    public let biome: SanctuaryBiome
    public let detailLabel: String
}

public enum LocationBiomeResolver {
    private struct AnchorPoint {
        let name: String
        let lat: Double
        let lon: Double
        let radiusMiles: Double
        let biome: SanctuaryBiome
    }

    /// Key NC, MN, National Park, Coastal (10 mi), Swamp/Bog, and Arizona Desert anchors.
    /// Easy to upgrade: append new parks, coastlines, or wildlife refuges right here!
    private static let anchors: [AnchorPoint] = [
        // --- Ocean / Carolina Coast (≤ 10 miles!) ---
        AnchorPoint(name: "Outer Banks Coast", lat: 35.958, lon: -75.624, radiusMiles: 10.0, biome: .ncCoastOcean),
        AnchorPoint(name: "Cape Hatteras Coast", lat: 35.252, lon: -75.529, radiusMiles: 10.0, biome: .ncCoastOcean),
        AnchorPoint(name: "Emerald Isle / Beaufort Coast", lat: 34.685, lon: -76.951, radiusMiles: 10.0, biome: .ncCoastOcean),
        AnchorPoint(name: "Topsail Beach Coast", lat: 34.365, lon: -77.630, radiusMiles: 10.0, biome: .ncCoastOcean),
        AnchorPoint(name: "Wrightsville / Wilmington Coast", lat: 34.208, lon: -77.796, radiusMiles: 10.0, biome: .ncCoastOcean),
        AnchorPoint(name: "Oak Island / Bald Head Coast", lat: 33.914, lon: -78.155, radiusMiles: 10.0, biome: .ncCoastOcean),
        AnchorPoint(name: "Myrtle / Charleston Coast", lat: 33.689, lon: -78.886, radiusMiles: 10.0, biome: .ncCoastOcean),

        // --- MN Lake Superior North Shore (≤ 10 miles!) ---
        AnchorPoint(name: "Duluth North Shore", lat: 46.786, lon: -92.100, radiusMiles: 10.0, biome: .mnNorthShore),
        AnchorPoint(name: "Two Harbors / Split Rock", lat: 47.200, lon: -91.367, radiusMiles: 10.0, biome: .mnNorthShore),
        AnchorPoint(name: "Grand Marais North Shore", lat: 47.750, lon: -90.334, radiusMiles: 10.0, biome: .mnNorthShore),

        // --- Swamps & Bogs (NC + MN Wetlands!) ---
        AnchorPoint(name: "Great Dismal Swamp", lat: 36.565, lon: -76.470, radiusMiles: 20.0, biome: .swampWetlands),
        AnchorPoint(name: "Merchants Millpond Swamp", lat: 36.437, lon: -76.702, radiusMiles: 14.0, biome: .swampWetlands),
        AnchorPoint(name: "Alligator River Wetlands", lat: 35.804, lon: -75.875, radiusMiles: 18.0, biome: .swampWetlands),
        AnchorPoint(name: "Congaree Swamp NP", lat: 33.794, lon: -80.782, radiusMiles: 14.0, biome: .swampWetlands),
        AnchorPoint(name: "Sax-Zim Bog (MN)", lat: 47.190, lon: -92.694, radiusMiles: 18.0, biome: .swampWetlands),
        AnchorPoint(name: "Big Bog Wetlands (MN)", lat: 48.180, lon: -94.510, radiusMiles: 18.0, biome: .swampWetlands),

        // --- National Parks (Woods & Special Parks) ---
        AnchorPoint(name: "Great Smoky Mountains NP", lat: 35.612, lon: -83.489, radiusMiles: 26.0, biome: .nationalPark),
        AnchorPoint(name: "Voyageurs National Park (MN)", lat: 48.484, lon: -92.827, radiusMiles: 24.0, biome: .nationalPark),
        AnchorPoint(name: "Shenandoah National Park", lat: 38.532, lon: -78.435, radiusMiles: 24.0, biome: .nationalPark),
        AnchorPoint(name: "Saguaro National Park (AZ)", lat: 32.296, lon: -111.166, radiusMiles: 22.0, biome: .azDesert),
        AnchorPoint(name: "Grand Canyon National Park (AZ)", lat: 36.106, lon: -112.113, radiusMiles: 25.0, biome: .azDesert),
        AnchorPoint(name: "Acadia National Park", lat: 44.338, lon: -68.273, radiusMiles: 18.0, biome: .nationalPark),
        AnchorPoint(name: "Yosemite National Park", lat: 37.865, lon: -119.538, radiusMiles: 26.0, biome: .nationalPark),
        AnchorPoint(name: "Yellowstone National Park", lat: 44.428, lon: -110.588, radiusMiles: 35.0, biome: .nationalPark)
    ]

    public static func resolve(latitude: Double, longitude: Double) -> ResolvedLocationBiome {
        // 1. Check specific high-priority anchors first (10-mi Ocean, Swamps/Bogs, National Parks)
        var bestMatch: (AnchorPoint, Double)? = nil
        for anchor in anchors {
            let d = haversineMiles(lat1: latitude, lon1: longitude, lat2: anchor.lat, lon2: anchor.lon)
            if d <= anchor.radiusMiles {
                if bestMatch == nil || d < bestMatch!.1 {
                    bestMatch = (anchor, d)
                }
            }
        }
        if let (anchor, dist) = bestMatch {
            let distStr = dist < 1.0 ? "Inside \(anchor.name)" : "\(anchor.name) · \(String(format: "%.1f", dist)) mi"
            return ResolvedLocationBiome(biome: anchor.biome, detailLabel: distStr)
        }

        // 2. Broad State / Region Fallbacks (NC-centric, MN-centric, Arizona Desert)
        // Arizona Desert bounds
        if (31.3...37.0).contains(latitude) && (-114.8...(-109.0)).contains(longitude) {
            return ResolvedLocationBiome(biome: .azDesert, detailLabel: "Arizona Sonoran Region")
        }
        // Minnesota bounds
        if (43.5...49.4).contains(latitude) && (-97.3...(-89.4)).contains(longitude) {
            return ResolvedLocationBiome(biome: .mnNorthwoods, detailLabel: "Minnesota Northwoods")
        }
        // North Carolina bounds (Blue Ridge & Piedmont Woods)
        if (33.8...36.6).contains(latitude) && (-84.3...(-75.4)).contains(longitude) {
            let label = longitude < -80.8 ? "NC Blue Ridge Mountains" : "NC Piedmont Woods"
            return ResolvedLocationBiome(biome: .ncBlueRidge, detailLabel: label)
        }

        return ResolvedLocationBiome(biome: .classic, detailLabel: "Backyard Sanctuary")
    }

    public static func haversineMiles(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let r = 3958.8 // Earth radius in statute miles
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) * sin(dLon / 2) * sin(dLon / 2)
        return 2.0 * r * atan2(sqrt(a), sqrt(max(0, 1.0 - a)))
    }
}

// MARK: - Shared Watch Sync Payload (iPhone <-> Apple Watch + Watch Complications)

public struct WatchSightingItem: Identifiable, Codable, Hashable {
    public let id: String
    public let species: String
    public let confidencePct: Int
    public let timestamp: TimeInterval
    public let isAudio: Bool
    public let favorite: Bool

    public init(id: String, species: String, confidencePct: Int, timestamp: TimeInterval, isAudio: Bool, favorite: Bool) {
        self.id = id
        self.species = species
        self.confidencePct = confidencePct
        self.timestamp = timestamp
        self.isAudio = isAudio
        self.favorite = favorite
    }
}

public struct WatchSyncSnapshot: Codable, Equatable {
    public var speciesCount: Int
    public var verifiedVisits: Int
    public var lastSpecies: String
    public var lastUpdated: TimeInterval
    public var activeBiomeRaw: String
    public var activeSeasonRaw: String
    public var isNight: Bool
    public var watchStyleRaw: String
    public var locationLabel: String
    public var recentSightings: [WatchSightingItem]

    public init(
        speciesCount: Int = 3,
        verifiedVisits: Int = 3,
        lastSpecies: String = "Northern Cardinal",
        lastUpdated: TimeInterval = Date().timeIntervalSince1970,
        activeBiomeRaw: String = SanctuaryBiome.ncBlueRidge.rawValue,
        activeSeasonRaw: String = SanctuarySeason.currentCalendarSeason().rawValue,
        isNight: Bool = false,
        watchStyleRaw: String = WatchStylePack.fieldCompass.rawValue,
        locationLabel: String = "Backyard Sanctuary",
        recentSightings: [WatchSightingItem] = [
            WatchSightingItem(id: "sample-cardinal", species: "Northern Cardinal", confidencePct: 94, timestamp: Date().timeIntervalSince1970 - 1800, isAudio: false, favorite: true),
            WatchSightingItem(id: "sample-chickadee", species: "Black-capped Chickadee", confidencePct: 91, timestamp: Date().timeIntervalSince1970 - 5400, isAudio: false, favorite: false),
            WatchSightingItem(id: "sample-goldfinch", species: "American Goldfinch", confidencePct: 89, timestamp: Date().timeIntervalSince1970 - 11000, isAudio: false, favorite: true)
        ]
    ) {
        self.speciesCount = speciesCount
        self.verifiedVisits = verifiedVisits
        self.lastSpecies = lastSpecies
        self.lastUpdated = lastUpdated
        self.activeBiomeRaw = activeBiomeRaw
        self.activeSeasonRaw = activeSeasonRaw
        self.isNight = isNight
        self.watchStyleRaw = watchStyleRaw
        self.locationLabel = locationLabel
        self.recentSightings = recentSightings
    }

    public var biome: SanctuaryBiome { SanctuaryBiome(rawValue: activeBiomeRaw) ?? .classic }
    public var season: SanctuarySeason { SanctuarySeason(rawValue: activeSeasonRaw) ?? .auto }
    public var watchStyle: WatchStylePack { WatchStylePack(rawValue: watchStyleRaw) ?? .fieldCompass }
}

public extension Color {
    init(sharedHex hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
