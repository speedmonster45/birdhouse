import XCTest
import CoreBluetooth
@testable import AvianLens

final class AvianLensCoreTests: XCTestCase {

    // MARK: - 1. LocalNetworkGuard RFC-1918 & Private LAN Enforcement

    func testLocalNetworkHostAllowsPrivateAndLocalHosts() {
        XCTAssertTrue(LocalNetworkGuard.isLocalNetworkHost("avianlens.local"))
        XCTAssertTrue(LocalNetworkGuard.isLocalNetworkHost("localhost"))
        XCTAssertTrue(LocalNetworkGuard.isLocalNetworkHost("127.0.0.1"))
        XCTAssertTrue(LocalNetworkGuard.isLocalNetworkHost("10.0.0.42"))
        XCTAssertTrue(LocalNetworkGuard.isLocalNetworkHost("172.16.5.10"))
        XCTAssertTrue(LocalNetworkGuard.isLocalNetworkHost("172.31.255.254"))
        XCTAssertTrue(LocalNetworkGuard.isLocalNetworkHost("192.168.1.50"))
        XCTAssertTrue(LocalNetworkGuard.isLocalNetworkHost("169.254.10.20"))
        XCTAssertTrue(LocalNetworkGuard.isLocalNetworkHost("fe80::1"))
        XCTAssertTrue(LocalNetworkGuard.isLocalNetworkHost("fd12:3456::1"))
    }

    func testLocalNetworkHostBlocksPublicInternetHosts() {
        XCTAssertFalse(LocalNetworkGuard.isLocalNetworkHost(""))
        XCTAssertFalse(LocalNetworkGuard.isLocalNetworkHost("avianlens-prod.onrender.com"))
        XCTAssertFalse(LocalNetworkGuard.isLocalNetworkHost("8.8.8.8"))
        XCTAssertFalse(LocalNetworkGuard.isLocalNetworkHost("1.1.1.1"))
        XCTAssertFalse(LocalNetworkGuard.isLocalNetworkHost("172.15.0.1"))
        XCTAssertFalse(LocalNetworkGuard.isLocalNetworkHost("172.32.0.1"))
        XCTAssertFalse(LocalNetworkGuard.isLocalNetworkHost("192.169.1.1"))
        XCTAssertFalse(LocalNetworkGuard.isLocalNetworkHost("example.com"))
    }

    func testValidateLocalHubURLStripsTrailingSlashAndRejectsPublic() throws {
        let valid = try LocalNetworkGuard.validateLocalHubURL("http://192.168.1.50:8000/")
        XCTAssertEqual(valid.absoluteString, "http://192.168.1.50:8000")

        XCTAssertThrowsError(try LocalNetworkGuard.validateLocalHubURL("https://avianlens-prod.onrender.com")) { error in
            guard case LocalNetworkError.nonLocalHostBlocked = error else {
                return XCTFail("Expected nonLocalHostBlocked, got \(error)")
            }
        }
        XCTAssertThrowsError(try LocalNetworkGuard.validateLocalHubURL("ftp://192.168.1.50"))
    }

    // MARK: - 2. BLE Protocol Contract Parity (docs/PROTOCOL_CONTRACT.md)

    func testBLEContractUUIDsAndPrefixMatchFirmware() {
        XCTAssertEqual(
            BLEProvisioningManager.serviceUUID.uuidString.lowercased(),
            "7a9c1000-4b2e-4f8a-9c31-1e2d3f4a5b60"
        )
        XCTAssertEqual(
            BLEProvisioningManager.configCharUUID.uuidString.lowercased(),
            "7a9c1001-4b2e-4f8a-9c31-1e2d3f4a5b60"
        )
        XCTAssertEqual(
            BLEProvisioningManager.statusCharUUID.uuidString.lowercased(),
            "7a9c1002-4b2e-4f8a-9c31-1e2d3f4a5b60"
        )
        XCTAssertEqual(BLEProvisioningManager.devicePrefix, "AvianLens-")
    }

    // MARK: - 3. BirdCatalog Offline Acoustic Matching

