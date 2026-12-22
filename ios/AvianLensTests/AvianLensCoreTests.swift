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

    func testOfficialCloudHubURLValidationAllowsAvianLensCloudAndRejectsArbitraryPublic() throws {
        XCTAssertTrue(LocalNetworkGuard.isOfficialAvianLensCloudURL("https://avianlens-prod.onrender.com"))
        XCTAssertTrue(LocalNetworkGuard.isOfficialAvianLensCloudURL("https://avianlens-prod.onrender.com/"))
        XCTAssertTrue(LocalNetworkGuard.isOfficialAvianLensCloudURL("https://avianlens-dev.onrender.com"))
        // Plaintext HTTP and lookalike domains MUST be rejected
        XCTAssertFalse(LocalNetworkGuard.isOfficialAvianLensCloudURL("http://avianlens-prod.onrender.com"))
        XCTAssertFalse(LocalNetworkGuard.isOfficialAvianLensCloudURL("https://avianlens-prod.onrender.com.evil.com"))
        XCTAssertFalse(LocalNetworkGuard.isOfficialAvianLensCloudURL("https://example.com"))

        let cloud = try LocalNetworkGuard.validateFeederHubURL("https://avianlens-prod.onrender.com/")
        XCTAssertEqual(cloud.absoluteString, "https://avianlens-prod.onrender.com")

        let lan = try LocalNetworkGuard.validateFeederHubURL("http://192.168.86.153:8000/")
        XCTAssertEqual(lan.absoluteString, "http://192.168.86.153:8000")

        XCTAssertThrowsError(try LocalNetworkGuard.validateFeederHubURL("http://avianlens-prod.onrender.com"))
        XCTAssertThrowsError(try LocalNetworkGuard.validateFeederHubURL("https://evil.example.com"))
        XCTAssertThrowsError(try LocalNetworkGuard.validateFeederHubURL("http://8.8.8.8:8000"))
    }

    func testLiveCameraPreviewURLStrictlyRequiresLocalNetwork() throws {
        let fromBareIP = try LocalNetworkGuard.validateLiveCameraPreviewURL("192.168.86.153")
        XCTAssertEqual(fromBareIP.absoluteString, "http://192.168.86.153")

        let fromFullURL = try LocalNetworkGuard.validateLiveCameraPreviewURL("http://192.168.86.153/")
        XCTAssertEqual(fromFullURL.absoluteString, "http://192.168.86.153")

        let fromMDNS = try LocalNetworkGuard.validateLiveCameraPreviewURL("avianlens.local")
        XCTAssertEqual(fromMDNS.absoluteString, "http://avianlens.local")

        // Live /snap preview MUST reject ALL public hosts, even official cloud Render
        XCTAssertThrowsError(try LocalNetworkGuard.validateLiveCameraPreviewURL("https://avianlens-prod.onrender.com"))
        XCTAssertThrowsError(try LocalNetworkGuard.validateLiveCameraPreviewURL("8.8.8.8"))
        XCTAssertThrowsError(try LocalNetworkGuard.validateLiveCameraPreviewURL("   "))
    }

    @MainActor
    func testPairFeederSupportsOfficialCloudAndRejectsArbitraryPublic() throws {
        let guardObj = LocalNetworkGuard()
        let before = guardObj.pairedFeeders
        let beforeActive = guardObj.activeFeederId
        defer {
            guardObj.pairedFeeders = before
            guardObj.activeFeederId = beforeActive
        }

        XCTAssertThrowsError(try guardObj.pairFeeder(
            deviceId: "feeder-test",
            displayName: "Bad Host",
            hubURL: "https://untrusted.example.com",
            apiKey: "secret"
        ))

        try guardObj.pairFeeder(
            deviceId: "feeder-4480-test",
            displayName: "Bench Feeder",
            hubURL: "https://avianlens-prod.onrender.com/",
            apiKey: "test-key",
            verifiedLocalIP: "192.168.86.153"
        )
        let paired = guardObj.pairedFeeders.first(where: { $0.deviceId == "feeder-4480-test" })
        XCTAssertNotNil(paired)
        XCTAssertEqual(paired?.hubURL, "https://avianlens-prod.onrender.com")
        XCTAssertEqual(paired?.networkLabel, "AvianLens Cloud (HTTPS)")
        XCTAssertEqual(paired?.lastVerifiedLocalIP, "192.168.86.153")
        if let paired {
            guardObj.removePairedFeeder(paired)
        }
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
        XCTAssertEqual(
            BLEProvisioningManager.scanCharUUID.uuidString.lowercased(),
            "7a9c1003-4b2e-4f8a-9c31-1e2d3f4a5b60"
        )
        XCTAssertEqual(BLEProvisioningManager.devicePrefix, "AvianLens-")
    }

    func testBLEWiFiScanJSONParsingDeduplicatesAndSortsStrongestFirst() {
        let json = """
        [
            {"s": "", "r": -30},
            {"s": "505WiFi", "r": -68},
            {"s": "Neighbor2G", "r": -55},
            {"s": "505WiFi", "r": -47},
            {"s": "   ", "r": -40}
        ]
        """.data(using: .utf8)!

        let parsed = BLEProvisioningManager.parseScannedWiFiNetworks(from: json)
        XCTAssertEqual(parsed.count, 2)
        XCTAssertEqual(parsed[0], ScannedWiFiNetwork(ssid: "505WiFi", rssi: -47))
        XCTAssertEqual(parsed[1], ScannedWiFiNetwork(ssid: "Neighbor2G", rssi: -55))

        XCTAssertTrue(BLEProvisioningManager.parseScannedWiFiNetworks(from: Data("[]".utf8)).isEmpty)
        XCTAssertTrue(BLEProvisioningManager.parseScannedWiFiNetworks(from: Data("not-json".utf8)).isEmpty)
    }

    // MARK: - 2b. mDNS Auto-Discovery, BLE Device ID Derivation & Live Feed (T-022)

    func testParseFeederTXTDictionaryParsesValidMetadataAndSanitizesUntrustedAPIURL() {
        let validTXT: [String: String] = [
            "device_id": "feeder-4480",
            "api_url": "https://avianlens-prod.onrender.com/",
            "fw": "1.0.0",
            "live": "1"
        ]
        let feeder = LocalNetworkGuard.parseFeederTXTDictionary(
            validTXT,
            name: "feeder-4480",
            host: "192.168.86.153",
            port: 80
        )
        XCTAssertNotNil(feeder)
        XCTAssertEqual(feeder?.deviceId, "feeder-4480")
        XCTAssertEqual(feeder?.host, "192.168.86.153")
        XCTAssertEqual(feeder?.port, 80)
        XCTAssertEqual(feeder?.apiUrl, "https://avianlens-prod.onrender.com")
        XCTAssertEqual(feeder?.cameraBaseURL, "http://192.168.86.153")
        XCTAssertTrue(feeder?.supportsLiveFeed ?? false)

        // Untrusted third-party api_url in TXT must be sanitized back to official cloud hub
        let untrustedTXT: [String: String] = [
            "device_id": "feeder-9999",
            "api_url": "https://evil.example.com",
            "live": "0"
        ]
        let sanitized = LocalNetworkGuard.parseFeederTXTDictionary(
            untrustedTXT,
            name: "feeder-9999",
            host: "192.168.1.44",
            port: 8080
        )
        XCTAssertEqual(sanitized?.apiUrl, LocalNetworkGuard.defaultCloudHubURL)
        XCTAssertEqual(sanitized?.cameraBaseURL, "http://192.168.1.44:8080")
        XCTAssertFalse(sanitized?.supportsLiveFeed ?? true)

        // Public host or missing device_id MUST be rejected
        XCTAssertNil(LocalNetworkGuard.parseFeederTXTDictionary(validTXT, name: "feeder-4480", host: "8.8.8.8", port: 80))
        XCTAssertNil(LocalNetworkGuard.parseFeederTXTDictionary(["live": "1"], name: "feeder-4480", host: "192.168.86.153", port: 80))
    }

    func testDeriveDeviceIdFromBLEName() {
        XCTAssertEqual(BLEProvisioningManager.deriveDeviceId(fromBLEName: "AvianLens-4480"), "feeder-4480")
        XCTAssertEqual(BLEProvisioningManager.deriveDeviceId(fromBLEName: "  AvianLens-ABCD  "), "feeder-ABCD")
        XCTAssertEqual(BLEProvisioningManager.deriveDeviceId(fromBLEName: "feeder-custom"), "feeder-custom")
        XCTAssertEqual(BLEProvisioningManager.deriveDeviceId(fromBLEName: "   "), "feeder-01")
    }

    @MainActor
    func testConnectDiscoveredFeederSetsCameraIPAndPairs() throws {
        let guardObj = LocalNetworkGuard()
        let beforeFeeders = guardObj.pairedFeeders
        let beforeActive = guardObj.activeFeederId
        let beforeIP = guardObj.lastBenchCameraIP
        defer {
            guardObj.pairedFeeders = beforeFeeders
            guardObj.activeFeederId = beforeActive
            guardObj.lastBenchCameraIP = beforeIP
        }

        let discovered = DiscoveredFeederOnLAN(
            id: "lan-feeder-4480-test-192.168.86.153",
            name: "feeder-4480-test",
            host: "192.168.86.153",
            port: 80,
            deviceId: "feeder-4480-test",
            apiUrl: "https://avianlens-prod.onrender.com",
            fwVersion: "1.0.0",
            supportsLiveFeed: true
        )
        try guardObj.connectDiscoveredFeeder(discovered, apiKey: "bench-secret-key")
        XCTAssertEqual(guardObj.lastBenchCameraIP, "192.168.86.153")
        let paired = guardObj.pairedFeeders.first(where: { $0.deviceId == "feeder-4480-test" })
        XCTAssertNotNil(paired)
        XCTAssertEqual(paired?.hubURL, "https://avianlens-prod.onrender.com")
        XCTAssertEqual(paired?.lastVerifiedLocalIP, "192.168.86.153")
        if let paired {
            guardObj.removePairedFeeder(paired)
        }
    }

    func testLocalFeederInfoResponseDecodingAndLiveStreamModes() throws {
        let json = """
        {
            "device_id": "feeder-4480",
            "fw_version": "1.0.0",
            "ip": "192.168.86.153",
            "rssi": -57,
            "api_url": "https://avianlens-prod.onrender.com",
            "live_feed": true,
            "snap_path": "/snap",
            "upload_path": "/upload"
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(LocalFeederInfoResponse.self, from: json)
        XCTAssertEqual(decoded.deviceId, "feeder-4480")
        XCTAssertEqual(decoded.fwVersion, "1.0.0")
        XCTAssertEqual(decoded.ip, "192.168.86.153")
        XCTAssertEqual(decoded.rssi, -57)
        XCTAssertEqual(decoded.apiUrl, "https://avianlens-prod.onrender.com")
        XCTAssertTrue(decoded.liveFeed)

        XCTAssertLessThan(
            LiveFeederPreviewSheet.StreamMode.liveVideo.frameDelayNs,
            LiveFeederPreviewSheet.StreamMode.eco.frameDelayNs
        )
    }

    // MARK: - 2c. v1.6.0 Home Live Feed & Favorite Camera Priority (T-023)

    func testPreferredLiveFeedSelectsFirstFavoritedElseFirstInList() {
        let f1 = PairedFeeder(
            deviceId: "feeder-front",
            displayName: "Front Porch",
            hubURL: "https://avianlens-prod.onrender.com",
            pairedAt: Date(),
            lastVerifiedLocalIP: "192.168.86.101",
            networkLabel: "Home Wi-Fi",
            isFavorite: false
        )
        let f2 = PairedFeeder(
            deviceId: "feeder-back",
            displayName: "Backyard Maple",
            hubURL: "https://avianlens-prod.onrender.com",
            pairedAt: Date(),
            lastVerifiedLocalIP: "192.168.86.102",
            networkLabel: "Home Wi-Fi",
            isFavorite: false
        )
        let f3 = PairedFeeder(
            deviceId: "feeder-deck",
            displayName: "Deck Rail",
            hubURL: "https://avianlens-prod.onrender.com",
            pairedAt: Date(),
            lastVerifiedLocalIP: "192.168.86.103",
            networkLabel: "Home Wi-Fi",
            isFavorite: false
        )

        // 1. No favorites -> picks FIRST feed in list (f1)
        let firstFallback = LocalNetworkGuard.resolvePreferredLiveFeed(
            paired: [f1, f2, f3],
            discovered: [],
            fallbackCameraIP: ""
        )
        XCTAssertEqual(firstFallback?.deviceId, "feeder-front")
        XCTAssertEqual(firstFallback?.cameraHost, "192.168.86.101")
        XCTAssertEqual(firstFallback?.isFavorite, false)

        // 2. Second & third favorited -> picks FIRST FAVORITED feed (f2)
        var f2Fav = f2; f2Fav.isFavorite = true
        var f3Fav = f3; f3Fav.isFavorite = true
        let liveDiscovered = DiscoveredFeederOnLAN(
            id: "lan-feeder-back",
            name: "feeder-back",
            host: "192.168.86.153",
            port: 80,
            deviceId: "feeder-back",
            apiUrl: "https://avianlens-prod.onrender.com",
            fwVersion: "1.0.0",
            supportsLiveFeed: true
        )
        let favPick = LocalNetworkGuard.resolvePreferredLiveFeed(
            paired: [f1, f2Fav, f3Fav],
            discovered: [liveDiscovered],
            fallbackCameraIP: ""
        )
        XCTAssertEqual(favPick?.deviceId, "feeder-back")
        XCTAssertEqual(favPick?.cameraHost, "192.168.86.153") // prefers fresher mDNS IP
        XCTAssertEqual(favPick?.isFavorite, true)

        // 3. No paired feeders, but LAN discovery found feeders -> picks FIRST discovered feed
        let discoveredPick = LocalNetworkGuard.resolvePreferredLiveFeed(
            paired: [],
            discovered: [liveDiscovered],
            fallbackCameraIP: ""
        )
        XCTAssertEqual(discoveredPick?.deviceId, "feeder-back")
        XCTAssertEqual(discoveredPick?.cameraHost, "192.168.86.153")
        XCTAssertEqual(discoveredPick?.isDiscoveredOnly, true)

        // 4. Fresh install (nothing paired, nothing discovered, no IP) -> nil (zero cold-launch LAN probes)
        XCTAssertNil(LocalNetworkGuard.resolvePreferredLiveFeed(paired: [], discovered: [], fallbackCameraIP: ""))
    }

    func testPairedFeederBackwardCompatibleDecodingDefaultsFavoriteFalse() throws {
        // Legacy v1.5.3 persisted JSON without `isFavorite` must decode cleanly
        let legacyJSON = """
        {
            "deviceId": "feeder-4480",
            "displayName": "Backyard Feeder",
            "hubURL": "https://avianlens-prod.onrender.com",
            "pairedAt": 756000000,
            "lastVerifiedLocalIP": "192.168.86.153",
            "networkLabel": "AvianLens Cloud (HTTPS)"
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(PairedFeeder.self, from: legacyJSON)
        XCTAssertEqual(decoded.deviceId, "feeder-4480")
        XCTAssertFalse(decoded.isFavorite)
    }

    @MainActor
    func testToggleFavoriteFeederUpdatesPreferredLiveFeedAndSurvivesRepair() throws {
        let guardObj = LocalNetworkGuard()
        let beforeFeeders = guardObj.pairedFeeders
        let beforeActive = guardObj.activeFeederId
        let beforeIP = guardObj.lastBenchCameraIP
        defer {
            guardObj.pairedFeeders = beforeFeeders
            guardObj.activeFeederId = beforeActive
            guardObj.lastBenchCameraIP = beforeIP
        }

        guardObj.pairedFeeders = []
        guardObj.lastBenchCameraIP = ""
        try guardObj.pairFeeder(
            deviceId: "feeder-first-test",
            displayName: "First Feeder",
            hubURL: "https://avianlens-prod.onrender.com",
            apiKey: "k1"
        )
        try guardObj.pairFeeder(
            deviceId: "feeder-second-test",
            displayName: "Second Feeder",
            hubURL: "https://avianlens-prod.onrender.com",
            apiKey: "k2"
        )

        // Before favoriting, Home Screen opens to first in list
        XCTAssertEqual(guardObj.preferredLiveFeed?.deviceId, "feeder-first-test")

        // Favorite the second feeder -> Home Screen switches to it immediately
        let second = try XCTUnwrap(guardObj.pairedFeeders.first(where: { $0.deviceId == "feeder-second-test" }))
        guardObj.toggleFavoriteFeeder(second)
        XCTAssertEqual(guardObj.preferredLiveFeed?.deviceId, "feeder-second-test")
        XCTAssertEqual(guardObj.preferredLiveFeed?.isFavorite, true)

        // Re-pairing the second feeder preserves favorite status
        try guardObj.pairFeeder(
            deviceId: "feeder-second-test",
            displayName: "Second Feeder Updated",
            hubURL: "https://avianlens-prod.onrender.com",
            apiKey: "k2-rotated"
        )
        XCTAssertEqual(guardObj.preferredLiveFeed?.deviceId, "feeder-second-test")
        XCTAssertEqual(guardObj.preferredLiveFeed?.isFavorite, true)
    }

    func testBundleVersionIs160() {
        let appBundle = Bundle(for: FeatureFlagStore.self)
        XCTAssertEqual(appBundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String, "1.6.0")
        XCTAssertEqual(appBundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String, "1")
    }

    // MARK: - 2d. T-024 Clean HTTP Readouts, Network-First Priority & Dev/Prod Split

    func testFriendlyUploadReadoutDistillsRawHTTPAndJSON() {
        let rawOk = #"HTTP 200: {"status":"ok","species":"Northern Cardinal","confidence":0.94,"sighting_id":"abc123"}"#
        let okReadout = AvianLensAPI.formatFriendlyUploadReadout(rawOk)
        XCTAssertEqual(okReadout, "Northern Cardinal (94% match) — Added to your Feed.")
        XCTAssertFalse(okReadout.contains("HTTP 200"))
        XCTAssertFalse(okReadout.contains("{"))

        let rawSummary = #"HTTP 200: {"status":"rejected_non_bird","summary":"No bird confirmed — filtered out (human face detected)."}"#
        XCTAssertEqual(
            AvianLensAPI.formatFriendlyUploadReadout(rawSummary),
            "No bird confirmed — filtered out (human face detected)."
        )

        let rawLow = #"HTTP 200: {"status":"rejected_low_confidence","species":"Mourning Dove","confidence":0.71,"threshold":0.85}"#
        XCTAssertEqual(
            AvianLensAPI.formatFriendlyUploadReadout(rawLow),
            "Filtered out — top guess Mourning Dove (71%) is below the 85% gate."
        )

        XCTAssertEqual(AvianLensAPI.friendlyTriggerLabel("bird_perch"), "Feeder Perch")
        XCTAssertEqual(AvianLensAPI.friendlyTriggerLabel("manual_check"), "Live Check-In")
        XCTAssertEqual(AvianLensAPI.friendlyTriggerLabel("phone_camera"), "iPhone Photo")
    }

    func testPreferredLiveFeedPrioritizesNetworkCloudFeederOverLocalAndRestrictsRawIPToDev() {
        let localOnly = PairedFeeder(
            deviceId: "feeder-local-1",
            displayName: "Local Bench",
            hubURL: "http://192.168.86.10:8000",
            pairedAt: Date(),
            lastVerifiedLocalIP: "192.168.86.10",
            networkLabel: "Home Wi-Fi",
            isFavorite: false
        )
        let cloudConnected = PairedFeeder(
            deviceId: "feeder-4480",
            displayName: "Backyard Feeder",
            hubURL: "https://avianlens-prod.onrender.com",
            pairedAt: Date(),
            lastVerifiedLocalIP: "192.168.86.153",
            networkLabel: "AvianLens Cloud (HTTPS)",
            isFavorite: false
        )

        // Even though localOnly is first in the array, network/cloud feeder is prioritized
        let picked = LocalNetworkGuard.resolvePreferredLiveFeed(
            paired: [localOnly, cloudConnected],
            discovered: [],
            fallbackCameraIP: "",
            isDevBuild: false
        )
        XCTAssertEqual(picked?.deviceId, "feeder-4480")

        // Raw local IP fallback without paired/discovered feeder is hidden in Prod, allowed in Dev
        XCTAssertNil(LocalNetworkGuard.resolvePreferredLiveFeed(
            paired: [],
            discovered: [],
            fallbackCameraIP: "192.168.86.153",
            isDevBuild: false
        ))
        let devFallback = LocalNetworkGuard.resolvePreferredLiveFeed(
            paired: [],
            discovered: [],
            fallbackCameraIP: "192.168.86.153",
            isDevBuild: true
        )
        XCTAssertEqual(devFallback?.cameraHost, "192.168.86.153")
        XCTAssertEqual(devFallback?.displayName, "Local Dev Camera")
    }

    func testAppEnvironmentProdVsDevSeparation() {
        #if DEV_APP
        XCTAssertTrue(AppEnvironment.isDevApp)
        XCTAssertEqual(AppEnvironment.defaultCloudURL, "https://avianlens-dev.onrender.com")
        #else
        XCTAssertFalse(AppEnvironment.isDevApp)
        XCTAssertEqual(AppEnvironment.defaultCloudURL, "https://avianlens-prod.onrender.com")
        #endif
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
        #if DEV_APP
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
