#include <Arduino.h>
#include <Wire.h>
#include <WiFi.h>
#include <WebServer.h>
#include <DNSServer.h>
#include <HTTPClient.h>
#include <Update.h>
#include <Preferences.h>
#include <ArduinoJson.h>
#include <NimBLEDevice.h>
#include <esp_camera.h>
#include <esp_sleep.h>
#include <esp_ota_ops.h>
#include <driver/gpio.h>

#include "pins.h"
#include "config.h"

#if USE_VL53L1X
#include <VL53L1X.h>
#else
#include <VL53L0X.h>
#endif

// ============================================================================
// RTC-PERSISTENT STATE (SURVIVES DEEP SLEEP)
// ============================================================================
RTC_DATA_ATTR uint32_t rtcBootCount        = 0;
RTC_DATA_ATTR uint32_t rtcWifiFailCount    = 0;
RTC_DATA_ATTR uint32_t rtcCooldownSec      = DEFAULT_COOLDOWN_SEC;
RTC_DATA_ATTR uint64_t rtcLastUploadEpoch  = 0; // Approx monotonic seconds via sleep accounting
RTC_DATA_ATTR uint64_t rtcApproxClockSec   = 0;
RTC_DATA_ATTR bool     rtcHasWifiCache     = false;
RTC_DATA_ATTR uint8_t  rtcCachedBssid[6]   = {0};
RTC_DATA_ATTR int32_t  rtcCachedChannel    = 0;

Preferences prefs;
#if USE_VL53L1X
VL53L1X tof;
#else
VL53L0X tof;
#endif

// Runtime NVS Configuration
String cfgSsid, cfgPass, cfgApiUrl, cfgApiKey, cfgDeviceId;

// BLE Provisioning state
static NimBLECharacteristic* pStatusChar = nullptr;
static volatile bool blePayloadReady = false;
static String bleConfigJson = "";

// ============================================================================
// HELPERS: DEVICE NAME, NVS CONFIG, SENSOR POWER RAIL, BATTERY
// ============================================================================
String getShortMacSuffix() {
    uint64_t mac = ESP.getEfuseMac();
    char buf[8];
    snprintf(buf, sizeof(buf), "%04X", (uint16_t)(mac >> 32));
    return String(buf);
}

void setSensorPower(bool on) {
    gpio_hold_dis(PIN_SENS_PWR_EN);
    pinMode(PIN_SENS_PWR_EN, OUTPUT);
    digitalWrite(PIN_SENS_PWR_EN, on ? HIGH : LOW);
    if (on) {
        delay(18); // Allow TPS22860 + VL53L1X boot stabilization
    }
}

bool loadConfig() {
    prefs.begin("feeder", true);
    cfgSsid     = prefs.getString("ssid", "");
    cfgPass     = prefs.getString("pass", "");
    cfgApiUrl   = prefs.getString("api_url", "");
    cfgApiKey   = prefs.getString("api_key", "dev-feeder-key");
    cfgDeviceId = prefs.getString("dev_id", "feeder-" + getShortMacSuffix());
    prefs.end();
    return cfgSsid.length() > 0 && cfgApiUrl.length() > 0;
}

void saveConfig(const String& ssid, const String& pass,
                const String& apiUrl, const String& apiKey, const String& devId) {
    prefs.begin("feeder", false);
    prefs.putString("ssid", ssid);
    prefs.putString("pass", pass);
    prefs.putString("api_url", apiUrl);
    prefs.putString("api_key", apiKey);
    prefs.putString("dev_id", devId);
    prefs.end();
    rtcHasWifiCache = false;
}

void factoryResetNvs() {
    Serial.println("[RESET] Wiping NVS credentials...");
    prefs.begin("feeder", false);
    prefs.clear();
    prefs.end();
    rtcHasWifiCache = false;
    rtcWifiFailCount = 0;
}

int readBatteryMillivolts() {
    // Assumes sensor power rail (and switched VBAT divider) is ON
    analogReadResolution(12);
    analogSetPinAttenuation(PIN_VBAT_ADC, ADC_11db);
    uint32_t sum = 0;
    for (int i = 0; i < 8; i++) {
        sum += analogReadMilliVolts(PIN_VBAT_ADC);
        delay(2);
    }
    return (int)((sum / 8) * 2); // 100k / 100k 2:1 divider
}

