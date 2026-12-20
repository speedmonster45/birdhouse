#include <cassert>
#include <iostream>
#include <string>

#include "../include/avianlens_logic.h"

using namespace avianlens;

int main() {
    // 1. URL normalization & validation
    assert(normalizeApiUrl("  https://avianlens-prod.onrender.com///  ") == "https://avianlens-prod.onrender.com");
    assert(normalizeApiUrl("Https://avianlens-prod.onrender.com/") == "https://avianlens-prod.onrender.com");
    assert(normalizeApiUrl("HTTP://192.168.1.50:8000/") == "http://192.168.1.50:8000");
    assert(isValidHttpUrl("https://avianlens-prod.onrender.com"));
    assert(isValidHttpUrl("Https://avianlens-prod.onrender.com"));
    assert(isValidHttpUrl("HTTP://192.168.1.50:8000"));
    assert(!isValidHttpUrl(""));
    assert(!isValidHttpUrl("ftp://example.com"));
    assert(!isValidHttpUrl("https://"));
    assert(!isValidHttpUrl("http:///path"));

    // 2. Origin extraction & comparison (prevents X-Api-Key leak on cross-origin OTA)
    assert(extractUrlOrigin("https://AvianLens-Prod.OnRender.com:443/api/v1/ota/fw.bin") ==
           "https://avianlens-prod.onrender.com");
    assert(extractUrlOrigin("http://192.168.1.50:80/api/v1/ingest") == "http://192.168.1.50");
    assert(extractUrlOrigin("http://192.168.1.50:8000/api/v1/ingest") == "http://192.168.1.50:8000");
    assert(urlsShareOrigin("https://avianlens-prod.onrender.com/api/v1/ota/fw.bin",
                           "https://avianlens-prod.onrender.com"));
    assert(urlsShareOrigin("https://avianlens-prod.onrender.com:443/ota.bin",
                           "https://avianlens-prod.onrender.com"));
    assert(!urlsShareOrigin("https://objects.githubusercontent.com/fw.bin",
                            "https://avianlens-prod.onrender.com"));
    assert(!urlsShareOrigin("http://avianlens-prod.onrender.com/fw.bin",
                            "https://avianlens-prod.onrender.com"));
    assert(!urlsShareOrigin("http://192.168.1.50:9000/fw.bin",
                            "http://192.168.1.50:8000"));

    // 3. Relative OTA URL resolution
    assert(resolveRelativeUrl("https://avianlens-prod.onrender.com", "/api/v1/ota/firmware.bin") ==
           "https://avianlens-prod.onrender.com/api/v1/ota/firmware.bin");
    assert(resolveRelativeUrl("https://avianlens-prod.onrender.com/sub/path", "/api/v1/ota/fw.bin") ==
           "https://avianlens-prod.onrender.com/api/v1/ota/fw.bin");
    assert(resolveRelativeUrl("https://avianlens-prod.onrender.com", "ota/fw.bin") ==
           "https://avianlens-prod.onrender.com/ota/fw.bin");
    assert(resolveRelativeUrl("https://avianlens-prod.onrender.com", "https://cdn.example.com/fw.bin") ==
           "https://cdn.example.com/fw.bin");
    assert(resolveRelativeUrl("https://avianlens-prod.onrender.com", "//cdn.example.com/fw.bin") ==
           "https://cdn.example.com/fw.bin");
    assert(resolveRelativeUrl("https://avianlens-prod.onrender.com", "") == "");

    // 4. Real RTC cooldown math
    assert(!isCooldownActive(10, 0, false, 30));   // Never uploaded yet
    assert(isCooldownActive(100, 80, true, 30));   // 20s elapsed < 30s -> active
    assert(!isCooldownActive(110, 80, true, 30));  // 30s elapsed == 30s -> expired
    assert(!isCooldownActive(150, 80, true, 30));  // 70s elapsed > 30s -> expired
    assert(!isCooldownActive(50, 80, true, 30));   // Clock rolled back -> fail open
    assert(!isCooldownActive(100, 100, true, 0));  // Cooldown disabled -> inactive

    // 5. Upward Wi-Fi outage backoff (never shrinks 1800s!)
    assert(computeWifiBackoffSleepSec(0, 1800, 7200) == 1800);
    assert(computeWifiBackoffSleepSec(1, 1800, 7200) == 1800);
    assert(computeWifiBackoffSleepSec(2, 1800, 7200) == 3600);
    assert(computeWifiBackoffSleepSec(3, 1800, 7200) == 7200);
    assert(computeWifiBackoffSleepSec(4, 1800, 7200) == 7200);
    assert(computeWifiBackoffSleepSec(99, 1800, 7200) == 7200);
    assert(computeWifiBackoffSleepSec(1, 300, 7200) == 300);
    assert(computeWifiBackoffSleepSec(2, 300, 7200) == 600);
    assert(computeWifiBackoffSleepSec(3, 300, 7200) == 1200);

    // 6. Low-battery protection gate
    assert(!shouldEnterLowBatteryMode(0, 1000, 3400));     // Unpopulated divider
    assert(!shouldEnterLowBatteryMode(950, 1000, 3400));   // Floating/below 1V
    assert(shouldEnterLowBatteryMode(3250, 1000, 3400));   // Discharged LiPo -> protect!
    assert(shouldEnterLowBatteryMode(3399, 1000, 3400));   // Just below cutoff
    assert(!shouldEnterLowBatteryMode(3400, 1000, 3400));  // At cutoff -> OK
    assert(!shouldEnterLowBatteryMode(4120, 1000, 3400));  // Healthy LiPo

    // 7. ToF valid-sample median
    int s0[] = {};
    assert(selectMedianValidSample(s0, 0) == -1);
    int s1[] = {215};
    assert(selectMedianValidSample(s1, 1) == 215);
    int s2[] = {200, 240};
    assert(selectMedianValidSample(s2, 2) == 220);
    int s3[] = {8190, 210, 225};
    assert(selectMedianValidSample(s3, 3) == 225);

    // 8. Constant-time SHA-256 hex check
    std::string h1 = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";
    std::string h2 = "0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF";
    std::string h3 = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdee";
    assert(constantTimeHexEquals(h1, h2));
    assert(!constantTimeHexEquals(h1, h3));
    assert(!constantTimeHexEquals("short", h1));

    // 9. BLE 2.4 GHz Wi-Fi scan deduplication, sorting, JSON escaping & byte-budget truncation
    {
        std::vector<WifiScanEntry> raw = {
            {"", -40},
            {"505WiFi", -68},
            {"Neighbor", -52},
            {"505WiFi", -47},  // stronger mesh node should win
            {"Bob\"s\\Net", -60},
        };
        auto dedup = deduplicateAndSortWifiScans(raw, 10);
        assert(dedup.size() == 3);
        assert(dedup[0].ssid == "505WiFi" && dedup[0].rssi == -47);
        assert(dedup[1].ssid == "Neighbor" && dedup[1].rssi == -52);
        assert(dedup[2].ssid == "Bob\"s\\Net" && dedup[2].rssi == -60);

        std::string json = buildBleScanJson(raw, 460, 10);
        assert(json == "[{\"s\":\"505WiFi\",\"r\":-47},{\"s\":\"Neighbor\",\"r\":-52},{\"s\":\"Bob\\\"s\\\\Net\",\"r\":-60}]");

        // Tight byte budget cleanly truncates without breaking JSON brackets
        std::string tiny = buildBleScanJson(raw, 35, 10);
        assert(tiny == "[{\"s\":\"505WiFi\",\"r\":-47}]");
        assert(buildBleScanJson({}, 460, 10) == "[]");
    }

    std::cout << "ALL FIRMWARE LOGIC UNIT TESTS PASSED!" << std::endl;
    return 0;
}