    func testBirdCatalogAcousticMatchingSeparatesWhistleFromBroadbandCry() {
        // Pure whistle in 2.6 kHz range -> tonal songbird (Cardinal / Titmouse / Robin)
        let tonalMatches = BirdCatalog.shared.matchOfflineCandidates(
            dominantFreqHz: 2600,
            bandwidthHz: 400,
            tonality: 0.90,
            birdScore: 0.85
        )
        XCTAssertEqual(tonalMatches.count, 3)
        XCTAssertTrue(tonalMatches.allSatisfy { $0.confidence <= 0.72 && $0.confidence >= 0.18 })
        XCTAssertNotEqual(tonalMatches.first?.species, "Blue Jay")

        // Low-frequency fallback handles silence without crashing
        let silentMatches = BirdCatalog.shared.matchOfflineCandidates(
            dominantFreqHz: 0,
            bandwidthHz: 0,
            tonality: 0,
            birdScore: 0
        )
        XCTAssertEqual(silentMatches.count, 3)
        XCTAssertLessThanOrEqual(silentMatches[0].confidence, 0.50)
    }

    // MARK: - 4. BirdScheduleEngine 3% Wake/Sleep Trigger Math

    func testTimeWindowThreePercentTriggerAndMidnightWrap() {
        // 6:00 AM - 8:00 AM = 120 minutes; 3% = 3.6 -> rounds to 4 min -> 6:04 AM (364)
        let morning = TimeWindowMinutes(startHour: 6, startMinute: 0, endHour: 8, endMinute: 0)
        XCTAssertEqual(morning.durationMinutes, 120)
        XCTAssertEqual(morning.threePercentTriggerMinute, 364)
        XCTAssertEqual(morning.threePercentHour, 6)
        XCTAssertEqual(morning.threePercentMinute, 4)
        XCTAssertTrue(morning.contains(minuteOfDay: 360))
        XCTAssertTrue(morning.contains(minuteOfDay: 480))
        XCTAssertFalse(morning.contains(minuteOfDay: 500))

        // Midnight wrap: 11:00 PM (1380) -> 1:00 AM (1500), 120 min
        let nocturnal = TimeWindowMinutes(startHour: 23, startMinute: 0, endHour: 1, endMinute: 0)
        XCTAssertEqual(nocturnal.durationMinutes, 120)
        XCTAssertTrue(nocturnal.contains(minuteOfDay: 1410)) // 11:30 PM
        XCTAssertTrue(nocturnal.contains(minuteOfDay: 30))   // 12:30 AM
        XCTAssertFalse(nocturnal.contains(minuteOfDay: 720)) // Noon
    }

    func testRegionalBirdSchedulesAvailableForAllBiomes() {
        for biome in SanctuaryBiome.allCases {
            let schedules = BirdScheduleEngine.schedules(for: biome, season: .spring)
            XCTAssertFalse(schedules.isEmpty, "Expected schedules for biome \(biome.rawValue)")
        }
    }

    // MARK: - 5. FeatureFlags & App Review Compliance

    @MainActor
    func testFeatureFlagsConsumerFeaturesEnabledAndSandboxReceiptNeverEnablesDev() {
        let store = FeatureFlagStore()
        // Shipped consumer features MUST be enabled (even in Release)
        XCTAssertTrue(store.devBiomeThemes)
        XCTAssertTrue(store.devBirdSchedules)
        XCTAssertTrue(store.devWatchStyles)
        XCTAssertTrue(store.devActivityForecast)
        XCTAssertTrue(store.devRarityBadges)
        XCTAssertTrue(store.devSpeciesCompare)
        XCTAssertTrue(store.devCadBlueprint)

        // Sandbox receipt MUST NEVER turn on TestFlight/Dev UI during App Review
        XCTAssertFalse(store.isTestFlightBuild)
        #if DEBUG
        XCTAssertTrue(store.isDevOrBetaBuild)
        #else
        XCTAssertFalse(store.isDevOrBetaBuild)
        XCTAssertFalse(store.devABSwitchboard)
        XCTAssertFalse(store.usbSnapBench)
        #endif
    }

    // MARK: - 6. Privacy Manifest Presence in Bundle

    func testPrivacyManifestEmbeddedInMainAppBundle() throws {
        let appBundle = Bundle(for: FeatureFlagStore.self)
        let manifestURL = appBundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy")
        XCTAssertNotNil(manifestURL, "PrivacyInfo.xcprivacy must be bundled in AvianLens.app")
        if let url = manifestURL {
            let data = try Data(contentsOf: url)
            let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            XCTAssertEqual(plist?["NSPrivacyTracking"] as? Bool, false)
            let apiTypes = plist?["NSPrivacyAccessedAPITypes"] as? [[String: Any]] ?? []
            XCTAssertTrue(
                apiTypes.contains { ($0["NSPrivacyAccessedAPIType"] as? String) == "NSPrivacyAccessedAPICategoryUserDefaults" },
                "PrivacyInfo.xcprivacy must declare NSPrivacyAccessedAPICategoryUserDefaults"
            )
        }
    }
}