// ============================================================================
// DEEP SLEEP WITH CAMERA SCCB STANDBY + LOAD SWITCH HOLD + DUAL WAKE
// ============================================================================
void goToDeepSleep(uint32_t sleepSec) {
    // 1. Cut external sensor rail (VL53L1X + I2C pull-ups + VBAT divider = 0 nA)
    Wire.end();
    pinMode(PIN_I2C_SDA, INPUT);
    pinMode(PIN_I2C_SCL, INPUT);
    setSensorPower(false);
    gpio_hold_en(PIN_SENS_PWR_EN);
    gpio_deep_sleep_hold_en();

    // 2. Shut down radios cleanly
    WiFi.disconnect(true, false);
    WiFi.mode(WIFI_OFF);

    // 3. Account approximate monotonic clock for hardware cooldown across wakes
    rtcApproxClockSec += (millis() / 1000UL) + sleepSec;

    // 4. Arm DUAL hardware wakeups:
    //    - EXT0: Magnetic Reed Switch pulled LOW (wakes anytime for BLE pairing!)
    //    - EXT1: AM312 PIR rising HIGH (bird motion)
    //    - TIMER: Periodic heartbeat / remote snapshot / OTA poll
    esp_sleep_enable_ext0_wakeup(PIN_REED_PAIR, 0);
    esp_sleep_enable_ext1_wakeup(1ULL << PIN_PIR_WAKE, ESP_EXT1_WAKEUP_ANY_HIGH);
    esp_sleep_enable_timer_wakeup((uint64_t)sleepSec * 1000000ULL);

    Serial.printf("[SLEEP] Deep sleep for %u s (boot #%u)\n", sleepSec, rtcBootCount);
    Serial.flush();
    esp_deep_sleep_start();
}

// ============================================================================
// CONCURRENT BLE + SOFTAP CAPTIVE PORTAL PROVISIONING (ZERO-XCODE FRIENDLY!)
// ============================================================================
// Runs BOTH NimBLE GATT (for Web Bluetooth / native app) AND SoftAP Captive
// Portal ("AvianLens-Setup-XXXX" @ http://192.168.4.1 for iPhone Safari) at
// the exact same time so no 3-minute timeout wait is ever required.
void notifyBleStatus(const String& status) {
    Serial.println("[BLE] Status -> " + status);
    if (pStatusChar) {
        pStatusChar->setValue(status.c_str());
        pStatusChar->notify();
    }
}

class ConfigCallbacks : public NimBLECharacteristicCallbacks {
    void onWrite(NimBLECharacteristic* pChar) override {
        std::string val = pChar->getValue();
        if (!val.empty()) {
            bleConfigJson = String(val.c_str());
            blePayloadReady = true;
        }
    }
};

bool initCamera();

