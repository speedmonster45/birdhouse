#pragma once

// ============================================================================
// FIRMWARE IDENTITY & BLE / SOFTAP PROVISIONING CONSTANTS
// ============================================================================
#define FW_VERSION             "1.0.0"
#define BLE_DEVICE_PREFIX      "AvianLens-"
#define BLE_SERVICE_UUID       "7a9c1000-4b2e-4f8a-9c31-1e2d3f4a5b60"
#define BLE_CHAR_CONFIG_UUID   "7a9c1001-4b2e-4f8a-9c31-1e2d3f4a5b60" // Write JSON
#define BLE_CHAR_STATUS_UUID   "7a9c1002-4b2e-4f8a-9c31-1e2d3f4a5b60" // Read/Notify
#define BLE_POP_PIN            "BIRD-2026"

// Provisioning timing
#define REED_PROVISION_HOLD_MS 3000UL    // Hold magnet >= 3s to enter BLE pairing
#define REED_FACTORY_RESET_MS  10000UL   // Hold magnet >= 10s to wipe NVS
#define BLE_PROVISION_TIMEOUT  180000UL  // 3 min BLE window -> SoftAP fallback
#define SOFTAP_TIMEOUT         180000UL  // 3 min SoftAP window -> Deep Sleep

// ============================================================================
// SENSOR GATING, POWER & COOLDOWN TUNING
// ============================================================================
#ifndef USE_VL53L1X
#define USE_VL53L1X            1         // 1 = VL53L1X (4x4 ROI), 0 = legacy VL53L0X
#endif

#define MIN_PERCH_MM           120       // Reject rain drops / bugs right on lens glass
#define MAX_PERCH_MM           320       // Reject swaying branches / background > 32 cm
#define MIN_DAYLIGHT_JPEG_LEN  6500      // Pitch-black night XGA JPEGs compress < 5 KB
#define DEFAULT_COOLDOWN_SEC   30        // Hardware minimum interval between bird uploads
#define HEARTBEAT_SLEEP_SEC    1800      // 30-min timed wake for telemetry + remote snapshot + OTA
#define WIFI_CONNECT_TIMEOUT   10000UL   // 10s max wait per attempt
#define MAX_WIFI_RETRIES       3         // Backoff before sleeping during router outage
