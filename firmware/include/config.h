#pragma once

// ============================================================================
// FIRMWARE IDENTITY & BLE / SOFTAP PROVISIONING CONSTANTS
// ============================================================================
#ifndef FW_VERSION
#define FW_VERSION             "1.1.1"
#endif
#define BLE_DEVICE_PREFIX      "AvianLens-"
#define BLE_SERVICE_UUID       "7a9c1000-4b2e-4f8a-9c31-1e2d3f4a5b60"
#define BLE_CHAR_CONFIG_UUID   "7a9c1001-4b2e-4f8a-9c31-1e2d3f4a5b60" // Write JSON
#define BLE_CHAR_STATUS_UUID   "7a9c1002-4b2e-4f8a-9c31-1e2d3f4a5b60" // Read/Notify
#define BLE_CHAR_SCAN_UUID     "7a9c1003-4b2e-4f8a-9c31-1e2d3f4a5b60" // Read JSON 2.4 GHz scan list
#define BLE_POP_PIN            "BIRD-2026"

// ============================================================================
// RUNTIME POWER & ENVIRONMENT FLAGS
// Dev/Bench builds default to Always-On Live mode targeting Render Dev.
// Prod builds (-DDEEP_SLEEP_ENABLED=1) automatically enable Solar Hybrid Sleep.
// ============================================================================
#ifndef DEEP_SLEEP_ENABLED
#define DEEP_SLEEP_ENABLED     0         // 0 = Always-On Live (Dev/Bench), 1 = Prod Solar Hybrid Sleep
#endif
#ifndef DEFAULT_API_URL
#if DEEP_SLEEP_ENABLED
#define DEFAULT_API_URL        "https://avianlens-prod.onrender.com"
#else
#define DEFAULT_API_URL        "https://avianlens-dev.onrender.com"
#endif
#endif

// Variant tag reported in X-Fw-Version / heartbeat so Dev feeders ONLY pull Dev OTA
// binaries and Prod solar feeders ONLY pull Prod OTA binaries.
#if !USE_VL53L1X
#define FW_VARIANT             "vl53l0x"
#elif DEEP_SLEEP_ENABLED
#define FW_VARIANT             "prod"
#else
#define FW_VARIANT             "dev"
#endif
#define FW_VERSION_FULL        FW_VERSION "-" FW_VARIANT

// Provisioning timing (Magnet on D1 = Wi-Fi Reset & Re-Pair ONLY)
#define REED_PROVISION_HOLD_MS 3000UL    // Hold magnet >= 3s to reset Wi-Fi & enter BLE/SoftAP pairing
#define REED_FACTORY_RESET_MS  3000UL    // Alias: holding magnet >= 3s wipes Wi-Fi & starts fresh pairing
#define BLE_PROVISION_TIMEOUT  180000UL  // 3 min BLE window -> Deep Sleep (when DEEP_SLEEP_ENABLED=1)
#define SOFTAP_TIMEOUT         180000UL  // 3 min SoftAP window -> Deep Sleep
#define PROVISION_FLUSH_MS     1200UL    // Pump BLE/SoftAP >= 1200 ms before teardown

// Live camera & telemetry intervals
#define LIVE_VIEW_WINDOW_MS    180000UL  // Prod: 3 min live camera window on boot (auto-extends on /snap)
#define LIVE_HEARTBEAT_MS      300000UL  // Always-On: heartbeat every 5 min
#define LIVE_OLED_REFRESH_MS   500UL     // Live OLED dashboard refresh cadence
#define LIVE_WIFI_RETRY_MS     15000UL   // Always-On: retry Wi-Fi every 15s if disconnected

// ============================================================================
// WIRED USB TRAFFIC OVER XIAO HEADER PINS (D6/GPIO43 TX & D7/GPIO44 RX)
// ============================================================================
#define USB_PIN_BAUD           115200
#ifndef USB_ROUTE_VIA_PINS
#define USB_ROUTE_VIA_PINS     1         // 1 = Route USB serial traffic via UART0 on D6/D7
#endif
#define BOOT_SERIAL_WINDOW_MS  350UL     // Brief boot check window for PING/PROV/SNAP_USB

// ============================================================================
// SENSOR GATING, POWER, WATCHDOG & COOLDOWN TUNING
// ============================================================================
#ifndef USE_VL53L1X
#define USE_VL53L1X            1         // 1 = VL53L1X (4x4 ROI), 0 = legacy VL53L0X
#endif

#define MIN_PERCH_MM           120       // Reject rain drops / bugs right on lens glass
#define MAX_PERCH_MM           320       // Reject swaying branches / background > 32 cm
#define MIN_DAYLIGHT_JPEG_LEN  6500      // Pitch-black night XGA JPEGs compress < 5 KB
#define DEFAULT_COOLDOWN_SEC   30        // Hardware minimum interval between bird uploads
#define HEARTBEAT_SLEEP_SEC    1800      // 30-min timed wake for telemetry + remote snapshot + OTA
#define MAX_BACKOFF_SLEEP_SEC  7200      // 2-hour max backoff during extended Wi-Fi outage
#define WIFI_CONNECT_TIMEOUT   10000UL   // 10s max wait per attempt
#define MAX_WIFI_RETRIES       3         // Backoff before sleeping during router outage
#define SENSOR_PWR_SETTLE_MS   25        // TPS22860 + VL53L1X + VBAT ADC stabilization delay
#define WDT_TIMEOUT_SEC        65        // Task Watchdog Timer panic timeout (allows Render cold-start retry)
#define HTTP_CLOUD_TIMEOUT_MS  20000     // 20s per HTTPS attempt (+ 1 cold-start wake retry)
#define LOW_VBAT_VALID_MIN_MV  1000      // Ignore unpopulated/floating ADC readings <= 1.0 V
#define LOW_VBAT_CUTOFF_MV     3400      // Skip camera/Wi-Fi/OTA below 3.40 V to protect LiPo
#define LOW_VBAT_SLEEP_SEC     3600      // 1-hour deep sleep during low-battery protection
#define PIR_SETTLE_WAIT_MS     3500UL    // Max wait for AM312 PIR to drop LOW before EXT1
#define PIR_STILL_HIGH_SLEEP_S 5         // Short timer sleep without EXT1 if PIR stays HIGH