void runBleProvisioningMode() {
    String suffix  = getShortMacSuffix();
    String bleName = String(BLE_DEVICE_PREFIX) + suffix;
    String apSsid  = String("AvianLens-Setup-") + suffix;
    Serial.println("[SETUP] Starting Dual Provisioning -> BLE: " + bleName + " | SoftAP: " + apSsid);

    // 0. Diagnostic 2.4 GHz Wi-Fi scan (verifies u.FL antenna & shows visible 2.4 GHz SSIDs)
    WiFi.mode(WIFI_STA);
    WiFi.disconnect(true);
    delay(100);
    int nNets = WiFi.scanNetworks();
    Serial.printf("[WIFI SCAN] Found %d visible 2.4 GHz networks:\n", nNets);
    for (int i = 0; i < min(nNets, 8); i++) {
        Serial.printf("  - \"%s\" (RSSI %d dBm, ch %d)\n",
                      WiFi.SSID(i).c_str(), WiFi.RSSI(i), WiFi.channel(i));
    }
    if (nNets <= 0) {
        Serial.println("[WIFI SCAN] WARNING: 0 networks seen! Check that the u.FL Wi-Fi antenna is snapped onto the XIAO S3!");
    }

    // 1. Start SoftAP Captive Portal immediately (explicit 192.168.4.1 + iOS 302 redirect)
    WiFi.mode(WIFI_AP_STA);
    IPAddress apIP(192, 168, 4, 1);
    WiFi.softAPConfig(apIP, apIP, IPAddress(255, 255, 255, 0));
    WiFi.softAP(apSsid.c_str(), BLE_POP_PIN);
    delay(250);
    Serial.println("[SETUP] SoftAP IP: " + WiFi.softAPIP().toString());

    DNSServer dns;
    dns.setErrorReplyCode(DNSReplyCode::NoError);
    dns.start(53, "*", apIP);

    WebServer server(80);
    bool provisioned = false;

    const char* htmlForm =
        "<!doctype html><html><head><meta name='viewport' content='width=device-width,initial-scale=1'>"
        "<title>AvianLens Setup</title><style>body{font-family:-apple-system,sans-serif;max-width:420px;margin:24px auto;padding:14px;background:#F5F5F0}"
        ".card{background:#fff;padding:18px;border-radius:12px}input,button{width:100%;padding:11px;margin:8px 0;box-sizing:border-box;border-radius:8px;border:1px solid #ccc}"
        "button{background:#D95D39;color:#fff;border:0;font-weight:700;font-size:15px}</style></head>"
        "<body><div class='card'><h2>AvianLens S3 Wi-Fi Setup</h2><form method='POST' action='/save'>"
        "<input name='ssid' placeholder='Home 2.4 GHz Wi-Fi SSID' required>"
        "<input name='pass' type='password' placeholder='Wi-Fi Password'>"
        "<input name='api_url' value='http://192.168.86.134:8000' placeholder='Backend URL' required>"
        "<input name='api_key' placeholder='API Key' value='dev-feeder-key'>"
        "<input name='device_id' placeholder='Feeder ID' value='feeder-01'>"
        "<button type='submit'>Save & Connect Feeder</button></form></div></body></html>";

    server.on("/", HTTP_GET, [&]() { server.send(200, "text/html", htmlForm); });
    // Trigger automatic iOS / Android Captive Portal popup sheet!
    server.on("/hotspot-detect.html", HTTP_GET, [&]() {
        server.sendHeader("Location", "http://192.168.4.1/", true);
        server.send(302, "text/plain", "");
    });
    server.on("/generate_204", HTTP_GET, [&]() {
        server.sendHeader("Location", "http://192.168.4.1/", true);
        server.send(302, "text/plain", "");
    });
    server.onNotFound([&]() {
        server.sendHeader("Location", "http://192.168.4.1/", true);
        server.send(302, "text/plain", "");
    });
    server.on("/save", HTTP_POST, [&]() {
        String ssid   = server.arg("ssid");
        String pass   = server.arg("pass");
        String apiUrl = server.arg("api_url");
        String apiKey = server.arg("api_key");
        String devId  = server.arg("device_id");
        apiUrl.trim();
        if (apiUrl.endsWith("/")) apiUrl.remove(apiUrl.length() - 1);

        WiFi.begin(ssid.c_str(), pass.c_str());
        unsigned long t0 = millis();
        while (WiFi.status() != WL_CONNECTED && millis() - t0 < 12000UL) {
            delay(200);
        }
        if (WiFi.status() == WL_CONNECTED) {
            saveConfig(ssid, pass, apiUrl, apiKey, devId);
            server.send(200, "text/html", "<h3>Connected! IP: " + WiFi.localIP().toString() + "</h3><p>Feeder rebooting into bird-watch mode...</p>");
            provisioned = true;
        } else {
            server.send(400, "text/html", "<h3>Wi-Fi failed. Verify 2.4 GHz SSID/password and retry.</h3>");
        }
    });
    server.begin();

    // 2. Start NimBLE GATT concurrently (works with Chrome Web Bluetooth / EAS app)
    NimBLEDevice::init(bleName.c_str());
    NimBLEDevice::setMTU(256);

    NimBLEServer* pServer = NimBLEDevice::createServer();
    NimBLEService* pService = pServer->createService(BLE_SERVICE_UUID);

    NimBLECharacteristic* pConfigChar = pService->createCharacteristic(
        BLE_CHAR_CONFIG_UUID,
        NIMBLE_PROPERTY::WRITE | NIMBLE_PROPERTY::WRITE_NR
    );
    pConfigChar->setCallbacks(new ConfigCallbacks());

    pStatusChar = pService->createCharacteristic(
        BLE_CHAR_STATUS_UUID,
        NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::NOTIFY
    );
    pStatusChar->setValue("WAITING");

    pService->start();
    NimBLEAdvertising* pAdv = NimBLEDevice::getAdvertising();
    pAdv->addServiceUUID(BLE_SERVICE_UUID);
    pAdv->setScanResponse(true);
    pAdv->start();

    unsigned long startMs = millis();
#ifdef BENCH_CAM_ONLY
    const unsigned long provTimeoutMs = 1800000UL; // Stay awake 30 min in bench/demo setup mode
#else
    const unsigned long provTimeoutMs = BLE_PROVISION_TIMEOUT;
#endif
    while (!provisioned && millis() - startMs < provTimeoutMs) {
        dns.processNextRequest();
        server.handleClient();

        // Also accept direct USB Serial commands:
        //   "PROV:{...}" -> provision Wi-Fi over USB-C
        //   "SNAP_USB"   -> capture live XGA JPEG & stream over USB-C (works with NO Wi-Fi antenna!)
        if (Serial.available()) {
            String line = Serial.readStringUntil('\n');
            line.trim();
            if (line.startsWith("PROV:")) {
                bleConfigJson = line.substring(5);
                blePayloadReady = true;
            } else if (line == "SNAP_USB") {
                static bool usbCamReady = false;
                if (!usbCamReady) {
                    usbCamReady = initCamera();
                    if (usbCamReady) {
                        for (int i = 0; i < 3; i++) {
                            camera_fb_t* w = esp_camera_fb_get();
                            if (w) esp_camera_fb_return(w);
                            delay(80);
                        }
                    }
                }
                if (!usbCamReady) {
                    Serial.println("<<JPG_ERR:CAM_INIT_FAILED>>");
                } else {
                    camera_fb_t* fb = esp_camera_fb_get();
                    if (!fb) {
                        Serial.println("<<JPG_ERR:CAPTURE_FAILED>>");
                    } else {
                        Serial.printf("<<JPG_START:%u>>", (unsigned)fb->len);
                        Serial.write(fb->buf, fb->len);
                        Serial.println("<<JPG_END>>");
                        Serial.flush();
                        esp_camera_fb_return(fb);
                    }
                }
            }
        }

        if (blePayloadReady) {
            blePayloadReady = false;
            JsonDocument doc;
            if (deserializeJson(doc, bleConfigJson)) {
                notifyBleStatus("JSON_ERR");
                continue;
            }

            String pop    = doc["pop"] | "";
            String ssid   = doc["ssid"] | "";
            String pass   = doc["pass"] | "";
            String apiUrl = doc["api_url"] | "http://192.168.86.134:8000";
            String apiKey = doc["api_key"] | "dev-feeder-key";
            String defaultDevId = String("feeder-") + suffix;
            String devId  = doc["device_id"].is<const char*>() ? doc["device_id"].as<String>() : defaultDevId;
            apiUrl.trim();
            if (apiUrl.endsWith("/")) apiUrl.remove(apiUrl.length() - 1);

            if (pop != BLE_POP_PIN) {
                notifyBleStatus("AUTH_FAIL");
                continue;
            }

            notifyBleStatus("CONNECTING");
            Serial.printf("[SETUP] Joining 2.4 GHz Wi-Fi \"%s\"...\n", ssid.c_str());
            WiFi.softAPdisconnect(true);
            WiFi.mode(WIFI_STA);
            delay(150);
            WiFi.begin(ssid.c_str(), pass.c_str());
            unsigned long t0 = millis();
            while (WiFi.status() != WL_CONNECTED && millis() - t0 < 15000UL) {
                delay(250);
            }

            if (WiFi.status() == WL_CONNECTED) {
                saveConfig(ssid, pass, apiUrl, apiKey, devId);
                notifyBleStatus("CONNECTED:" + WiFi.localIP().toString());
                Serial.println("[SETUP] CONNECTED! IP = " + WiFi.localIP().toString());
                provisioned = true;
            } else {
                Serial.printf("[SETUP] WIFI_FAIL (status=%d). Re-enabling SoftAP...\n", (int)WiFi.status());
                notifyBleStatus("WIFI_FAIL");
                WiFi.mode(WIFI_AP_STA);
                WiFi.softAPConfig(apIP, apIP, IPAddress(255, 255, 255, 0));
                WiFi.softAP(apSsid.c_str(), BLE_POP_PIN);
            }
        }
        delay(10);
    }

    server.stop();
    dns.stop();
    NimBLEDevice::deinit(true);
    if (provisioned) {
        delay(1200);
        ESP.restart();
    }
    goToDeepSleep(HEARTBEAT_SLEEP_SEC);
}

