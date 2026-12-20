#include <Arduino.h>
#include <Wire.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <ESPmDNS.h>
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
#include <esp_task_wdt.h>
#include <driver/gpio.h>
#include <driver/rtc_io.h>
#include <mbedtls/sha256.h>
#include <sys/time.h>
#include <stdarg.h>

#include "pins.h"
#include "config.h"
#include "root_cas.h"
#include "avianlens_logic.h"

#if USE_VL53L1X
#include <VL53L1X.h>
#else
#include <VL53L0X.h>
#endif

// ============================================================================
// DUAL-STREAM SERIAL ROUTING (T-020)
// When ARDUINO_USB_CDC_ON_BOOT=1 and USB_ROUTE_VIA_PINS=1:
//   - Serial  = native USB-C CDC (HWCDC)
//   - Serial0 = Hardware UART0 on XIAO D6 (GPIO43 TX) & D7 (GPIO44 RX)
// When ARDUINO_USB_CDC_ON_BOOT=0 and USB_ROUTE_VIA_PINS=1:
//   - Serial IS Hardware UART0 on D6/D7 (avoid double-init of Serial0)
// ============================================================================
#if defined(USB_ROUTE_VIA_PINS) && USB_ROUTE_VIA_PINS && defined(ARDUINO_USB_CDC_ON_BOOT) && ARDUINO_USB_CDC_ON_BOOT
#define HAS_DUAL_SERIAL 1
#else
#define HAS_DUAL_SERIAL 0
#endif

// ============================================================================
// RTC-PERSISTENT STATE (SURVIVES DEEP SLEEP)
// ============================================================================
RTC_DATA_ATTR uint32_t rtcBootCount        = 0;
RTC_DATA_ATTR uint32_t rtcWifiFailCount    = 0;
RTC_DATA_ATTR uint32_t rtcCooldownSec      = DEFAULT_COOLDOWN_SEC;
RTC_DATA_ATTR int64_t  rtcLastUploadEpoch  = 0;
RTC_DATA_ATTR bool     rtcHasUploaded      = false;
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

// Hardware lifecycle state (per-boot)
static bool gI2cStarted             = false;
static bool gCameraInitialized      = false;
static bool gCameraSuspendedThisBoot = false;

// Thread-safe BLE / Serial Provisioning handoff (T-007)
static NimBLECharacteristic* pStatusChar = nullptr;
static portMUX_TYPE gBleMux              = portMUX_INITIALIZER_UNLOCKED;
static bool gBlePayloadReady             = false;
static char gBleConfigBuf[1024]          = {0};
static size_t gBleConfigLen              = 0;
static Stream* gProvisionReplyStream     = nullptr;

// Forward declarations
String getShortMacSuffix();
bool initCamera();
void suspendCameraToStandby();
void factoryResetNvs();
bool processProvisionJson(const String& jsonStr, Stream* replyStream);

// ============================================================================
// DUAL-STREAM SERIAL LOGGING & HEADER-PIN UART0 INITIALIZATION (T-020)
// ============================================================================
void initSerialStreams() {
#if HAS_DUAL_SERIAL
    Serial.begin(USB_PIN_BAUD);
    Serial0.begin(USB_PIN_BAUD, SERIAL_8N1, PIN_UART_RX, PIN_UART_TX);
#elif defined(USB_ROUTE_VIA_PINS) && USB_ROUTE_VIA_PINS
    Serial.begin(USB_PIN_BAUD, SERIAL_8N1, PIN_UART_RX, PIN_UART_TX);
#else
    Serial.begin(USB_PIN_BAUD);
#endif
}

void logPrint(const char* s) {
    if (!s) return;
    Serial.print(s);
#if HAS_DUAL_SERIAL
    Serial0.print(s);
#endif
}

void logPrint(const String& s) {
    logPrint(s.c_str());
}

void logPrintln(const char* s) {
    if (!s) return;
    Serial.println(s);
#if HAS_DUAL_SERIAL
    Serial0.println(s);
#endif
}

void logPrintln(const String& s) {
    logPrintln(s.c_str());
}

void logPrintf(const char* fmt, ...) {
    char buf[384];
    va_list args;
    va_start(args, fmt);
    vsnprintf(buf, sizeof(buf), fmt, args);
    va_end(args);
    logPrint(buf);
}

void logFlush() {
    Serial.flush();
#if HAS_DUAL_SERIAL
    Serial0.flush();
#endif
}

// ============================================================================
// HELPERS: DEVICE NAME, RTC CLOCK, NVS CONFIG, SENSOR POWER RAIL, BATTERY
// ============================================================================
String getShortMacSuffix() {
    uint64_t mac = ESP.getEfuseMac();
    char buf[8];
    snprintf(buf, sizeof(buf), "%04X", (uint16_t)(mac >> 32));
    return String(buf);
}

int64_t getRtcEpochSec() {
    struct timeval tv;
    gettimeofday(&tv, nullptr);
    return (int64_t)tv.tv_sec;
}