// ============================================================================
// TIME-OF-FLIGHT PERCH GATE (VL53L1X 4x4 ROI / VL53L0X FALLBACK)
// ============================================================================
int measurePerchDistanceMm() {
    Wire.begin(PIN_I2C_SDA, PIN_I2C_SCL);
    Wire.setClock(400000);
    tof.setTimeout(300);

    if (!tof.init()) {
        Serial.println("[TOF] Init failed!");
        return -1;
    }

#if USE_VL53L1X
    // Narrow 4x4 SPAD ROI strictly focused on perch centerline (sunlight-resistant Short mode)
    tof.setDistanceMode(VL53L1X::Short);
    tof.setROISize(4, 4);
    tof.setROICenter(199);
    tof.setMeasurementTimingBudget(33000);
    int r[3];
    for (int i = 0; i < 3; i++) {
        r[i] = tof.readSingle(true);
        delay(10);
    }
#else
    tof.setMeasurementTimingBudget(33000);
    int r[3];
    for (int i = 0; i < 3; i++) {
        r[i] = tof.readRangeSingleMillimeters();
        delay(15);
    }
#endif

    // Median-of-3 rejects transient raindrop/wing reflections
    if (r[0] > r[1]) std::swap(r[0], r[1]);
    if (r[1] > r[2]) std::swap(r[1], r[2]);
    if (r[0] > r[1]) std::swap(r[0], r[1]);
    return r[1];
}

// ============================================================================
// CAMERA INIT + SCCB SOFTWARE STANDBY (SOLVES SENSE BOARD SLEEP LEAK!)
// ============================================================================
bool initCamera() {
    camera_config_t config = {};
    config.ledc_channel = LEDC_CHANNEL_0;
    config.ledc_timer   = LEDC_TIMER_0;
    config.pin_d0       = Y2_GPIO_NUM;
    config.pin_d1       = Y3_GPIO_NUM;
    config.pin_d2       = Y4_GPIO_NUM;
    config.pin_d3       = Y5_GPIO_NUM;
    config.pin_d4       = Y6_GPIO_NUM;
    config.pin_d5       = Y7_GPIO_NUM;
    config.pin_d6       = Y8_GPIO_NUM;
    config.pin_d7       = Y9_GPIO_NUM;
    config.pin_xclk     = XCLK_GPIO_NUM;
    config.pin_pclk     = PCLK_GPIO_NUM;
    config.pin_vsync    = VSYNC_GPIO_NUM;
    config.pin_href     = HREF_GPIO_NUM;
    config.pin_sccb_sda = SIOD_GPIO_NUM;
    config.pin_sccb_scl = SIOC_GPIO_NUM;
    config.pin_pwdn     = PWDN_GPIO_NUM;
    config.pin_reset    = RESET_GPIO_NUM;
    config.xclk_freq_hz = 20000000;
    config.pixel_format = PIXFORMAT_JPEG;
    config.frame_size   = FRAMESIZE_XGA; // 1024x768 crisp crop for SpeciesNet/AIY
    config.jpeg_quality = 10;
    config.fb_count     = 2;
    config.fb_location  = CAMERA_FB_IN_PSRAM;
    config.grab_mode    = CAMERA_GRAB_LATEST;

    if (esp_camera_init(&config) != ESP_OK) return false;

    sensor_t* s = esp_camera_sensor_get();
    if (s) {
        if (s->id.PID == OV3660_PID) {
            s->set_vflip(s, 1);
            s->set_brightness(s, 1);
        }
        s->set_awb_gain(s, 1);
        s->set_exposure_ctrl(s, 1);
    }
    return true;
}

void suspendCameraToStandby() {
    sensor_t* s = esp_camera_sensor_get();
    if (s) {
        if (s->id.PID == OV2640_PID) {
            // Bank 1 (sensor), Reg 0x09 bit 4 = hardware standby
            s->set_reg(s, 0xFF, 0xFF, 0x01);
            s->set_reg(s, 0x09, 0x10, 0x10);
        } else if (s->id.PID == OV3660_PID || s->id.PID == OV5640_PID) {
            // Reg 0x3008 bit 6 = software power-down
            s->set_reg(s, 0x3008, 0x40, 0x40);
        }
    }
    esp_camera_deinit();
}

// ============================================================================
// FAST WI-FI CONNECT (BSSID/CHANNEL CACHE) + EXPONENTIAL BACKOFF
// ============================================================================
bool connectWiFiFast() {
    WiFi.mode(WIFI_STA);
    WiFi.setSleep(false);

    for (int attempt = 0; attempt < MAX_WIFI_RETRIES; attempt++) {
        if (attempt == 0 && rtcHasWifiCache && rtcCachedChannel > 0) {
            WiFi.begin(cfgSsid.c_str(), cfgPass.c_str(), rtcCachedChannel, rtcCachedBssid, true);
        } else {
            WiFi.begin(cfgSsid.c_str(), cfgPass.c_str());
        }

        unsigned long t0 = millis();
        while (WiFi.status() != WL_CONNECTED && millis() - t0 < WIFI_CONNECT_TIMEOUT) {
            delay(100);
        }

        if (WiFi.status() == WL_CONNECTED) {
            rtcWifiFailCount = 0;
            rtcCachedChannel = WiFi.channel();
            memcpy(rtcCachedBssid, WiFi.BSSID(), 6);
            rtcHasWifiCache = true;
            return true;
        }
        WiFi.disconnect(true);
        rtcHasWifiCache = false;
        if (attempt < MAX_WIFI_RETRIES - 1) {
            delay(2000UL * (attempt + 1));
        }
    }

    rtcWifiFailCount++;
    return false;
}

// ============================================================================
// OTA FIRMWARE UPDATE + AUTOMATIC ROLLBACK VERIFICATION
// ============================================================================
void confirmOtaImageIfPending() {
    const esp_partition_t* running = esp_ota_get_running_partition();
    esp_ota_img_states_t otaState;
    if (esp_ota_get_state_partition(running, &otaState) == ESP_OK) {
        if (otaState == ESP_OTA_IMG_PENDING_VERIFY) {
            Serial.println("[OTA] Marking new firmware VALID (canceling rollback).");
            esp_ota_mark_app_valid_cancel_rollback();
        }
    }
}

void performOtaUpdate(const String& otaUrl) {
    if (otaUrl.length() == 0) return;
    Serial.println("[OTA] Downloading firmware from: " + otaUrl);
    HTTPClient http;
    http.begin(otaUrl);
    http.setTimeout(30000);
    http.addHeader("X-Api-Key", cfgApiKey);

    int code = http.GET();
    if (code == 200) {
        int totalLen = http.getSize();
        if (totalLen > 0 && Update.begin(totalLen)) {
            WiFiClient* stream = http.getStreamPtr();
            size_t written = Update.writeStream(*stream);
            if (written == (size_t)totalLen && Update.end(true)) {
                Serial.println("[OTA] Update succeeded! Rebooting to verify...");
                http.end();
                delay(500);
                ESP.restart();
            }
        }
        Serial.printf("[OTA] Flash failed: %s\n", Update.errorString());
    }
    http.end();
}