void setSensorPower(bool on) {
    gpio_hold_dis(PIN_SENS_PWR_EN);
    pinMode(PIN_SENS_PWR_EN, OUTPUT);
    digitalWrite(PIN_SENS_PWR_EN, on ? HIGH : LOW);
    if (on) {
        delay(SENSOR_PWR_SETTLE_MS); // Allow TPS22860 + VL53L1X + VBAT ADC stabilization (25 ms)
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

    cfgSsid.trim();
    std::string normUrl = avianlens::normalizeApiUrl(cfgApiUrl.c_str());
    cfgApiUrl = String(normUrl.c_str());
    if (cfgDeviceId.length() == 0) {
        cfgDeviceId = "feeder-" + getShortMacSuffix();
    }
    return cfgSsid.length() > 0 && avianlens::isValidHttpUrl(cfgApiUrl.c_str());
}

void saveConfig(const String& ssid, const String& pass,
                const String& apiUrl, const String& apiKey, const String& devId) {
    std::string normUrl = avianlens::normalizeApiUrl(apiUrl.c_str());
    String finalDevId = devId;
    finalDevId.trim();
    if (finalDevId.length() == 0) {
        finalDevId = "feeder-" + getShortMacSuffix();
    }
    String finalApiKey = apiKey;
    finalApiKey.trim();
    if (finalApiKey.length() == 0) {
        finalApiKey = "dev-feeder-key";
    }

    prefs.begin("feeder", false);
    prefs.putString("ssid", ssid);
    prefs.putString("pass", pass);
    prefs.putString("api_url", String(normUrl.c_str()));
    prefs.putString("api_key", finalApiKey);
    prefs.putString("dev_id", finalDevId);
    prefs.end();
    rtcHasWifiCache = false;
}

void factoryResetNvs() {
    logPrintln("[RESET] Wiping NVS credentials...");
    prefs.begin("feeder", false);
    prefs.clear();
    prefs.end();
    rtcHasWifiCache = false;
    rtcWifiFailCount = 0;
    rtcHasUploaded = false;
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
// UNIFIED HTTP / HTTPS CLIENT HELPER (T-006)
// Uses WiFiClientSecure + embedded Root CA bundle for https:// endpoints and
// plain WiFiClient for local RFC-1918 http:// hubs.
// ============================================================================
bool beginHttpClient(HTTPClient& http,
                     WiFiClient& plainClient,
                     WiFiClientSecure& secureClient,
                     const String& url) {
    if (url.startsWith("https://")) {
        secureClient.setCACert(ROOT_CA_BUNDLE);
        secureClient.setHandshakeTimeout(15);
        return http.begin(secureClient, url);
    }
    if (url.startsWith("http://")) {
        return http.begin(plainClient, url);
    }
    logPrintln("[HTTP] Unsupported URL scheme: " + url);
    return false;
}

// ============================================================================
// CAMERA INIT + SCCB SOFTWARE STANDBY (SOLVES SENSE BOARD SLEEP LEAK!)
// ============================================================================
bool initCamera() {
    if (gCameraInitialized) return true;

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

    if (esp_camera_init(&config) != ESP_OK) {
        gCameraInitialized = false;
        return false;
    }

    sensor_t* s = esp_camera_sensor_get();
    if (s) {
        if (s->id.PID == OV3660_PID) {
            s->set_vflip(s, 1);
            s->set_brightness(s, 1);
        }
        s->set_awb_gain(s, 1);
        s->set_exposure_ctrl(s, 1);
    }
    gCameraInitialized = true;
    gCameraSuspendedThisBoot = false;
    return true;
}

void suspendCameraToStandby() {
    if (!gCameraInitialized) return;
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
    gCameraInitialized = false;
    gCameraSuspendedThisBoot = true;
}

void ensureCameraStandbyBeforeSleep() {
    if (gCameraSuspendedThisBoot) return;
    if (!gCameraInitialized) {
        if (initCamera()) {
            suspendCameraToStandby();
        }
    } else {
        suspendCameraToStandby();
    }
}

// ============================================================================
// WIRED USB COMMAND HANDLERS: PING, SNAP_USB, PROV:<json> (T-020)
// Works identically on XIAO header pins D6/D7 (Serial0) & USB-C (Serial).
// ============================================================================
void enqueueProvisionPayload(const char* data, size_t len, Stream* replyStream) {
    if (!data || len == 0) return;
    size_t copyLen = len < (sizeof(gBleConfigBuf) - 1) ? len : (sizeof(gBleConfigBuf) - 1);
    portENTER_CRITICAL(&gBleMux);
    memcpy(gBleConfigBuf, data, copyLen);
    gBleConfigBuf[copyLen] = '\0';
    gBleConfigLen = copyLen;
    gProvisionReplyStream = replyStream;
    gBlePayloadReady = true;
    portEXIT_CRITICAL(&gBleMux);
}

void handleSnapUsb(Stream& out) {
    bool tempInit = false;
    if (!gCameraInitialized) {
        if (!initCamera()) {
            out.print("<<JPG_ERR:cam_init_failed>>\n");
            out.flush();
            return;
        }
        tempInit = true;
        for (int i = 0; i < 2; i++) {
            camera_fb_t* warmup = esp_camera_fb_get();
            if (warmup) esp_camera_fb_return(warmup);
            esp_task_wdt_reset();
            delay(60);
        }
    }

    camera_fb_t* fb = esp_camera_fb_get();
    if (!fb) {
        out.print("<<JPG_ERR:fb_capture_failed>>\n");
        out.flush();
        if (tempInit) suspendCameraToStandby();
        return;
    }

    // IMPORTANT: Raw JPEG bytes start immediately after ">>" (no newline before SOI)
    out.printf("<<JPG_START:%u>>", (unsigned)fb->len);
    const size_t chunkSize = 1024;
    size_t offset = 0;
    while (offset < fb->len) {
        size_t toWrite = (fb->len - offset) < chunkSize ? (fb->len - offset) : chunkSize;
        out.write(fb->buf + offset, toWrite);
        offset += toWrite;
        esp_task_wdt_reset();
        yield();
    }
    out.print("<<JPG_END>>\n");
    out.flush();

    esp_camera_fb_return(fb);
    if (tempInit) {
        suspendCameraToStandby();
    }
}

void handleSerialLine(String line,
                      Stream& port,
                      bool inProvisionMode,
                      bool allowBenchShortcuts,
                      bool* outBenchUploadReq) {
    line.trim();
    if (line.length() == 0) return;

    if (line == "PING") {
        port.print("<<PONG:" + String(BLE_DEVICE_PREFIX) + getShortMacSuffix() + ">>\n");
        port.flush();
        return;
    }

    if (line == "SNAP_USB") {
        handleSnapUsb(port);
        return;
    }

    if (line.startsWith("PROV:")) {
        String jsonPayload = line.substring(5);
        jsonPayload.trim();
        if (inProvisionMode) {
            enqueueProvisionPayload(jsonPayload.c_str(), jsonPayload.length(), &port);
        } else {
            if (processProvisionJson(jsonPayload, &port)) {
                logFlush();
                delay(PROVISION_FLUSH_MS);
                ESP.restart();
            }
        }
        return;
    }

    if (allowBenchShortcuts) {
        if (line == "r" || line == "R") {
            factoryResetNvs();
            logFlush();
            delay(200);
            ESP.restart();
        } else if (line == "u" || line == "U") {
            if (outBenchUploadReq) *outBenchUploadReq = true;
        }
    }
}

void pollSingleStream(Stream& port,
                      String& lineBuf,
                      bool inProvisionMode,
                      bool allowBenchShortcuts,
                      bool* outBenchUploadReq) {
    while (port.available() > 0) {
        int ch = port.read();
        if (ch < 0) break;
        if (ch == '\n' || ch == '\r') {
            if (lineBuf.length() > 0) {
                String completed = lineBuf;
                lineBuf = "";
                handleSerialLine(completed, port, inProvisionMode, allowBenchShortcuts, outBenchUploadReq);
            }
        } else if (lineBuf.length() < 768) {
            lineBuf += (char)ch;
        }
    }
}

void pollSerialCommands(bool inProvisionMode = false,
                        bool allowBenchShortcuts = false,
                        bool* outBenchUploadReq = nullptr) {
    static String serialBuf;
    pollSingleStream(Serial, serialBuf, inProvisionMode, allowBenchShortcuts, outBenchUploadReq);
#if HAS_DUAL_SERIAL
    static String serial0Buf;
    pollSingleStream(Serial0, serial0Buf, inProvisionMode, allowBenchShortcuts, outBenchUploadReq);
#endif
}

// ============================================================================
// DEEP SLEEP WITH CAMERA SCCB STANDBY + LOAD SWITCH HOLD + PIR STORM GUARD
// ============================================================================
void goToDeepSleep(uint32_t sleepSec) {
    // 1. Cut external sensor rail (VL53L1X + I2C pull-ups + VBAT divider = 0 nA)
    if (gI2cStarted) {
        Wire.end();
        gI2cStarted = false;
    }
    pinMode(PIN_I2C_SDA, INPUT);
    pinMode(PIN_I2C_SCL, INPUT);
    setSensorPower(false);
    gpio_hold_en(PIN_SENS_PWR_EN);
    gpio_deep_sleep_hold_en();

    // 2. Shut down radios cleanly
    WiFi.disconnect(true, false);
    WiFi.mode(WIFI_OFF);

    // 3. Guard against EXT1 level-triggered PIR reboot storms (T-008):
    //    Wait up to PIR_SETTLE_WAIT_MS (3.5s) for AM312 PIR output to drop LOW.
    //    If still HIGH, sleep briefly on timer WITHOUT arming EXT1.
    bool pirClear = (digitalRead(PIN_PIR_WAKE) == LOW);
    if (!pirClear) {
        unsigned long waitStart = millis();
        while (millis() - waitStart < PIR_SETTLE_WAIT_MS) {
            if (digitalRead(PIN_PIR_WAKE) == LOW) {
                pirClear = true;
                break;
            }
            esp_task_wdt_reset();
            delay(50);
        }
    }

    // 4. Arm hardware wakeups:
    //    - EXT0: Magnetic Reed Switch pulled LOW (wakes anytime for BLE pairing)
    //    - EXT1: AM312 PIR rising HIGH (only when PIR is currently LOW)
    //    - TIMER: Periodic heartbeat / remote snapshot / OTA poll
    // Keep RTC pulls deterministic in deep sleep so bare/unwired boards never sleep-cycle
    rtc_gpio_pullup_en(PIN_REED_PAIR);
    rtc_gpio_pulldown_dis(PIN_REED_PAIR);
    rtc_gpio_pulldown_en(PIN_PIR_WAKE);
    rtc_gpio_pullup_dis(PIN_PIR_WAKE);

    esp_sleep_enable_ext0_wakeup(PIN_REED_PAIR, 0);
    uint32_t actualSleepSec = sleepSec;
    if (pirClear) {
        esp_sleep_enable_ext1_wakeup(1ULL << PIN_PIR_WAKE, ESP_EXT1_WAKEUP_ANY_HIGH);
    } else {
        actualSleepSec = min(sleepSec, (uint32_t)PIR_STILL_HIGH_SLEEP_S);
        logPrintf("[SLEEP] PIR still HIGH after %lu ms; deferring EXT1 for %u s\n",
                  (unsigned long)PIR_SETTLE_WAIT_MS, actualSleepSec);
    }
    esp_sleep_enable_timer_wakeup((uint64_t)actualSleepSec * 1000000ULL);

    logPrintf("[SLEEP] Deep sleep for %u s (boot #%u, rtc=%lld)\n",
              actualSleepSec, rtcBootCount, (long long)getRtcEpochSec());
    logFlush();
    esp_deep_sleep_start();
}

// ============================================================================
// CONCURRENT BLE + SOFTAP CAPTIVE PORTAL + WIRED SERIAL PROVISIONING (T-007)
// ============================================================================
void notifyProvisionStatus(const String& status, Stream* replyStream = nullptr) {
    logPrintln("[BLE] Status -> " + status);
    if (pStatusChar) {
        pStatusChar->setValue(status.c_str());
        pStatusChar->notify();
    }
    if (replyStream) {
        replyStream->println(status);
        replyStream->flush();
    }
}

class ConfigCallbacks : public NimBLECharacteristicCallbacks {
    void onWrite(NimBLECharacteristic* pChar) override {
        std::string val = pChar->getValue();
        if (!val.empty()) {
            enqueueProvisionPayload(val.data(), val.size(), nullptr);
        }
    }
};

// Static instance avoids heap allocation leak across provisioning cycles
static ConfigCallbacks sConfigCallbacks;

bool processProvisionJson(const String& jsonStr, Stream* replyStream) {
    JsonDocument doc;
    if (deserializeJson(doc, jsonStr)) {
        notifyProvisionStatus("JSON_ERR", replyStream);
        return false;
    }

    String pop    = doc["pop"] | "";
    String ssid   = doc["ssid"] | "";
    String pass   = doc["pass"] | "";
    String apiUrl = doc["api_url"] | "";
    String apiKey = doc["api_key"] | "dev-feeder-key";
    String defaultDevId = String("feeder-") + getShortMacSuffix();
    String devId  = doc["device_id"].is<const char*>() ? doc["device_id"].as<String>() : defaultDevId;

    ssid.trim();
    std::string normUrl = avianlens::normalizeApiUrl(apiUrl.c_str());
    apiUrl = String(normUrl.c_str());
    devId.trim();
    if (devId.length() == 0) devId = defaultDevId;

    if (ssid.length() == 0 || !avianlens::isValidHttpUrl(apiUrl.c_str())) {
        notifyProvisionStatus("JSON_ERR", replyStream);
        return false;
    }

    if (pop != BLE_POP_PIN) {
        notifyProvisionStatus("AUTH_FAIL", replyStream);
        return false;
    }

    notifyProvisionStatus("CONNECTING", replyStream);
    WiFi.begin(ssid.c_str(), pass.c_str());
    unsigned long t0 = millis();
    while (WiFi.status() != WL_CONNECTED && millis() - t0 < 15000UL) {
        esp_task_wdt_reset();
        delay(200);
    }

    if (WiFi.status() == WL_CONNECTED) {
        saveConfig(ssid, pass, apiUrl, apiKey, devId);
        String ipStr = WiFi.localIP().toString();
        notifyProvisionStatus("CONNECTED:" + ipStr, replyStream);
        // Also emit "CONNECTED! IP:" marker on serial for USB setup tools
        logPrintln("[PROV] CONNECTED! IP: " + ipStr);
        if (replyStream) {
            replyStream->println("CONNECTED! IP: " + ipStr);
            replyStream->flush();
        }
        return true;
    }

    notifyProvisionStatus("WIFI_FAIL", replyStream);
    WiFi.disconnect(false);
    return false;
}

void runBleProvisioningMode() {
    String suffix  = getShortMacSuffix();
    String bleName = String(BLE_DEVICE_PREFIX) + suffix;
    String apSsid  = String("AvianLens-Setup-") + suffix;
    String defaultDevId = String("feeder-") + suffix;
    logPrintln("[SETUP] Starting Dual Provisioning -> BLE: " + bleName + " | SoftAP: " + apSsid);

    // Clear any stale payload
    portENTER_CRITICAL(&gBleMux);
    gBlePayloadReady = false;
    gBleConfigLen = 0;
    gProvisionReplyStream = nullptr;
    portEXIT_CRITICAL(&gBleMux);

    // 0. Scan visible 2.4 GHz Wi-Fi networks (confirms u.FL antenna & populates tap-to-fill list)
    // NOTE: Must use WiFi.disconnect(false) (keep STA radio ON; true powers Wi-Fi off and stalls scan!)
    WiFi.mode(WIFI_STA);
    WiFi.disconnect(false);
    delay(150);
    esp_task_wdt_reset();
    int nNets = WiFi.scanNetworks(false, false, false, 200);
    esp_task_wdt_reset();
    logPrintf("[WIFI SCAN] Found %d visible 2.4 GHz network(s):\n", nNets);
    std::vector<avianlens::WifiScanEntry> rawScans;
    for (int i = 0; i < nNets; i++) {
        String s = WiFi.SSID(i);
        if (s.length() == 0) continue;
        rawScans.push_back({s.c_str(), (int)WiFi.RSSI(i)});
    }
    WiFi.scanDelete();

    auto dedupScans = avianlens::deduplicateAndSortWifiScans(rawScans, 10);
    std::string bleScanJson = avianlens::buildBleScanJson(rawScans, 460, 10);
    String scanChips = "";
    for (const auto& entry : dedupScans) {
        String s(entry.ssid.c_str());
        logPrintf("  - \"%s\" (RSSI %d dBm)\n", entry.ssid.c_str(), entry.rssi);
        String esc = s;
        esc.replace("&", "&amp;");
        esc.replace("<", "&lt;");
        esc.replace(">", "&gt;");
        esc.replace("'", "&#39;");
        esc.replace("\"", "&quot;");
        scanChips += "<button type='button' class='chip' onclick=\"document.getElementById('ssid').value=this.dataset.ssid\" data-ssid='" + esc + "'>" + esc + " (" + String(entry.rssi) + " dBm)</button>";
    }

    // 1. Start SoftAP Captive Portal immediately (instant iPhone Safari onboarding)
    // CRITICAL: ESP32-S3 Wi-Fi/BLE coexistence (coex_core_enable) ABORTS if WiFi.setSleep(false)
    // was called earlier (e.g. in connectWiFiFast()). Must re-enable modem sleep before NimBLE init!
    WiFi.mode(WIFI_AP_STA);
    WiFi.setSleep(true);
    WiFi.softAP(apSsid.c_str(), BLE_POP_PIN);
    delay(150);

    DNSServer dns;
    dns.start(53, "*", WiFi.softAPIP());

    WebServer server(80);
    bool provisioned = false;

    String htmlForm =
        "<!doctype html><html><head><meta name='viewport' content='width=device-width,initial-scale=1'>"
        "<title>AvianLens Setup</title><style>body{font-family:-apple-system,sans-serif;max-width:420px;margin:24px auto;padding:14px;background:#F5F5F0}"
        ".card{background:#fff;padding:18px;border-radius:12px}input,button{width:100%;padding:11px;margin:8px 0;box-sizing:border-box;border-radius:8px;border:1px solid #ccc}"
        "button{background:#D95D39;color:#fff;border:0;font-weight:700;font-size:15px}"
        ".chips{display:flex;flex-wrap:wrap;gap:6px;margin:6px 0 10px}.chip{width:auto;padding:6px 10px;margin:0;font-size:12px;background:#eef2f0;color:#16302B;border:1px solid #cbd5d0;font-weight:600}</style></head>"
        "<body><div class='card'><h2>AvianLens S3 Wi-Fi Setup</h2>"
        + (scanChips.length() > 0 ? "<p style='font-size:12px;color:#555;margin:4px 0'>Tap a 2.4 GHz network:</p><div class='chips'>" + scanChips + "</div>" : "<p style='font-size:12px;color:#b44'>No 2.4 GHz networks detected — check u.FL antenna snap!</p>") +
        "<form method='POST' action='/save'>"
        "<input id='ssid' name='ssid' autocapitalize='none' autocorrect='off' spellcheck='false' placeholder='Home 2.4 GHz Wi-Fi SSID' required>"
        "<input name='pass' type='password' autocapitalize='none' autocorrect='off' placeholder='Wi-Fi Password'>"
        "<input name='api_url' type='url' autocapitalize='none' autocorrect='off' spellcheck='false' placeholder='Backend URL (https://avianlens-prod.onrender.com)' value='https://avianlens-prod.onrender.com' required>"
        "<input name='api_key' autocapitalize='none' autocorrect='off' spellcheck='false' placeholder='Feeder API Key' required>"
        "<input name='device_id' autocapitalize='none' autocorrect='off' spellcheck='false' placeholder='Feeder ID' value='" + defaultDevId + "'>"
        "<button type='submit'>Save & Connect Feeder</button></form></div></body></html>";

    server.on("/", HTTP_GET, [&]() { server.send(200, "text/html", htmlForm); });
    server.onNotFound([&]() { server.send(200, "text/html", htmlForm); });
    server.on("/save", HTTP_POST, [&]() {
        String ssid   = server.arg("ssid");
        String pass   = server.arg("pass");
        String apiUrl = server.arg("api_url");
        String apiKey = server.arg("api_key");
        String devId  = server.arg("device_id");

        ssid.trim();
        std::string normUrl = avianlens::normalizeApiUrl(apiUrl.c_str());
        apiUrl = String(normUrl.c_str());
        devId.trim();
        if (devId.length() == 0) {
            devId = defaultDevId;
        }

        if (ssid.length() == 0 || !avianlens::isValidHttpUrl(apiUrl.c_str())) {
            server.send(400, "text/html",
                        "<h3>Invalid setup parameters.</h3><p>Please provide a non-empty 2.4 GHz Wi-Fi SSID and a valid http:// or https:// Backend URL.</p>");
            return;
        }

        // Save first and send HTTP 200 BEFORE tearing down SoftAP / switching channels
        saveConfig(ssid, pass, apiUrl, apiKey, devId);
        server.send(200, "text/html",
                    "<h3>Saved! Feeder ID: " + devId + "</h3><p>Feeder rebooting and connecting to " + ssid + "...</p>");
        logPrintln("[SOFTAP] Saved credentials for SSID=" + ssid + " devId=" + devId);
        provisioned = true;
    });
    server.begin();

    // 2. Start NimBLE GATT concurrently
    NimBLEDevice::init(bleName.c_str());
    NimBLEDevice::setMTU(256);

    NimBLEServer* pServer = NimBLEDevice::createServer();
    NimBLEService* pService = pServer->createService(BLE_SERVICE_UUID);

    NimBLECharacteristic* pConfigChar = pService->createCharacteristic(
        BLE_CHAR_CONFIG_UUID,
        NIMBLE_PROPERTY::WRITE | NIMBLE_PROPERTY::WRITE_NR
    );
    pConfigChar->setCallbacks(&sConfigCallbacks);

    pStatusChar = pService->createCharacteristic(
        BLE_CHAR_STATUS_UUID,
        NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::NOTIFY
    );
    pStatusChar->setValue("WAITING");

    NimBLECharacteristic* pScanChar = pService->createCharacteristic(
        BLE_CHAR_SCAN_UUID,
        NIMBLE_PROPERTY::READ
    );
    pScanChar->setValue(bleScanJson);

    pService->start();
    NimBLEAdvertising* pAdv = NimBLEDevice::getAdvertising();
    pAdv->addServiceUUID(BLE_SERVICE_UUID);
    pAdv->setScanResponse(true);
    pAdv->start();

    unsigned long startMs = millis();
#ifdef BENCH_CAM_ONLY
    while (!provisioned) {
#else
    while (!provisioned && millis() - startMs < BLE_PROVISION_TIMEOUT) {
#endif
        esp_task_wdt_reset();
        dns.processNextRequest();
        server.handleClient();
        pollSerialCommands(true, false, nullptr);

        char localPayload[sizeof(gBleConfigBuf)];
        Stream* replyStream = nullptr;
        bool hasPayload = false;

        portENTER_CRITICAL(&gBleMux);
        if (gBlePayloadReady) {
            size_t len = gBleConfigLen < (sizeof(localPayload) - 1) ? gBleConfigLen : (sizeof(localPayload) - 1);
            memcpy(localPayload, gBleConfigBuf, len);
            localPayload[len] = '\0';
            replyStream = gProvisionReplyStream;
            gBlePayloadReady = false;
            gProvisionReplyStream = nullptr;
            hasPayload = true;
        }
        portEXIT_CRITICAL(&gBleMux);

        if (hasPayload) {
            if (processProvisionJson(String(localPayload), replyStream)) {
                provisioned = true;
            }
        }
        delay(10);
    }

    // Pump server/DNS and wait >= 1200 ms BEFORE stopping SoftAP / NimBLE so
    // BLE CONNECTED:<ip> notifications and HTTP 200 responses finish over the air.
    if (provisioned) {
        unsigned long flushStart = millis();
        while (millis() - flushStart < PROVISION_FLUSH_MS) {
            esp_task_wdt_reset();
            dns.processNextRequest();
            server.handleClient();
            delay(20);
        }
    }

    server.stop();
    dns.stop();
    pStatusChar = nullptr;
    NimBLEDevice::deinit(true);

    if (provisioned) {
        logFlush();
        ESP.restart();
    }

    // Put camera into SCCB standby on cold-boot provisioning timeout (T-008)
    ensureCameraStandbyBeforeSleep();
    goToDeepSleep(HEARTBEAT_SLEEP_SEC);
}

// ============================================================================
// TIME-OF-FLIGHT PERCH GATE (VL53L1X 4x4 ROI / VL53L0X FALLBACK) (T-008)
// ============================================================================
int measurePerchDistanceMm() {
    Wire.begin(PIN_I2C_SDA, PIN_I2C_SCL);
    gI2cStarted = true;
    Wire.setClock(400000);
    tof.setTimeout(300);

    if (!tof.init()) {
        logPrintln("[TOF] Init failed!");
        return -1;
    }

    int validSamples[3];
    size_t validCount = 0;

#if USE_VL53L1X
    // Narrow 4x4 SPAD ROI strictly focused on perch centerline (sunlight-resistant Short mode)
    tof.setDistanceMode(VL53L1X::Short);
    tof.setROISize(4, 4);
    tof.setROICenter(199);
    tof.setMeasurementTimingBudget(33000);
    for (int i = 0; i < 3; i++) {
        uint16_t reading = tof.readSingle(true);
        if (!tof.timeoutOccurred() && tof.ranging_data.range_status == VL53L1X::RangeValid) {
            validSamples[validCount++] = (int)reading;
        }
        esp_task_wdt_reset();
        delay(10);
    }
#else
    tof.setMeasurementTimingBudget(33000);
    for (int i = 0; i < 3; i++) {
        uint16_t reading = tof.readRangeSingleMillimeters();
        if (!tof.timeoutOccurred() && reading < 8190) {
            validSamples[validCount++] = (int)reading;
        }
        esp_task_wdt_reset();
        delay(15);
    }
#endif

    // Median of valid samples rejects transient raindrop/wing reflections
    return avianlens::selectMedianValidSample(validSamples, validCount);
}

// ============================================================================
// FAST WI-FI CONNECT (BSSID/CHANNEL CACHE) + NULL-CHECKED BSSID (T-008)
// ============================================================================
bool connectWiFiFast() {
    WiFi.mode(WIFI_STA);
    WiFi.setSleep(false);

#ifdef BENCH_CAM_ONLY
    const int maxRetries = 1;
#else
    const int maxRetries = MAX_WIFI_RETRIES;
#endif
    for (int attempt = 0; attempt < maxRetries; attempt++) {
        logPrintf("[WIFI] Connecting to SSID=\"%s\" (attempt %d/%d)...\n",
                  cfgSsid.c_str(), attempt + 1, maxRetries);
        if (attempt == 0 && rtcHasWifiCache && rtcCachedChannel > 0) {
            WiFi.begin(cfgSsid.c_str(), cfgPass.c_str(), rtcCachedChannel, rtcCachedBssid, true);
        } else {
            WiFi.begin(cfgSsid.c_str(), cfgPass.c_str());
        }

        unsigned long t0 = millis();
        while (WiFi.status() != WL_CONNECTED && millis() - t0 < WIFI_CONNECT_TIMEOUT) {
            esp_task_wdt_reset();
            delay(100);
        }

        if (WiFi.status() == WL_CONNECTED) {
            rtcWifiFailCount = 0;
            const uint8_t* bssid = WiFi.BSSID();
            int32_t channel = WiFi.channel();
            if (bssid != nullptr && channel > 0) {
                memcpy(rtcCachedBssid, bssid, 6);
                rtcCachedChannel = channel;
                rtcHasWifiCache = true;
            } else {
                rtcHasWifiCache = false;
            }
            return true;
        }
        WiFi.disconnect(true);
        rtcHasWifiCache = false;
        if (attempt < MAX_WIFI_RETRIES - 1) {
            unsigned long backoffMs = 2000UL * (attempt + 1);
            unsigned long b0 = millis();
            while (millis() - b0 < backoffMs) {
                esp_task_wdt_reset();
                delay(100);
            }
        }
    }

    rtcWifiFailCount++;
    return false;
}

// ============================================================================
// OTA FIRMWARE UPDATE + SAFE SHA-256 VERIFICATION & ROLLBACK GUARD (T-006)
// ============================================================================
void confirmOtaImageIfPending() {
    const esp_partition_t* running = esp_ota_get_running_partition();
    esp_ota_img_states_t otaState;
    if (esp_ota_get_state_partition(running, &otaState) == ESP_OK) {
        if (otaState == ESP_OTA_IMG_PENDING_VERIFY) {
            logPrintln("[OTA] Marking new firmware VALID (canceling rollback).");
            esp_ota_mark_app_valid_cancel_rollback();
        }
    }
}

void performOtaUpdate(const String& rawOtaUrl) {
    std::string resolvedStd = avianlens::resolveRelativeUrl(cfgApiUrl.c_str(), rawOtaUrl.c_str());
    if (!avianlens::isValidHttpUrl(resolvedStd)) {
        if (!resolvedStd.empty()) {
            logPrintln("[OTA] Ignoring invalid OTA URL: " + String(resolvedStd.c_str()));
        }
        return;
    }

    String otaUrl(resolvedStd.c_str());
    logPrintln("[OTA] Downloading firmware from: " + otaUrl);

    WiFiClient plainClient;
    WiFiClientSecure secureClient;
    HTTPClient http;
    if (!beginHttpClient(http, plainClient, secureClient, otaUrl)) {
        logPrintln("[OTA] HTTP client begin failed.");
        return;
    }

    http.setTimeout(30000);
    http.setFollowRedirects(HTTPC_STRICT_FOLLOW_REDIRECTS);
    http.setRedirectLimit(5);

    const char* headerKeys[] = {"X-Firmware-SHA256"};
    http.collectHeaders(headerKeys, 1);

    // Only attach X-Api-Key when OTA URL shares origin with configured backend API
    if (avianlens::urlsShareOrigin(resolvedStd, cfgApiUrl.c_str())) {
        http.addHeader("X-Api-Key", cfgApiKey);
    }

    int code = http.GET();
    if (code != 200) {
        logPrintf("[OTA] Download failed: HTTP %d\n", code);
        http.end();
        return;
    }

    int totalLen = http.getSize();
    if (totalLen <= 0) {
        logPrintf("[OTA] Invalid Content-Length: %d\n", totalLen);
        http.end();
        return;
    }

    String expectedSha256 = http.header("X-Firmware-SHA256");
    expectedSha256.trim();

    if (!Update.begin((size_t)totalLen)) {
        logPrintf("[OTA] Update.begin(%d) failed: %s\n", totalLen, Update.errorString());
        http.end();
        return;
    }

    mbedtls_sha256_context shaCtx;
    mbedtls_sha256_init(&shaCtx);
    mbedtls_sha256_starts_ret(&shaCtx, 0);

    WiFiClient* stream = http.getStreamPtr();
    uint8_t buf[2048];
    size_t written = 0;
    bool streamError = false;
    unsigned long lastDataMs = millis();

    while (written < (size_t)totalLen) {
        esp_task_wdt_reset();
        size_t avail = stream ? (size_t)stream->available() : 0;
        if (avail == 0) {
            if (!http.connected() || (millis() - lastDataMs > 15000UL)) {
                streamError = true;
                break;
            }
            delay(10);
            continue;
        }

        size_t toRead = avail < sizeof(buf) ? avail : sizeof(buf);
        size_t remaining = (size_t)totalLen - written;
        if (toRead > remaining) toRead = remaining;

        int n = stream->readBytes(buf, toRead);
        if (n <= 0) {
            streamError = true;
            break;
        }
        lastDataMs = millis();

        if (Update.write(buf, (size_t)n) != (size_t)n) {
            streamError = true;
            break;
        }
        mbedtls_sha256_update_ret(&shaCtx, buf, (size_t)n);
        written += (size_t)n;
    }

    unsigned char digest[32];
    mbedtls_sha256_finish_ret(&shaCtx, digest);
    mbedtls_sha256_free(&shaCtx);

    if (streamError || written != (size_t)totalLen) {
        logPrintf("[OTA] Stream/write error (%u/%d bytes): %s\n",
                  (unsigned)written, totalLen, Update.errorString());
        Update.abort();
        http.end();
        return;
    }

    if (expectedSha256.length() > 0) {
        char actualHex[65];
        for (int i = 0; i < 32; i++) {
            snprintf(actualHex + (i * 2), 3, "%02x", digest[i]);
        }
        actualHex[64] = '\0';
        if (!avianlens::constantTimeHexEquals(expectedSha256.c_str(), actualHex)) {
            logPrintf("[OTA] SHA-256 mismatch! expected=%s actual=%s\n",
                      expectedSha256.c_str(), actualHex);
            Update.abort();
            http.end();
            return;
        }
        logPrintln("[OTA] SHA-256 verified OK.");
    }

    if (Update.end(true)) {
        logPrintln("[OTA] Update succeeded! Rebooting to verify...");
        http.end();
        logFlush();
        delay(500);
        ESP.restart();
    } else {
        logPrintf("[OTA] Update.end failed: %s\n", Update.errorString());
        Update.abort();
    }
    http.end();
}

// ============================================================================
// CAPTURE, UPLOAD & HEARTBEAT (T-006 HTTPS + POST-2XX OTA CONFIRMATION)
// ============================================================================
bool captureAndUpload(const String& triggerReason, int distanceMm, int vbatMv) {
    if (!initCamera()) {
        logPrintln("[CAM] Init failed!");
        return false;
    }

    // 3 warm-up frames let outdoor AEC/AWB settle
    for (int i = 0; i < 3; i++) {
        camera_fb_t* warmup = esp_camera_fb_get();
        if (warmup) esp_camera_fb_return(warmup);
        esp_task_wdt_reset();
        delay(80);
    }

    camera_fb_t* fb = esp_camera_fb_get();
    if (!fb) {
        suspendCameraToStandby();
        return false;
    }

    // Tier-1 Edge Daylight Gate: reject pitch-black night frames before Wi-Fi
    if (triggerReason == "bird_perch" && fb->len < MIN_DAYLIGHT_JPEG_LEN) {
        logPrintf("[GATE] Rejecting dark/blank frame (%u bytes < %u)\n",
                  (unsigned)fb->len, (unsigned)MIN_DAYLIGHT_JPEG_LEN);
        esp_camera_fb_return(fb);
        suspendCameraToStandby();
        return false;
    }

    bool ok = false;
    String otaUrl = "";
    if (connectWiFiFast()) {
        WiFiClient plainClient;
        WiFiClientSecure secureClient;
        HTTPClient http;
        String ingestUrl = cfgApiUrl + "/api/v1/ingest";

        if (beginHttpClient(http, plainClient, secureClient, ingestUrl)) {
            http.setTimeout(15000);
            http.addHeader("Content-Type", "image/jpeg");
            http.addHeader("X-Device-Id", cfgDeviceId);
            http.addHeader("X-Api-Key", cfgApiKey);
            http.addHeader("X-Trigger", triggerReason);
            http.addHeader("X-Distance-Mm", String(distanceMm));
            http.addHeader("X-Battery-Mv", String(vbatMv));
            http.addHeader("X-Rssi", String(WiFi.RSSI()));
            http.addHeader("X-Fw-Version", FW_VERSION);

            esp_task_wdt_reset();
            int code = http.POST(fb->buf, fb->len);
            String body = http.getString();
            logPrintf("[UPLOAD] HTTP %d (%u bytes): %s\n", code, (unsigned)fb->len, body.c_str());

            if (code >= 200 && code < 300) {
                ok = true;
                confirmOtaImageIfPending(); // Confirm OTA ONLY after HTTP 2xx succeeds
                rtcLastUploadEpoch = getRtcEpochSec();
                rtcHasUploaded = true;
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

    WiFiClient plainClient;
    WiFiClientSecure secureClient;
    HTTPClient http;
    String hbUrl = cfgApiUrl + "/api/v1/feeder/heartbeat";
    if (!beginHttpClient(http, plainClient, secureClient, hbUrl)) {
        return;
    }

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

    esp_task_wdt_reset();
    int code = http.POST(payload);
    bool snapReq = false;
    String otaUrl = "";
    if (code >= 200 && code < 300) {
        confirmOtaImageIfPending(); // Confirm OTA ONLY after HTTP 2xx succeeds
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
// stays live), runs Wi-Fi setup if unconfigured, serves HTTP preview/upload,
// and supports PING / PROV / SNAP_USB / 'u' / 'r' over D6/D7 & USB-C.
// ============================================================================
#ifdef BENCH_CAM_ONLY
WebServer benchServer(80);

bool postBenchFrame(camera_fb_t* fb, int distanceMm, int& outCode, String& outResp) {
    outCode = -1;
    outResp = "HTTP begin failed";
    if (!fb) return false;

    WiFiClient plainClient;
    WiFiClientSecure secureClient;
    HTTPClient http;
    String ingestUrl = cfgApiUrl + "/api/v1/ingest";
    if (!beginHttpClient(http, plainClient, secureClient, ingestUrl)) {
        return false;
    }

    http.setTimeout(15000);
    http.addHeader("Content-Type", "image/jpeg");
    http.addHeader("X-Device-Id", cfgDeviceId);
    http.addHeader("X-Api-Key", cfgApiKey);
    http.addHeader("X-Trigger", "manual_check");
    http.addHeader("X-Distance-Mm", String(distanceMm));
    http.addHeader("X-Battery-Mv", "4100");
    http.addHeader("X-Rssi", String(WiFi.RSSI()));
    http.addHeader("X-Fw-Version", FW_VERSION);

    esp_task_wdt_reset();
    outCode = http.POST(fb->buf, fb->len);
    outResp = http.getString();
    http.end();
    return outCode >= 200 && outCode < 300;
}

void runBenchCamOnlyMode() {
    logPrintln("[BENCH] Bare XIAO ESP32-S3 Sense + Camera Mode (No Deep Sleep)");
    if (!loadConfig() || !connectWiFiFast()) {
        logPrintln("[BENCH] Wi-Fi not configured yet -> starting Dual BLE + SoftAP setup...");
        runBleProvisioningMode();
        return;
    }

    if (!initCamera()) {
        logPrintln("[BENCH] ERROR: Camera init failed! Check Sense board B2B connector seating. Will retry every 5s while keeping USB commands live.");
    }

    // Advertise feeder automatically on local Wi-Fi via mDNS (_avianlens._tcp) for 1-tap iOS discovery
    String mdnsHost = cfgDeviceId.length() > 0 ? cfgDeviceId : (String("avianlens-") + getShortMacSuffix());
    mdnsHost.toLowerCase();
    if (MDNS.begin(mdnsHost.c_str())) {
        MDNS.addService("avianlens", "tcp", 80);
        MDNS.addServiceTxt("avianlens", "tcp", "device_id", cfgDeviceId.c_str());
        MDNS.addServiceTxt("avianlens", "tcp", "api_url", cfgApiUrl.c_str());
        MDNS.addServiceTxt("avianlens", "tcp", "fw", FW_VERSION);
        MDNS.addServiceTxt("avianlens", "tcp", "live", "1");
        logPrintln("[MDNS] Advertising " + mdnsHost + ".local (_avianlens._tcp:80)");
    }

    logPrintln("============================================================");
    logPrintln("[BENCH] READY! Open in browser: http://" + WiFi.localIP().toString() + "/ (or http://" + mdnsHost + ".local/)");
    logPrintln("[BENCH] Serial commands (D6/D7 UART0 & USB-C): 'u'=Upload, 'r'=Wipe Wi-Fi, PING, SNAP_USB, PROV:<json>");
    logPrintln("============================================================");

    benchServer.on("/", HTTP_GET, []() {
        String html =
            "<!doctype html><html><head><meta name='viewport' content='width=device-width,initial-scale=1'>"
            "<title>AvianLens Bench Camera</title><style>body{font-family:-apple-system,sans-serif;max-width:680px;margin:16px auto;padding:12px;background:#F5F5F0}"
            "img{width:100%;border-radius:10px;background:#111}button{padding:12px 16px;margin:8px 6px 8px 0;border:0;border-radius:8px;font-weight:700;cursor:pointer;color:#fff;background:#D95D39}"
            ".sec{background:#2E3136}</style></head><body>"
            "<h2>AvianLens S3 — Bench Camera & 220mm Focus Test</h2>"
            "<img id='v' src='/snap'><br>"
            "<button onclick='document.getElementById(\"v\").src=\"/snap?t=\"+Date.now()'>Refresh Preview</button>"
            "<button class='sec' onclick='fetch(\"/upload\",{method:\"POST\"}).then(r=>r.text()).then(t=>document.getElementById(\"out\").textContent=t)'>Upload to Backend & Classify</button>"
            "<button class='sec' onclick='setInterval(()=>{document.getElementById(\"v\").src=\"/snap?t=\"+Date.now()},1200)'>Auto-Refresh (Focus Mode)</button>"
            "<pre id='out'>IP: " + WiFi.localIP().toString() + " | RSSI: " + String(WiFi.RSSI()) + " dBm | Target API: " + cfgApiUrl + "</pre>"
            "</body></html>";
        benchServer.send(200, "text/html", html);
    });

    benchServer.on("/info", HTTP_GET, []() {
        JsonDocument info;
        info["device_id"] = cfgDeviceId;
        info["fw_version"] = FW_VERSION;
        info["ip"] = WiFi.localIP().toString();
        info["rssi"] = WiFi.RSSI();
        info["api_url"] = cfgApiUrl;
        info["live_feed"] = true;
        info["snap_path"] = "/snap";
        info["upload_path"] = "/upload";
        String out;
        serializeJson(info, out);
        benchServer.sendHeader("Cache-Control", "no-store");
        benchServer.send(200, "application/json", out);
    });

    benchServer.on("/snap", HTTP_GET, []() {
        if (!gCameraInitialized && !initCamera()) {
            benchServer.send(503, "text/plain", "Camera not initialized");
            return;
        }
        camera_fb_t* fb = esp_camera_fb_get();
        if (!fb) { benchServer.send(500, "text/plain", "Camera capture failed"); return; }
        benchServer.sendHeader("Cache-Control", "no-store");
        benchServer.send_P(200, "image/jpeg", (const char*)fb->buf, fb->len);
        esp_camera_fb_return(fb);
    });

    benchServer.on("/upload", HTTP_POST, []() {
        if (!gCameraInitialized && !initCamera()) {
            benchServer.send(503, "text/plain", "Camera not initialized");
            return;
        }
        camera_fb_t* fb = esp_camera_fb_get();
        if (!fb) { benchServer.send(500, "text/plain", "Camera capture failed"); return; }
        int code = -1;
        String resp;
        postBenchFrame(fb, 220, code, resp);
        esp_camera_fb_return(fb);
        benchServer.send(200, "text/plain", "HTTP " + String(code) + ": " + resp);
    });

    benchServer.begin();
    unsigned long lastCamRetryMs = millis();
    while (true) {
        esp_task_wdt_reset();
        benchServer.handleClient();

        if (!gCameraInitialized && millis() - lastCamRetryMs >= 5000UL) {
            lastCamRetryMs = millis();
            if (initCamera()) {
                logPrintln("[BENCH] Camera initialized on retry!");
            }
        }

        bool uploadRequested = false;
        pollSerialCommands(false, true, &uploadRequested);
        if (uploadRequested) {
            if (!gCameraInitialized && !initCamera()) {
                logPrintln("[BENCH UPLOAD] Camera not initialized.");
            } else {
                camera_fb_t* fb = esp_camera_fb_get();
                if (fb) {
                    int code = -1;
                    String resp;
                    postBenchFrame(fb, 220, code, resp);
                    logPrintf("[BENCH UPLOAD] HTTP %d: %s\n", code, resp.c_str());
                    esp_camera_fb_return(fb);
                } else {
                    logPrintln("[BENCH UPLOAD] Camera capture failed.");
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
    if (!loadConfig() || !connectWiFiFast()) {
        logPrintln("[FOCUS CAL] Wi-Fi not configured -> starting provisioning...");
        runBleProvisioningMode();
        return;
    }
    if (!initCamera()) {
        logPrintln("[FOCUS CAL] ERROR: Camera init failed! Retrying every 5s...");
    }
    logPrintln("[FOCUS CAL] Open http://" + WiFi.localIP().toString() + "/snap in browser to focus lens @ 220mm");
    calServer.on("/snap", HTTP_GET, []() {
        if (!gCameraInitialized && !initCamera()) {
            calServer.send(503, "text/plain", "Camera not initialized");
            return;
        }
        camera_fb_t* fb = esp_camera_fb_get();
        if (!fb) { calServer.send(500, "text/plain", "Camera fail"); return; }
        calServer.sendHeader("Refresh", "1");
        calServer.send_P(200, "image/jpeg", (const char*)fb->buf, fb->len);
        esp_camera_fb_return(fb);
    });
    calServer.begin();
    unsigned long lastCamRetryMs = millis();
    while (true) {
        esp_task_wdt_reset();
        calServer.handleClient();
        pollSerialCommands(false, false, nullptr);
        if (!gCameraInitialized && millis() - lastCamRetryMs >= 5000UL) {
            lastCamRetryMs = millis();
            if (initCamera()) {
                logPrintln("[FOCUS CAL] Camera initialized on retry!");
            }
        }
        delay(5);
    }
}
#endif

// ============================================================================
// MAIN BOOT STATE MACHINE
// ============================================================================
void setup() {
    initSerialStreams();
    delay(80);
    rtcBootCount++;

    // Initialize Task Watchdog Timer (45 s panic timeout) (T-008)
    esp_task_wdt_init(WDT_TIMEOUT_SEC, true);
    esp_task_wdt_add(NULL);

    gpio_hold_dis(PIN_SENS_PWR_EN);
    rtc_gpio_deinit(PIN_REED_PAIR);
    rtc_gpio_deinit(PIN_PIR_WAKE);
    pinMode(PIN_REED_PAIR, INPUT_PULLUP);
    pinMode(PIN_PIR_WAKE, INPUT_PULLDOWN);

    // Brief boot-window serial check for PING / PROV:<json> / SNAP_USB (T-020)
    unsigned long serialWinStart = millis();
    while (millis() - serialWinStart < BOOT_SERIAL_WINDOW_MS) {
        esp_task_wdt_reset();
        pollSerialCommands(false, false, nullptr);
        delay(10);
    }

#ifdef BENCH_CAM_ONLY
    runBenchCamOnlyMode();
    return;
#endif

#ifdef FOCUS_CAL_MODE
    runFocusCalibrationServer();
    return;
#endif

    esp_sleep_wakeup_cause_t wakeCause = esp_sleep_get_wakeup_cause();

    // 1. Check Magnetic Reed Switch (3s = BLE Pair, 10s = Factory Reset) (T-008)
    //    Require sustained hold even on ESP_SLEEP_WAKEUP_EXT0 so glitches don't pair.
    if (digitalRead(PIN_REED_PAIR) == LOW) {
        unsigned long holdStart = millis();
        while (digitalRead(PIN_REED_PAIR) == LOW && millis() - holdStart < REED_FACTORY_RESET_MS) {
            esp_task_wdt_reset();
            delay(50);
        }
        unsigned long held = millis() - holdStart;
        if (held >= REED_FACTORY_RESET_MS) {
            factoryResetNvs();
            runBleProvisioningMode();
            return;
        } else if (held >= REED_PROVISION_HOLD_MS) {
            runBleProvisioningMode();
            return;
        } else if (wakeCause == ESP_SLEEP_WAKEUP_EXT0) {
            logPrintln("[REED] Momentary EXT0 glitch (< 3s hold); returning to deep sleep.");
            goToDeepSleep(HEARTBEAT_SLEEP_SEC);
            return;
        }
    } else if (wakeCause == ESP_SLEEP_WAKEUP_EXT0) {
        logPrintln("[REED] Momentary EXT0 glitch (pin already HIGH); returning to deep sleep.");
        goToDeepSleep(HEARTBEAT_SLEEP_SEC);
        return;
    }

    if (!loadConfig()) {
        runBleProvisioningMode();
        return;
    }

    // 2. Power sensor rail -> Read VBAT + check low-battery cutoff (T-008)
    setSensorPower(true);
    int vbatMv = readBatteryMillivolts();
    if (avianlens::shouldEnterLowBatteryMode(vbatMv, LOW_VBAT_VALID_MIN_MV, LOW_VBAT_CUTOFF_MV)) {
        logPrintf("[POWER] Low battery (%d mV < %d mV) — skipping camera/Wi-Fi/OTA, sleeping %u s\n",
                  vbatMv, LOW_VBAT_CUTOFF_MV, (unsigned)LOW_VBAT_SLEEP_SEC);
        setSensorPower(false);
        if (wakeCause == ESP_SLEEP_WAKEUP_UNDEFINED) {
            ensureCameraStandbyBeforeSleep();
        }
        goToDeepSleep(LOW_VBAT_SLEEP_SEC);
        return;
    }

    // 3. Timed Heartbeat Wake (30 min) -> Telemetry + Remote Check + OTA
    if (wakeCause == ESP_SLEEP_WAKEUP_TIMER) {
        setSensorPower(false);
        runHeartbeat(vbatMv);
        uint32_t nextSleep = avianlens::computeWifiBackoffSleepSec(
            rtcWifiFailCount, HEARTBEAT_SLEEP_SEC, MAX_BACKOFF_SLEEP_SEC);
        goToDeepSleep(nextSleep);
        return;
    }

    // 4. PIR Motion Wake -> Enforce Real RTC Hardware Cooldown + VL53L1X Perch Gate
    int64_t nowSec = getRtcEpochSec();
    if (wakeCause == ESP_SLEEP_WAKEUP_EXT1 &&
        avianlens::isCooldownActive(nowSec, rtcLastUploadEpoch, rtcHasUploaded, rtcCooldownSec)) {
        logPrintln("[GATE] Hardware cooldown active. Skipping.");
        setSensorPower(false);
        goToDeepSleep(HEARTBEAT_SLEEP_SEC);
        return;
    }

    int distMm = measurePerchDistanceMm();
    setSensorPower(false); // Done with ToF & VBAT divider -> cut power immediately!
    logPrintf("[TOF] Median perch distance = %d mm (VBAT = %d mV)\n", distMm, vbatMv);

    if (wakeCause == ESP_SLEEP_WAKEUP_EXT1) {
        if (distMm < MIN_PERCH_MM || distMm > MAX_PERCH_MM) {
            logPrintln("[GATE] Outside perch zone (wind/rain/background). Sleeping.");
            goToDeepSleep(HEARTBEAT_SLEEP_SEC);
            return;
        }
    }

    // 5. Capture & Upload Frame
    String reason = (wakeCause == ESP_SLEEP_WAKEUP_EXT1) ? "bird_perch" : "boot_test";
    captureAndUpload(reason, distMm, vbatMv);

    if (wakeCause == ESP_SLEEP_WAKEUP_UNDEFINED) {
        ensureCameraStandbyBeforeSleep();
    }
    goToDeepSleep(HEARTBEAT_SLEEP_SEC);
}

void loop() {
    // Deep-sleep architecture executes entirely inside setup()
}