// ============================================================================
// CAPTURE, UPLOAD & HEARTBEAT
// ============================================================================
bool captureAndUpload(const String& triggerReason, int distanceMm, int vbatMv) {
    if (!initCamera()) {
        Serial.println("[CAM] Init failed!");
        return false;
    }

    // 3 warm-up frames let outdoor AEC/AWB settle
    for (int i = 0; i < 3; i++) {
        camera_fb_t* warmup = esp_camera_fb_get();
        if (warmup) esp_camera_fb_return(warmup);
        delay(80);
    }

    camera_fb_t* fb = esp_camera_fb_get();
    if (!fb) {
        suspendCameraToStandby();
        return false;
    }

    // Tier-1 Edge Daylight Gate: reject pitch-black night frames before Wi-Fi
    if (triggerReason == "bird_perch" && fb->len < MIN_DAYLIGHT_JPEG_LEN) {
        Serial.printf("[GATE] Rejecting dark/blank frame (%u bytes < %u)\n",
                      (unsigned)fb->len, (unsigned)MIN_DAYLIGHT_JPEG_LEN);
        esp_camera_fb_return(fb);
        suspendCameraToStandby();
        return false;
    }

    bool ok = false;
    String otaUrl = "";
    if (connectWiFiFast()) {
        confirmOtaImageIfPending();

        HTTPClient http;
        http.begin(cfgApiUrl + "/api/v1/ingest");
        http.setTimeout(15000);
        http.addHeader("Content-Type", "image/jpeg");
        http.addHeader("X-Device-Id", cfgDeviceId);
        http.addHeader("X-Api-Key", cfgApiKey);
        http.addHeader("X-Trigger", triggerReason);
        http.addHeader("X-Distance-Mm", String(distanceMm));
        http.addHeader("X-Battery-Mv", String(vbatMv));
        http.addHeader("X-Rssi", String(WiFi.RSSI()));
        http.addHeader("X-Fw-Version", FW_VERSION);

        int code = http.POST(fb->buf, fb->len);
        String body = http.getString();
        Serial.printf("[UPLOAD] HTTP %d (%u bytes): %s\n", code, (unsigned)fb->len, body.c_str());

        if (code >= 200 && code < 300) {
            ok = true;
            rtcLastUploadEpoch = rtcApproxClockSec + (millis() / 1000UL);
            JsonDocument res;
            if (!deserializeJson(res, body)) {
                if (res["cooldown_sec"].is<int>()) {
                    rtcCooldownSec = res["cooldown_sec"].as<uint32_t>();
                }
                if (res["ota_url"].is<const char*>()) {
                    otaUrl = res["ota_url"].as<String>();
                }
            }
        }
        http.end();
    }

    esp_camera_fb_return(fb);
    suspendCameraToStandby();

    if (otaUrl.length() > 0) {
        performOtaUpdate(otaUrl);
    }
    return ok;
}

void runHeartbeat(int vbatMv) {
    if (!connectWiFiFast()) return;
    confirmOtaImageIfPending();

    HTTPClient http;
    http.begin(cfgApiUrl + "/api/v1/feeder/heartbeat");
    http.setTimeout(8000);
    http.addHeader("Content-Type", "application/json");
    http.addHeader("X-Api-Key", cfgApiKey);

    JsonDocument req;
    req["device_id"]  = cfgDeviceId;
    req["battery_mv"] = vbatMv;
    req["rssi"]       = WiFi.RSSI();
    req["fw_version"] = FW_VERSION;
    req["boot_count"] = rtcBootCount;
    String payload;
    serializeJson(req, payload);

    int code = http.POST(payload);
    bool snapReq = false;
    String otaUrl = "";
    if (code == 200) {
        JsonDocument res;
        if (!deserializeJson(res, http.getString())) {
            snapReq = res["snapshot_requested"] | false;
            if (res["cooldown_sec"].is<int>()) {
                rtcCooldownSec = res["cooldown_sec"].as<uint32_t>();
            }
            if (res["ota_url"].is<const char*>()) {
                otaUrl = res["ota_url"].as<String>();
            }
        }
    }
    http.end();

    if (otaUrl.length() > 0) {
        performOtaUpdate(otaUrl);
    }
    if (snapReq) {
        captureAndUpload("manual_check", 0, vbatMv);
    }
}

// ============================================================================
// PHASE-1 BARE-BOARD CAMERA BENCH MODE (-DBENCH_CAM_ONLY=1)
// Safe when ONLY the camera is attached: stays awake (no deep sleep so USB
// stays live), runs Wi-Fi setup if unconfigured, and serves a live focus +
// one-click backend upload test page at http://<esp-ip>/
// ============================================================================
#ifdef BENCH_CAM_ONLY
WebServer benchServer(80);
static bool autoMotionEnabled =
#ifdef CHRISTMAS_AUTO_MOTION
    true;
#else
    false;
#endif
static size_t prevJpegLen = 0;
static unsigned long lastMotionCheckMs = 0;
static unsigned long lastAutoUploadMs  = 0;
static String lastUploadStatus = "Idle — ready for bird visit or manual snap";

String postBufferToBackend(camera_fb_t* fb, const char* trigger) {
    HTTPClient http;
    http.begin(cfgApiUrl + "/api/v1/ingest");
    http.setTimeout(15000);
    http.addHeader("Content-Type", "image/jpeg");
    http.addHeader("X-Device-Id", cfgDeviceId);
    http.addHeader("X-Api-Key", cfgApiKey);
    http.addHeader("X-Trigger", trigger);
    http.addHeader("X-Distance-Mm", "220");
    http.addHeader("X-Battery-Mv", "4100");
    http.addHeader("X-Rssi", String(WiFi.RSSI()));
    http.addHeader("X-Fw-Version", FW_VERSION "-xmas");
    int code = http.POST(fb->buf, fb->len);
    String resp = "HTTP " + String(code) + ": " + http.getString();
    http.end();
    lastUploadStatus = resp;
    Serial.println("[DEMO UPLOAD] " + resp);
    return resp;
}

void runBenchCamOnlyMode() {
    Serial.println("[DEMO] Bare XIAO ESP32-S3 Sense + Camera Mode (No External Sensors Required)");
    if (!loadConfig() || !connectWiFiFast()) {
        Serial.println("[DEMO] Wi-Fi not configured -> starting Dual BLE + SoftAP setup...");
        runBleProvisioningMode();
        return;
    }

    if (!initCamera()) {
        Serial.println("[DEMO] ERROR: Camera init failed! Check Sense board B2B connector.");
        while (true) { delay(1000); }
    }

    Serial.println("============================================================");
    Serial.println("[DEMO] READY! Open in browser: http://" + WiFi.localIP().toString() + "/");
    Serial.println("[DEMO] Serial keys: 'u'=Upload, 'm'=Toggle Auto-Motion, 'r'=Wipe Wi-Fi");
    Serial.println("============================================================");

    benchServer.on("/", HTTP_GET, []() {
        String html =
            "<!doctype html><html><head><meta name='viewport' content='width=device-width,initial-scale=1'>"
            "<title>AvianLens Christmas Demo</title><style>body{font-family:-apple-system,sans-serif;max-width:680px;margin:16px auto;padding:12px;background:#F5F5F0}"
            "img{width:100%;border-radius:10px;background:#111}button{padding:11px 15px;margin:6px 6px 6px 0;border:0;border-radius:8px;font-weight:700;cursor:pointer;color:#fff;background:#D95D39}"
            ".sec{background:#2E3136}pre{background:#fff;padding:10px;border-radius:8px;overflow:auto}</style></head><body>"
            "<h2>AvianLens S3 — Christmas Demo (Camera-Only Mode)</h2>"
            "<img id='v' src='/snap'><br>"
            "<button onclick='document.getElementById(\"v\").src=\"/snap?t=\"+Date.now()'>Refresh Preview</button>"
            "<button class='sec' onclick='fetch(\"/upload\",{method:\"POST\"}).then(r=>r.text()).then(t=>document.getElementById(\"out\").textContent=t)'>Snap & Classify Now</button>"
            "<button class='sec' onclick='fetch(\"/toggle_motion\",{method:\"POST\"}).then(r=>r.text()).then(t=>document.getElementById(\"out\").textContent=t)'>Toggle Auto-Motion (" + String(autoMotionEnabled ? "ON" : "OFF") + ")</button>"
            "<button class='sec' onclick='setInterval(()=>{document.getElementById(\"v\").src=\"/snap?t=\"+Date.now()},1200)'>Focus Mode (1.2s)</button>"
            "<pre id='out'>IP: " + WiFi.localIP().toString() + " | RSSI: " + String(WiFi.RSSI()) + " dBm\nAuto-Motion: " + String(autoMotionEnabled ? "ON" : "OFF") + "\nLast Result: " + lastUploadStatus + "</pre>"
            "</body></html>";
        benchServer.send(200, "text/html", html);
    });

    benchServer.on("/snap", HTTP_GET, []() {
        camera_fb_t* fb = esp_camera_fb_get();
        if (!fb) { benchServer.send(500, "text/plain", "Camera capture failed"); return; }
        benchServer.send_P(200, "image/jpeg", (const char*)fb->buf, fb->len);
        esp_camera_fb_return(fb);
    });

    benchServer.on("/upload", HTTP_POST, []() {
        camera_fb_t* fb = esp_camera_fb_get();
        if (!fb) { benchServer.send(500, "text/plain", "Camera capture failed"); return; }
        String resp = postBufferToBackend(fb, "manual_check");
        esp_camera_fb_return(fb);
        benchServer.send(200, "text/plain", resp);
    });

    benchServer.on("/toggle_motion", HTTP_POST, []() {
        autoMotionEnabled = !autoMotionEnabled;
        prevJpegLen = 0;
        benchServer.send(200, "text/plain", String("Auto-Motion is now: ") + (autoMotionEnabled ? "ON" : "OFF"));
    });

    benchServer.begin();
    while (true) {
        benchServer.handleClient();

        // Lightweight Camera-Only Software Motion Trigger (checks JPEG complexity shift every 900ms)
        if (autoMotionEnabled && millis() - lastMotionCheckMs > 900UL) {
            lastMotionCheckMs = millis();
            camera_fb_t* fb = esp_camera_fb_get();
            if (fb) {
                size_t curLen = fb->len;
                if (prevJpegLen > 0 && curLen > MIN_DAYLIGHT_JPEG_LEN) {
                    long diff = labs((long)curLen - (long)prevJpegLen);
                    float pct = (float)diff / (float)prevJpegLen;
                    if (pct >= 0.14f && (millis() - lastAutoUploadMs > 15000UL)) {
                        Serial.printf("[MOTION] Scene change %.1f%% (%u -> %u bytes) -> Uploading!\n",
                                      pct * 100.0f, (unsigned)prevJpegLen, (unsigned)curLen);
                        lastAutoUploadMs = millis();
                        postBufferToBackend(fb, "bird_perch");
                    }
                }
                prevJpegLen = curLen;
                esp_camera_fb_return(fb);
            }
        }

        if (Serial.available()) {
            char c = Serial.read();
            if (c == 'r' || c == 'R') {
                factoryResetNvs();
                ESP.restart();
            } else if (c == 'm' || c == 'M') {
                autoMotionEnabled = !autoMotionEnabled;
                Serial.printf("[DEMO] Auto-Motion: %s\n", autoMotionEnabled ? "ON" : "OFF");
            } else if (c == 'u' || c == 'U') {
                camera_fb_t* fb = esp_camera_fb_get();
                if (fb) {
                    postBufferToBackend(fb, "manual_check");
                    esp_camera_fb_return(fb);
                }
            }
        }
        delay(5);
    }
}
#endif

// ============================================================================
// OPTIONAL PHASE-1 BENCH FOCUS CALIBRATION UTILITY (-DFOCUS_CAL_MODE=1)
// ============================================================================
#ifdef FOCUS_CAL_MODE
WebServer calServer(80);
void runFocusCalibrationServer() {
    loadConfig();
    if (!connectWiFiFast()) {
        runBleProvisioningMode();
        return;
    }
    initCamera();
    Serial.println("[FOCUS CAL] Open http://" + WiFi.localIP().toString() + "/snap in browser to focus lens @ 220mm");
    calServer.on("/snap", HTTP_GET, []() {
        camera_fb_t* fb = esp_camera_fb_get();
        if (!fb) { calServer.send(500, "text/plain", "Camera fail"); return; }
        calServer.sendHeader("Refresh", "1");
        calServer.send_P(200, "image/jpeg", (const char*)fb->buf, fb->len);
        esp_camera_fb_return(fb);
    });
    calServer.begin();
    while (true) {
        calServer.handleClient();
        delay(5);
    }
}
#endif

// ============================================================================
// MAIN BOOT STATE MACHINE
// ============================================================================
void setup() {
    Serial.begin(115200);
    delay(80);
    rtcBootCount++;

    gpio_hold_dis(PIN_SENS_PWR_EN);
    pinMode(PIN_REED_PAIR, INPUT_PULLUP);
    pinMode(PIN_PIR_WAKE, INPUT);

#ifdef BENCH_CAM_ONLY
    runBenchCamOnlyMode();
    return;
#endif

#ifdef FOCUS_CAL_MODE
    runFocusCalibrationServer();
    return;
#endif

    // 1. Check Magnetic Reed Switch (3s = BLE Pair, 10s = Factory Reset)
    if (digitalRead(PIN_REED_PAIR) == LOW) {
        unsigned long holdStart = millis();
        while (digitalRead(PIN_REED_PAIR) == LOW && millis() - holdStart < REED_FACTORY_RESET_MS) {
            delay(50);
        }
        unsigned long held = millis() - holdStart;
        if (held >= REED_FACTORY_RESET_MS) {
            factoryResetNvs();
            runBleProvisioningMode();
            return;
        } else if (held >= REED_PROVISION_HOLD_MS || esp_sleep_get_wakeup_cause() == ESP_SLEEP_WAKEUP_EXT0) {
            runBleProvisioningMode();
            return;
        }
    }

    if (!loadConfig()) {
        runBleProvisioningMode();
        return;
    }

    esp_sleep_wakeup_cause_t wakeCause = esp_sleep_get_wakeup_cause();

    // 2. Power sensor rail -> Read VBAT + Perch ToF
    setSensorPower(true);
    int vbatMv = readBatteryMillivolts();

    // 3. Timed Heartbeat Wake (30 min) -> Telemetry + Remote Check + OTA
    if (wakeCause == ESP_SLEEP_WAKEUP_TIMER) {
        setSensorPower(false);
        runHeartbeat(vbatMv);
        uint32_t nextSleep = HEARTBEAT_SLEEP_SEC;
        if (rtcWifiFailCount > 0) {
            // Exponential backoff during router outage
            nextSleep = min((uint32_t)HEARTBEAT_SLEEP_SEC, (uint32_t)(60U << min(rtcWifiFailCount, (uint32_t)5)));
        }
        goToDeepSleep(nextSleep);
        return;
    }

    // 4. PIR Motion Wake -> Enforce Hardware Cooldown + VL53L1X Perch Gate
    uint64_t nowSec = rtcApproxClockSec + (millis() / 1000UL);
    if (wakeCause == ESP_SLEEP_WAKEUP_EXT1 && (nowSec - rtcLastUploadEpoch) < rtcCooldownSec) {
        Serial.println("[GATE] Hardware cooldown active. Skipping.");
        goToDeepSleep(HEARTBEAT_SLEEP_SEC);
        return;
    }

    int distMm = measurePerchDistanceMm();
    setSensorPower(false); // Done with ToF & VBAT divider -> cut power immediately!
    Serial.printf("[TOF] Median perch distance = %d mm (VBAT = %d mV)\n", distMm, vbatMv);

    if (wakeCause == ESP_SLEEP_WAKEUP_EXT1) {
        if (distMm < MIN_PERCH_MM || distMm > MAX_PERCH_MM) {
            Serial.println("[GATE] Outside perch zone (wind/rain/background). Sleeping.");
            goToDeepSleep(HEARTBEAT_SLEEP_SEC);
            return;
        }
    }

    // 5. Capture & Upload Frame
    String reason = (wakeCause == ESP_SLEEP_WAKEUP_EXT1) ? "bird_perch" : "boot_test";
    captureAndUpload(reason, distMm, vbatMv);

    goToDeepSleep(HEARTBEAT_SLEEP_SEC);
}

void loop() {
    // Deep-sleep architecture executes entirely inside setup()
}
