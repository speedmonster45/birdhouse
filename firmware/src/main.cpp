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
#include <memory>

// Give Arduino loopTask 16 KB stack (up from 8 KB default) so nested HTTPS TLS
// handshakes during over-the-internet OTA downloads never trip the stack canary!
SET_LOOP_TASK_STACK_SIZE(16 * 1024);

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
RTC_DATA_ATTR int      rtcPrevVbatMv       = -1;
RTC_DATA_ATTR bool     rtcSolarCharging    = false;
RTC_DATA_ATTR uint8_t  rtcOtaCrashGuard    = 0;

Preferences prefs;
#if USE_VL53L1X
VL53L1X tof;
#else
VL53L0X tof;
#endif

// Runtime NVS Configuration
String cfgSsid, cfgPass, cfgApiUrl, cfgApiKey, cfgDeviceId;

// Hardware lifecycle state (per-boot)
static bool gI2cStarted              = false;
static bool gCameraInitialized       = false;
static bool gCameraSuspendedThisBoot = false;
static bool gTofInitialized          = false;
static bool gLiveServerStarted       = false;
static bool gMdnsStarted             = false;
static unsigned long gLastLiveClientMs = 0;
static int  gLiveTofMm               = -1;
static int  gLastUploadHttpCode      = 0;
static char gLastUploadLabel[16]     = "WAIT";
static volatile uint8_t gLastWifiReason = 0;
static volatile bool gSuppressWifiLeave = false;

static const char* wifiAuthModeName(wifi_auth_mode_t m) {
    switch (m) {
        case WIFI_AUTH_OPEN:            return "OPEN";
        case WIFI_AUTH_WEP:             return "WEP";
        case WIFI_AUTH_WPA_PSK:         return "WPA";
        case WIFI_AUTH_WPA2_PSK:        return "WPA2";
        case WIFI_AUTH_WPA_WPA2_PSK:    return "WPA/WPA2";
        case WIFI_AUTH_WPA2_ENTERPRISE: return "802.1X-ENT";
        case WIFI_AUTH_WPA3_PSK:        return "WPA3";
        case WIFI_AUTH_WPA2_WPA3_PSK:   return "WPA2/WPA3";
        case WIFI_AUTH_WAPI_PSK:        return "WAPI";
        default:                        return "OTHER";
    }
}

static const char* wifiReasonShort(uint8_t r) {
    switch (r) {
        case 0:   return "JOINING...";
        case 2:
        case 15:
        case 202:
        case 204: return "BAD PASS";
        case 201: return "NO AP 2.4G";
        case 205: return "CONN FAIL";
        case 23:
        case 210: return "SEC/802.1X";
        case 200: return "BEACON TMO";
        default:  return "ERR";
    }
}

void logPrintf(const char* fmt, ...);

static void onWifiEvent(WiFiEvent_t event, WiFiEventInfo_t info) {
    if (event == ARDUINO_EVENT_WIFI_STA_GOT_IP) {
        gLastWifiReason = 0;
    } else if (event == ARDUINO_EVENT_WIFI_STA_DISCONNECTED) {
        uint8_t r = info.wifi_sta_disconnected.reason;
        if (r == 8 && gSuppressWifiLeave) return; // Ignore intentional WiFi.disconnect()
        gLastWifiReason = r;
        logPrintf("[WIFI] Disconnected: reason=%u (%s)\n", (unsigned)r, wifiReasonShort(r));
    }
}

struct BatteryTelemetry {
    int rawD3Mv;
    int vbatMv;
    bool valid;
    int pct;
    bool solarCharging;
};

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
BatteryTelemetry readBatteryTelemetry();
bool ensureI2cStarted();
bool connectWiFiFast(int maxRetriesOverride = -1);
bool captureAndUpload(const String& triggerReason, int distanceMm, int vbatMv);
void runHeartbeat(int vbatMv);
void runBleProvisioningMode();

// ============================================================================
// DUAL-STREAM SERIAL LOGGING & HEADER-PIN UART0 INITIALIZATION (T-020)
// ============================================================================
void initSerialStreams() {
#if HAS_DUAL_SERIAL
    Serial.begin(USB_PIN_BAUD);
    Serial.setTxTimeoutMs(0); // Never block standalone battery/solar boot without USB host
    Serial0.begin(USB_PIN_BAUD, SERIAL_8N1, PIN_UART_RX, PIN_UART_TX);
#elif defined(USB_ROUTE_VIA_PINS) && USB_ROUTE_VIA_PINS
    Serial.begin(USB_PIN_BAUD, SERIAL_8N1, PIN_UART_RX, PIN_UART_TX);
#else
    Serial.begin(USB_PIN_BAUD);
#if defined(ARDUINO_USB_CDC_ON_BOOT) && ARDUINO_USB_CDC_ON_BOOT
    Serial.setTxTimeoutMs(0);
#endif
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

bool ensureI2cStarted() {
    if (!gI2cStarted) {
        Wire.begin(PIN_I2C_SDA, PIN_I2C_SCL);
        Wire.setClock(100000); // 100 kHz for rock-solid breadboard & shared VL53L1X + SSD1306 bus
        gI2cStarted = true;
    }
    return true;
}

BatteryTelemetry readBatteryTelemetry() {
    // Assumes sensor power rail (if switched) is ON
    analogReadResolution(12);
    analogSetPinAttenuation(PIN_VBAT_ADC, ADC_11db);
    uint32_t sum = 0;
    for (int i = 0; i < 8; i++) {
        sum += analogReadMilliVolts(PIN_VBAT_ADC);
        delay(2);
    }
    int rawD3 = (int)(sum / 8);
    int vbat  = rawD3 * 2; // 100k / 100k 2:1 divider (BAT+ -> 100k -> D3 -> 100k -> GND)
    bool valid = (vbat >= 2800 && vbat <= 4450);
    int pct = valid ? constrain((vbat - 3300) * 100 / 900, 0, 100) : 0;

    if (valid) {
        if (rtcPrevVbatMv > 0 && (vbat - rtcPrevVbatMv) >= 10) {
            rtcSolarCharging = true;
        } else if (vbat >= 4120) {
            rtcSolarCharging = true;
        } else if (rtcPrevVbatMv > 0 && (rtcPrevVbatMv - vbat) >= 15) {
            rtcSolarCharging = false;
        }
        rtcPrevVbatMv = vbat;
    } else {
        rtcSolarCharging = false;
    }

    BatteryTelemetry out;
    out.rawD3Mv       = rawD3;
    out.vbatMv        = vbat;
    out.valid         = valid;
    out.pct           = pct;
    out.solarCharging = rtcSolarCharging;
    return out;
}

int readBatteryMillivolts() {
    return readBatteryTelemetry().vbatMv;
}

void formatBatteryAndSolarLines(const BatteryTelemetry& bt,
                                char* batLine, size_t batSize,
                                char* solarLine, size_t solarSize) {
    if (bt.valid) {
        snprintf(batLine, batSize, "BAT:%d.%02dV (%d%%)",
                 bt.vbatMv / 1000, (bt.vbatMv % 1000) / 10, bt.pct);
        snprintf(solarLine, solarSize, "SOLAR:%s",
                 bt.solarCharging ? "CHARGING" : "STANDBY");
    } else {
        snprintf(batLine, batSize, "BAT:NODIV D3:%d.%02dV",
                 bt.rawD3Mv / 1000, (bt.rawD3Mv % 1000) / 10);
        snprintf(solarLine, solarSize, "SOLAR:CHECK D3 MID");
    }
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

    if (line == "OTA_CHECK") {
        rtcOtaCrashGuard = 0;
        port.print("<<OTA_CHECKING>>\n");
        port.flush();
        BatteryTelemetry bt = readBatteryTelemetry();
        runHeartbeat(bt.valid ? bt.vbatMv : 0);
        return;
    }

    if (line == "STATUS" || line == "WIFI_DIAG") {
        BatteryTelemetry bt = readBatteryTelemetry();
        port.printf("<<STATUS fw=%s dev=%s ssid=\"%s\" pass_len=%u>>\n",
                    FW_VERSION_FULL,
                    cfgDeviceId.c_str(),
                    cfgSsid.c_str(),
                    (unsigned)cfgPass.length());
        delay(5);
        port.printf("<<NET api=%s wifi=%d ip=%s rssi=%d reason=%u(%s)>>\n",
                    cfgApiUrl.c_str(),
                    (int)WiFi.status(),
                    WiFi.localIP().toString().c_str(),
                    (int)WiFi.RSSI(),
                    (unsigned)gLastWifiReason,
                    wifiReasonShort(gLastWifiReason));
        delay(5);
        port.printf("<<HW cam=%d tof=%d d3=%dmV vbat=%dmV>>\n",
                    gCameraInitialized ? 1 : 0,
                    gLiveTofMm,
                    bt.rawD3Mv,
                    bt.vbatMv);
        if (line == "WIFI_DIAG") {
            gSuppressWifiLeave = true;
            WiFi.disconnect(false);
            delay(80);
            gSuppressWifiLeave = false;
            int n = WiFi.scanNetworks(false, true, false, 200);
            port.printf("<<WIFI_SCAN count=%d>>\n", n);
            for (int i = 0; i < n; i++) {
                String s = WiFi.SSID(i);
                if (s == cfgSsid || i < 12) {
                    port.printf("  [%s] ch=%d rssi=%d auth=%s%s\n",
                                s.c_str(),
                                (int)WiFi.channel(i),
                                (int)WiFi.RSSI(i),
                                wifiAuthModeName(WiFi.encryptionType(i)),
                                (s == cfgSsid) ? "  <-- TARGET" : "");
                }
            }
            WiFi.scanDelete();
        }
        port.flush();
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
// Forward declarations for optional 0.96" SSD1306 OLED (auto-detected at 0x3C/0x3D)
static bool initBenchOled();
static void oledPlayBirdSplash();
static void oledShowStatus(const char* l2, const char* l3, const char* l4, const char* l5,
                           const char* l6 = nullptr, const char* l7 = nullptr);
static void oledSleepOff();

void goToDeepSleep(uint32_t sleepSec) {
    oledSleepOff();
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
    setSensorPower(true);
    BatteryTelemetry bt = readBatteryTelemetry();
    char batLine[24], solarLine[24];
    formatBatteryAndSolarLines(bt, batLine, sizeof(batLine), solarLine, sizeof(solarLine));
    oledShowStatus("MODE: WIFI SETUP", "BLE/AP: BIRD-2026", "OPEN AVIANLENS APP",
                   batLine, solarLine, "NO MAG NEEDED");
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
        "<input name='api_url' type='url' autocapitalize='none' autocorrect='off' spellcheck='false' placeholder='Backend URL (" DEFAULT_API_URL ")' value='" DEFAULT_API_URL "' required>"
        "<input name='api_key' autocapitalize='none' autocorrect='off' spellcheck='false' placeholder='Feeder API Key' value='"
#if !DEEP_SLEEP_ENABLED
        "dev-feeder-key"
#endif
        "' required>"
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
#if !DEEP_SLEEP_ENABLED || defined(BENCH_CAM_ONLY)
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
    ensureI2cStarted();
    tof.setTimeout(300);

    if (!gTofInitialized) {
        static bool sLoggedTofFail = false;
        if (!tof.init()) {
            if (!sLoggedTofFail) {
                logPrintln("[TOF] Init failed! (will silently retry in background)");
                sLoggedTofFail = true;
            }
            return -1;
        }
        sLoggedTofFail = false;
#if USE_VL53L1X
        // Narrow 4x4 SPAD ROI strictly focused on perch centerline (sunlight-resistant Short mode)
        tof.setDistanceMode(VL53L1X::Short);
        tof.setROISize(4, 4);
        tof.setROICenter(199);
        tof.setMeasurementTimingBudget(33000);
#else
        tof.setMeasurementTimingBudget(33000);
#endif
        gTofInitialized = true;
    }

    int validSamples[3];
    size_t validCount = 0;

#if USE_VL53L1X
    for (int i = 0; i < 3; i++) {
        uint16_t reading = tof.readSingle(true);
        if (tof.timeoutOccurred()) {
            gTofInitialized = false;
            break;
        }
        if (tof.ranging_data.range_status == VL53L1X::RangeValid) {
            validSamples[validCount++] = (int)reading;
        }
        esp_task_wdt_reset();
        delay(10);
    }
#else
    for (int i = 0; i < 3; i++) {
        uint16_t reading = tof.readRangeSingleMillimeters();
        if (tof.timeoutOccurred()) {
            gTofInitialized = false;
            break;
        }
        if (reading < 8190) {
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
bool connectWiFiFast(int maxRetriesOverride) {
    if (WiFi.status() == WL_CONNECTED) return true;
    WiFi.mode(WIFI_STA);
    WiFi.setSleep(false);
    WiFi.setAutoReconnect(false);
    WiFi.setMinSecurity(WIFI_AUTH_OPEN);

    const int maxRetries = (maxRetriesOverride > 0) ? maxRetriesOverride : MAX_WIFI_RETRIES;
    for (int attempt = 0; attempt < maxRetries; attempt++) {
        gLastWifiReason = 0;
        logPrintf("[WIFI] Connecting to SSID=\"%s\" (pass_len=%u, attempt %d/%d)...\n",
                  cfgSsid.c_str(), (unsigned)cfgPass.length(), attempt + 1, maxRetries);
        const char* passArg = (cfgPass.length() > 0) ? cfgPass.c_str() : nullptr;
        if (attempt == 0 && rtcHasWifiCache && rtcCachedChannel > 0) {
            WiFi.begin(cfgSsid.c_str(), passArg, rtcCachedChannel, rtcCachedBssid, true);
        } else {
            WiFi.begin(cfgSsid.c_str(), passArg);
        }

        unsigned long t0 = millis();
        while (WiFi.status() != WL_CONNECTED && millis() - t0 < WIFI_CONNECT_TIMEOUT) {
            esp_task_wdt_reset();
            delay(100);
        }

        if (WiFi.status() == WL_CONNECTED) {
            rtcWifiFailCount = 0;
            gLastWifiReason = 0;
            const uint8_t* bssid = WiFi.BSSID();
            int32_t channel = WiFi.channel();
            if (bssid != nullptr && channel > 0) {
                memcpy(rtcCachedBssid, bssid, 6);
                rtcCachedChannel = channel;
                rtcHasWifiCache = true;
            } else {
                rtcHasWifiCache = false;
            }
            logPrintf("[WIFI] Connected! IP=%s RSSI=%d dBm ch=%d\n",
                      WiFi.localIP().toString().c_str(), (int)WiFi.RSSI(), (int)WiFi.channel());
            return true;
        }
        logPrintf("[WIFI] Failed (status=%d, reason=%u %s)\n",
                  (int)WiFi.status(), (unsigned)gLastWifiReason, wifiReasonShort(gLastWifiReason));
        gSuppressWifiLeave = true;
        WiFi.disconnect(false);
        delay(50);
        gSuppressWifiLeave = false;
        rtcHasWifiCache = false;
        if (attempt < maxRetries - 1) {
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
    rtcOtaCrashGuard = 0;
    const esp_partition_t* running = esp_ota_get_running_partition();
    esp_ota_img_states_t otaState;
    if (esp_ota_get_state_partition(running, &otaState) == ESP_OK) {
        if (otaState == ESP_OTA_IMG_PENDING_VERIFY) {
            logPrintln("[OTA] Marking new firmware VALID (canceling rollback).");
            esp_ota_mark_app_valid_cancel_rollback();
        }
    }
}

static void stopMdnsAndLiveServer();

void performOtaUpdate(const String& rawOtaUrl) {
    std::string resolvedStd = avianlens::resolveRelativeUrl(cfgApiUrl.c_str(), rawOtaUrl.c_str());
    if (!avianlens::isValidHttpUrl(resolvedStd)) {
        if (!resolvedStd.empty()) {
            logPrintln("[OTA] Ignoring invalid OTA URL: " + String(resolvedStd.c_str()));
        }
        return;
    }

    if (rtcOtaCrashGuard >= 2) {
        logPrintln("[OTA] Skipping OTA after repeated unexpected resets (reset guard on next manual OTA_CHECK).");
        return;
    }
    rtcOtaCrashGuard++;

    String otaUrl(resolvedStd.c_str());
    logPrintln("[OTA] Downloading firmware from: " + otaUrl);
    oledShowStatus("OTA UPDATE!", "DOWNLOADING FW...", "DO NOT UNPLUG", FW_VERSION_FULL);
    stopMdnsAndLiveServer();

    // Heap-allocate TLS client, SHA-256 context, and 2 KB stream buffer to keep stack minimal
    std::unique_ptr<WiFiClient> plainClient(new (std::nothrow) WiFiClient());
    std::unique_ptr<WiFiClientSecure> secureClient(new (std::nothrow) WiFiClientSecure());
    std::unique_ptr<HTTPClient> http(new (std::nothrow) HTTPClient());
    std::unique_ptr<uint8_t[]> buf(new (std::nothrow) uint8_t[2048]);
    std::unique_ptr<mbedtls_sha256_context> shaCtx(new (std::nothrow) mbedtls_sha256_context());
    if (!plainClient || !secureClient || !http || !buf || !shaCtx) {
        logPrintln("[OTA] Heap allocation failed!");
        return;
    }

    if (!beginHttpClient(*http, *plainClient, *secureClient, otaUrl)) {
        logPrintln("[OTA] HTTP client begin failed.");
        return;
    }

    http->setTimeout(30000);
    http->setFollowRedirects(HTTPC_STRICT_FOLLOW_REDIRECTS);
    http->setRedirectLimit(5);

    const char* headerKeys[] = {"X-Firmware-SHA256"};
    http->collectHeaders(headerKeys, 1);

    // Only attach X-Api-Key when OTA URL shares origin with configured backend API
    if (avianlens::urlsShareOrigin(resolvedStd, cfgApiUrl.c_str())) {
        http->addHeader("X-Api-Key", cfgApiKey);
    }

    esp_task_wdt_reset();
    int code = http->GET();
    if (code != 200) {
        logPrintf("[OTA] Download failed: HTTP %d\n", code);
        char errLine[24];
        snprintf(errLine, sizeof(errLine), "OTA HTTP ERR %d", code);
        oledShowStatus("OTA FAILED", errLine, "KEEPING CURRENT FW", FW_VERSION_FULL);
        http->end();
        rtcOtaCrashGuard = 0;
        delay(1500);
        return;
    }

    int totalLen = http->getSize();
    if (totalLen <= 0) {
        logPrintf("[OTA] Invalid Content-Length: %d\n", totalLen);
        http->end();
        rtcOtaCrashGuard = 0;
        return;
    }

    String expectedSha256 = http->header("X-Firmware-SHA256");
    expectedSha256.trim();

    if (!Update.begin((size_t)totalLen)) {
        logPrintf("[OTA] Update.begin(%d) failed: %s\n", totalLen, Update.errorString());
        http->end();
        rtcOtaCrashGuard = 0;
        return;
    }

    mbedtls_sha256_init(shaCtx.get());
    mbedtls_sha256_starts_ret(shaCtx.get(), 0);

    WiFiClient* stream = http->getStreamPtr();
    size_t written = 0;
    bool streamError = false;
    unsigned long lastDataMs = millis();
    int lastShownPct = -10;

    while (written < (size_t)totalLen) {
        esp_task_wdt_reset();
        size_t avail = stream ? (size_t)stream->available() : 0;
        if (avail == 0) {
            if (!http->connected() || (millis() - lastDataMs > 15000UL)) {
                streamError = true;
                break;
            }
            delay(10);
            continue;
        }

        size_t toRead = avail < 2048U ? avail : 2048U;
        size_t remaining = (size_t)totalLen - written;
        if (toRead > remaining) toRead = remaining;

        int n = stream->readBytes(buf.get(), toRead);
        if (n <= 0) {
            streamError = true;
            break;
        }
        lastDataMs = millis();

        if (Update.write(buf.get(), (size_t)n) != (size_t)n) {
            streamError = true;
            break;
        }
        mbedtls_sha256_update_ret(shaCtx.get(), buf.get(), (size_t)n);
        written += (size_t)n;

        int pct = (int)((written * 100ULL) / (size_t)totalLen);
        if (pct >= lastShownPct + 10 || pct == 100) {
            lastShownPct = pct;
            logPrintf("[OTA] Flashing %d%% (%u/%d bytes)\n", pct, (unsigned)written, totalLen);
            char pLine[24];
            snprintf(pLine, sizeof(pLine), "FLASHING: %3d%%", pct);
            oledShowStatus("OTA UPDATE!", pLine, "DO NOT UNPLUG", "VERIFYING SHA256");
        }
    }

    unsigned char digest[32];
    mbedtls_sha256_finish_ret(shaCtx.get(), digest);
    mbedtls_sha256_free(shaCtx.get());

    if (streamError || written != (size_t)totalLen) {
        logPrintf("[OTA] Stream/write error (%u/%d bytes): %s\n",
                  (unsigned)written, totalLen, Update.errorString());
        oledShowStatus("OTA FAILED", "STREAM INTERRUPTED", "ROLLBACK SAFE", FW_VERSION_FULL);
        Update.abort();
        http->end();
        rtcOtaCrashGuard = 0;
        delay(1500);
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
            oledShowStatus("OTA REJECTED", "SHA-256 MISMATCH!", "ROLLBACK SAFE", FW_VERSION_FULL);
            Update.abort();
            http->end();
            rtcOtaCrashGuard = 0;
            delay(2000);
            return;
        }
        logPrintln("[OTA] SHA-256 verified OK.");
    }

    if (Update.end(true)) {
        rtcOtaCrashGuard = 0;
        logPrintln("[OTA] Update succeeded! Rebooting to verify...");
        oledShowStatus("OTA COMPLETE!", "SHA-256 VERIFIED", "REBOOTING NOW...", "AUTO-ROLLBACK ARMED");
        http->end();
        logFlush();
        delay(800);
        ESP.restart();
    } else {
        logPrintf("[OTA] Update.end failed: %s\n", Update.errorString());
        oledShowStatus("OTA FAILED", "FLASH COMMIT ERR", "KEEPING CURRENT FW", FW_VERSION_FULL);
        Update.abort();
        rtcOtaCrashGuard = 0;
        delay(1500);
    }
    http->end();
}

// ============================================================================
// CAPTURE, UPLOAD & HEARTBEAT (T-006 HTTPS + RENDER COLD-START RETRY)
// ============================================================================
static void setUploadStatusLabel(int httpCode, const char* fallbackLabel = nullptr) {
    gLastUploadHttpCode = httpCode;
    if (fallbackLabel) {
        snprintf(gLastUploadLabel, sizeof(gLastUploadLabel), "%s", fallbackLabel);
    } else if (httpCode >= 200 && httpCode < 300) {
        snprintf(gLastUploadLabel, sizeof(gLastUploadLabel), "OK %d", httpCode);
    } else if (httpCode == 401 || httpCode == 403) {
        snprintf(gLastUploadLabel, sizeof(gLastUploadLabel), "KEY %d", httpCode);
    } else if (httpCode > 0) {
        snprintf(gLastUploadLabel, sizeof(gLastUploadLabel), "HTTP %d", httpCode);
    } else {
        snprintf(gLastUploadLabel, sizeof(gLastUploadLabel), "TIMEOUT");
    }
}

// Wakes a sleeping Render Free Tier container with a lightweight /health ping
static void warmUpCloudBackend() {
    if (WiFi.status() != WL_CONNECTED || cfgApiUrl.length() == 0) return;
    WiFiClient plainClient;
    WiFiClientSecure secureClient;
    HTTPClient http;
    String healthUrl = cfgApiUrl + "/health";
    if (!beginHttpClient(http, plainClient, secureClient, healthUrl)) return;
    http.setTimeout(15000);
    esp_task_wdt_reset();
    int code = http.GET();
    logPrintf("[CLOUD] Wake-up /health -> HTTP %d\n", code);
    http.end();
    esp_task_wdt_reset();
}

bool postFrameToBackend(camera_fb_t* fb,
                        const String& triggerReason,
                        int distanceMm,
                        int vbatMv,
                        int& outCode,
                        String& outBody,
                        String* outOtaUrl = nullptr) {
    outCode = -1;
    outBody = "HTTP begin failed";
    if (!fb) {
        setUploadStatusLabel(-1, "NO FB");
        return false;
    }
    if (WiFi.status() != WL_CONNECTED && !connectWiFiFast()) {
        setUploadStatusLabel(-1, "NO WIFI");
        outBody = "Wi-Fi not connected";
        return false;
    }

    String ingestUrl = cfgApiUrl + "/api/v1/ingest";
    BatteryTelemetry bt = readBatteryTelemetry();
    int reportedMv = bt.valid ? bt.vbatMv : (vbatMv >= 2800 ? vbatMv : 0);
    for (int attempt = 0; attempt < 2; attempt++) {
        std::unique_ptr<WiFiClient> plainClient(new (std::nothrow) WiFiClient());
        std::unique_ptr<WiFiClientSecure> secureClient(new (std::nothrow) WiFiClientSecure());
        std::unique_ptr<HTTPClient> http(new (std::nothrow) HTTPClient());
        if (!plainClient || !secureClient || !http) {
            setUploadStatusLabel(-1, "OOM");
            return false;
        }
        if (!beginHttpClient(*http, *plainClient, *secureClient, ingestUrl)) {
            setUploadStatusLabel(-1, "BAD URL");
            return false;
        }
        http->setTimeout(HTTP_CLOUD_TIMEOUT_MS);
        http->addHeader("Content-Type", "image/jpeg");
        http->addHeader("X-Device-Id", cfgDeviceId);
        http->addHeader("X-Api-Key", cfgApiKey);
        http->addHeader("X-Trigger", triggerReason);
        http->addHeader("X-Distance-Mm", String(distanceMm));
        http->addHeader("X-Battery-Mv", String(reportedMv));
        http->addHeader("X-Battery-Valid", bt.valid ? "1" : "0");
        http->addHeader("X-Solar-Charging", bt.solarCharging ? "1" : "0");
        http->addHeader("X-Raw-D3-Mv", String(bt.rawD3Mv));
        http->addHeader("X-Rssi", String(WiFi.RSSI()));
        http->addHeader("X-Fw-Version", FW_VERSION_FULL);

        esp_task_wdt_reset();
        outCode = http->POST(fb->buf, fb->len);
        outBody = http->getString();
        http->end();
        esp_task_wdt_reset();

        logPrintf("[UPLOAD] Attempt %d -> HTTP %d (%u bytes): %s\n",
                  attempt + 1, outCode, (unsigned)fb->len, outBody.c_str());

        if (outCode >= 200 && outCode < 300) {
            setUploadStatusLabel(outCode);
            confirmOtaImageIfPending(); // Confirm OTA ONLY after HTTP 2xx succeeds
            rtcLastUploadEpoch = getRtcEpochSec();
            rtcHasUploaded = true;
            JsonDocument res;
            if (!deserializeJson(res, outBody)) {
                if (res["cooldown_sec"].is<int>()) {
                    rtcCooldownSec = res["cooldown_sec"].as<uint32_t>();
                }
                if (outOtaUrl && res["ota_url"].is<const char*>()) {
                    *outOtaUrl = res["ota_url"].as<String>();
                }
            }
            return true;
        }

        // Retry once after /health wake-up if Render cold-start timed out or returned 502/503
        if (attempt == 0 && (outCode <= 0 || outCode == 502 || outCode == 503 || outCode == 504)) {
            warmUpCloudBackend();
            continue;
        }
        break;
    }

    setUploadStatusLabel(outCode);
    return false;
}

bool captureAndUpload(const String& triggerReason, int distanceMm, int vbatMv) {
    bool keepCameraAlive = gLiveServerStarted;
    if (!initCamera()) {
        logPrintln("[CAM] Init failed!");
        setUploadStatusLabel(-1, "CAM ERR");
        return false;
    }

    // 3 warm-up frames let outdoor AEC/AWB settle (only when waking cold camera)
    int warmups = keepCameraAlive ? 1 : 3;
    for (int i = 0; i < warmups; i++) {
        camera_fb_t* warmup = esp_camera_fb_get();
        if (warmup) esp_camera_fb_return(warmup);
        esp_task_wdt_reset();
        delay(60);
    }

    camera_fb_t* fb = esp_camera_fb_get();
    if (!fb) {
        setUploadStatusLabel(-1, "FB ERR");
        if (!keepCameraAlive) suspendCameraToStandby();
        return false;
    }

    // Tier-1 Edge Daylight Gate: reject pitch-black night frames before Wi-Fi
    if (triggerReason == "bird_perch" && fb->len < MIN_DAYLIGHT_JPEG_LEN) {
        logPrintf("[GATE] Rejecting dark/blank frame (%u bytes < %u)\n",
                  (unsigned)fb->len, (unsigned)MIN_DAYLIGHT_JPEG_LEN);
        esp_camera_fb_return(fb);
        if (!keepCameraAlive) suspendCameraToStandby();
        return false;
    }

    int code = -1;
    String body;
    String otaUrl = "";
    bool ok = postFrameToBackend(fb, triggerReason, distanceMm, vbatMv, code, body, &otaUrl);

    esp_camera_fb_return(fb);
    if (!keepCameraAlive) {
        suspendCameraToStandby();
    }

    if (otaUrl.length() > 0) {
        performOtaUpdate(otaUrl);
    }
    return ok;
}

void runHeartbeat(int vbatMv) {
    if (!connectWiFiFast()) return;

    BatteryTelemetry bt = readBatteryTelemetry();
    int reportedMv = bt.valid ? bt.vbatMv : (vbatMv >= 2800 ? vbatMv : 0);

    String payload;
    {
        JsonDocument req;
        req["device_id"]      = cfgDeviceId;
        req["battery_mv"]     = reportedMv;
        req["battery_valid"]  = bt.valid;
        req["solar_charging"] = bt.solarCharging;
        req["raw_d3_mv"]      = bt.rawD3Mv;
        req["rssi"]           = WiFi.RSSI();
        req["fw_version"]     = FW_VERSION_FULL;
        req["boot_count"]     = rtcBootCount;
        serializeJson(req, payload);
    }

    String hbUrl = cfgApiUrl + "/api/v1/feeder/heartbeat";
    bool snapReq = false;
    String otaUrl = "";

    for (int attempt = 0; attempt < 2; attempt++) {
        std::unique_ptr<WiFiClient> plainClient(new (std::nothrow) WiFiClient());
        std::unique_ptr<WiFiClientSecure> secureClient(new (std::nothrow) WiFiClientSecure());
        std::unique_ptr<HTTPClient> http(new (std::nothrow) HTTPClient());
        if (!plainClient || !secureClient || !http) {
            return;
        }
        if (!beginHttpClient(*http, *plainClient, *secureClient, hbUrl)) {
            return;
        }
        http->setTimeout(HTTP_CLOUD_TIMEOUT_MS);
        http->addHeader("Content-Type", "application/json");
        http->addHeader("X-Api-Key", cfgApiKey);

        esp_task_wdt_reset();
        int code = http->POST(payload);
        String body = http->getString();
        http->end();
        esp_task_wdt_reset();

        logPrintf("[HEARTBEAT] Attempt %d -> HTTP %d\n", attempt + 1, code);
        if (code >= 200 && code < 300) {
            confirmOtaImageIfPending(); // Confirm OTA ONLY after HTTP 2xx succeeds
            JsonDocument res;
            if (!deserializeJson(res, body)) {
                snapReq = res["snapshot_requested"] | false;
                if (res["cooldown_sec"].is<int>()) {
                    rtcCooldownSec = res["cooldown_sec"].as<uint32_t>();
                }
                if (res["ota_url"].is<const char*>()) {
                    otaUrl = res["ota_url"].as<String>();
                }
            }
            break;
        }
        if (attempt == 0 && (code <= 0 || code == 502 || code == 503 || code == 504)) {
            warmUpCloudBackend();
            continue;
        }
        break;
    }

    if (otaUrl.length() > 0) {
        performOtaUpdate(otaUrl);
    }
    if (snapReq) {
        captureAndUpload("manual_check", 0, vbatMv);
    }
}

// ============================================================================
// UNIFIED LIVE CAMERA + mDNS (_avianlens._tcp:80) + OLED DASHBOARD ENGINE
// Shared across Dev Always-On (-DDEEP_SLEEP_ENABLED=0), Prod Solar Hybrid
// Live Window (-DDEEP_SLEEP_ENABLED=1), and legacy -DBENCH_CAM_ONLY=1.
// ============================================================================
WebServer liveServer(80);

static void startMdnsAndLiveServer() {
    if (WiFi.status() != WL_CONNECTED) return;

    if (!gMdnsStarted) {
        String mdnsHost = cfgDeviceId.length() > 0 ? cfgDeviceId : (String("avianlens-") + getShortMacSuffix());
        mdnsHost.toLowerCase();
        if (MDNS.begin(mdnsHost.c_str())) {
            MDNS.addService("avianlens", "tcp", 80);
            MDNS.addServiceTxt("avianlens", "tcp", "device_id", cfgDeviceId.c_str());
            MDNS.addServiceTxt("avianlens", "tcp", "api_url", cfgApiUrl.c_str());
            MDNS.addServiceTxt("avianlens", "tcp", "fw", FW_VERSION_FULL);
            MDNS.addServiceTxt("avianlens", "tcp", "live", "1");
            gMdnsStarted = true;
            logPrintln("[MDNS] Advertising " + mdnsHost + ".local (_avianlens._tcp:80)");
        }
    }

    if (gLiveServerStarted) return;

    liveServer.on("/", HTTP_GET, []() {
        gLastLiveClientMs = millis();
        String html =
            "<!doctype html><html><head><meta name='viewport' content='width=device-width,initial-scale=1'>"
            "<title>AvianLens Live Camera</title><style>body{font-family:-apple-system,sans-serif;max-width:680px;margin:16px auto;padding:12px;background:#F5F5F0}"
            "img{width:100%;border-radius:10px;background:#111}button{padding:12px 16px;margin:8px 6px 8px 0;border:0;border-radius:8px;font-weight:700;cursor:pointer;color:#fff;background:#D95D39}"
            ".sec{background:#2E3136}</style></head><body>"
            "<h2>AvianLens S3 — Live Feeder Camera</h2>"
            "<img id='v' src='/snap'><br>"
            "<button onclick='document.getElementById(\"v\").src=\"/snap?t=\"+Date.now()'>Refresh Preview</button>"
            "<button class='sec' onclick='fetch(\"/upload\",{method:\"POST\"}).then(r=>r.text()).then(t=>document.getElementById(\"out\").textContent=t)'>Upload to Backend & Classify</button>"
            "<button class='sec' onclick='setInterval(()=>{document.getElementById(\"v\").src=\"/snap?t=\"+Date.now()},1200)'>Auto-Refresh</button>"
            "<pre id='out'>Device: " + cfgDeviceId + " | IP: " + WiFi.localIP().toString() + " | RSSI: " + String(WiFi.RSSI()) + " dBm | API: " + cfgApiUrl + "</pre>"
            "</body></html>";
        liveServer.send(200, "text/html", html);
    });

    liveServer.on("/info", HTTP_GET, []() {
        gLastLiveClientMs = millis();
        BatteryTelemetry bt = readBatteryTelemetry();
        JsonDocument info;
        info["device_id"]          = cfgDeviceId;
        info["fw_version"]         = FW_VERSION_FULL;
        info["ip"]                 = WiFi.localIP().toString();
        info["rssi"]               = WiFi.RSSI();
        info["api_url"]            = cfgApiUrl;
        info["live_feed"]          = true;
        info["snap_path"]          = "/snap";
        info["upload_path"]        = "/upload";
        info["battery_mv"]         = bt.valid ? bt.vbatMv : 0;
        info["battery_pct"]        = bt.pct;
        info["battery_valid"]      = bt.valid;
        info["raw_d3_mv"]          = bt.rawD3Mv;
        info["solar_charging"]     = bt.solarCharging;
        info["deep_sleep_enabled"] = (DEEP_SLEEP_ENABLED != 0);
        String out;
        serializeJson(info, out);
        liveServer.sendHeader("Cache-Control", "no-store");
        liveServer.sendHeader("Access-Control-Allow-Origin", "*");
        liveServer.send(200, "application/json", out);
    });

    liveServer.on("/status", HTTP_GET, []() {
        gLastLiveClientMs = millis();
        BatteryTelemetry bt = readBatteryTelemetry();
        JsonDocument st;
        st["device_id"]          = cfgDeviceId;
        st["ip"]                 = WiFi.localIP().toString();
        st["rssi"]               = WiFi.RSSI();
        st["cam_ok"]             = gCameraInitialized;
        st["tof_mm"]             = gLiveTofMm;
        st["pir"]                = (digitalRead(PIN_PIR_WAKE) == HIGH);
        st["reed_closed"]        = (digitalRead(PIN_REED_PAIR) == LOW);
        st["battery_mv"]         = bt.vbatMv;
        st["raw_d3_mv"]          = bt.rawD3Mv;
        st["battery_valid"]      = bt.valid;
        st["battery_pct"]        = bt.pct;
        st["solar_charging"]     = bt.solarCharging;
        st["last_upload_code"]   = gLastUploadHttpCode;
        st["last_upload_status"] = gLastUploadLabel;
        st["deep_sleep_enabled"] = (DEEP_SLEEP_ENABLED != 0);
        String out;
        serializeJson(st, out);
        liveServer.sendHeader("Cache-Control", "no-store");
        liveServer.sendHeader("Access-Control-Allow-Origin", "*");
        liveServer.send(200, "application/json", out);
    });

    liveServer.on("/snap", HTTP_GET, []() {
        gLastLiveClientMs = millis();
        if (!gCameraInitialized && !initCamera()) {
            liveServer.sendHeader("Access-Control-Allow-Origin", "*");
            liveServer.send(503, "text/plain", "Camera not initialized");
            return;
        }
        camera_fb_t* fb = esp_camera_fb_get();
        if (!fb) {
            liveServer.sendHeader("Access-Control-Allow-Origin", "*");
            liveServer.send(500, "text/plain", "Camera capture failed");
            return;
        }
        liveServer.sendHeader("Cache-Control", "no-store");
        liveServer.sendHeader("Access-Control-Allow-Origin", "*");
        liveServer.send_P(200, "image/jpeg", (const char*)fb->buf, fb->len);
        esp_camera_fb_return(fb);
    });

    liveServer.on("/upload", HTTP_POST, []() {
        gLastLiveClientMs = millis();
        if (!gCameraInitialized && !initCamera()) {
            liveServer.sendHeader("Access-Control-Allow-Origin", "*");
            liveServer.send(503, "text/plain", "Camera not initialized");
            return;
        }
        camera_fb_t* fb = esp_camera_fb_get();
        if (!fb) {
            liveServer.sendHeader("Access-Control-Allow-Origin", "*");
            liveServer.send(500, "text/plain", "Camera capture failed");
            return;
        }
        BatteryTelemetry bt = readBatteryTelemetry();
        int code = -1;
        String resp;
        int dist = gLiveTofMm > 0 ? gLiveTofMm : 220;
        postFrameToBackend(fb, "manual_check", dist, bt.valid ? bt.vbatMv : 0, code, resp);
        esp_camera_fb_return(fb);
        liveServer.sendHeader("Access-Control-Allow-Origin", "*");
        liveServer.send(200, "text/plain", "HTTP " + String(code) + ": " + resp);
    });

    liveServer.on("/ota-check", HTTP_POST, []() {
        gLastLiveClientMs = millis();
        liveServer.sendHeader("Access-Control-Allow-Origin", "*");
        liveServer.send(200, "application/json",
                        String("{\"status\":\"checking\",\"fw_version\":\"") + FW_VERSION_FULL + "\"}");
        BatteryTelemetry bt = readBatteryTelemetry();
        runHeartbeat(bt.valid ? bt.vbatMv : 0);
    });

    liveServer.begin();
    gLiveServerStarted = true;
    gLastLiveClientMs = millis();
    logPrintln("============================================================");
    logPrintln("[LIVE] READY! http://" + WiFi.localIP().toString() + "/ (mDNS: " + cfgDeviceId + ".local)");
    logPrintln("[LIVE] Backend: " + cfgApiUrl + " | Deep Sleep: " + String(DEEP_SLEEP_ENABLED ? "ON (Prod)" : "OFF (Dev Always-On)"));
    logPrintln("============================================================");
}

static void stopMdnsAndLiveServer() {
    if (gLiveServerStarted) {
        liveServer.stop();
        gLiveServerStarted = false;
    }
    if (gMdnsStarted) {
        MDNS.end();
        gMdnsStarted = false;
    }
}

static void renderLiveOledDashboard(const BatteryTelemetry& bt,
                                    int tofMm,
                                    bool pirHigh,
                                    int magnetResetCountdownSec,
                                    int sleepCountdownSec);

// Runs the unified Always-On Live loop (sleepWhenIdle=false for Dev/Bench)
// or Hybrid Live Window (sleepWhenIdle=true for Prod solar deployments).
// Magnet on D1 is ONLY used to reset Wi-Fi & re-pair when held >= 3 seconds!
static void runUnifiedLiveLoop(bool sleepWhenIdle) {
    setSensorPower(true);
    ensureI2cStarted();
    initBenchOled();
    initCamera();

    if (WiFi.status() != WL_CONNECTED) {
        connectWiFiFast(2);
    }
    if (WiFi.status() == WL_CONNECTED) {
        startMdnsAndLiveServer();
    }

    // Read ToF once, push an initial check-in frame, and check for internet OTA updates on boot!
    BatteryTelemetry initBt = readBatteryTelemetry();
    int reportedBootMv = initBt.valid ? initBt.vbatMv : 0;
    gLiveTofMm = measurePerchDistanceMm();
    if (WiFi.status() == WL_CONNECTED) {
        if (!rtcHasUploaded) {
            captureAndUpload("boot_test", gLiveTofMm > 0 ? gLiveTofMm : 0, reportedBootMv);
        }
        runHeartbeat(reportedBootMv);
    }

    unsigned long lastOledMs      = 0;
    unsigned long lastCamRetryMs  = millis();
    unsigned long lastWifiRetryMs = millis();
    unsigned long lastHeartbeatMs = millis();
    unsigned long lastPirUploadMs = 0;
    unsigned long reedLowSinceMs  = 0;
    gLastLiveClientMs             = millis();

    while (true) {
        esp_task_wdt_reset();
        unsigned long now = millis();

        if (gLiveServerStarted) {
            liveServer.handleClient();
        }

        // Serial commands (PING / PROV / SNAP_USB / 'u' / 'r') work live on both USB-C & D6/D7
        bool uploadRequested = false;
        pollSerialCommands(false, true, &uploadRequested);
        if (uploadRequested) {
            BatteryTelemetry bt = readBatteryTelemetry();
            captureAndUpload("manual_check", gLiveTofMm > 0 ? gLiveTofMm : 220, bt.valid ? bt.vbatMv : 0);
        }

        // Magnet on D1 = Wi-Fi Reset & Re-Pair ONLY (hold >= 3s anytime)
        int magCountdown = -1;
        if (digitalRead(PIN_REED_PAIR) == LOW) {
            if (reedLowSinceMs == 0) {
                reedLowSinceMs = now;
            }
            unsigned long heldMs = now - reedLowSinceMs;
            if (heldMs >= REED_PROVISION_HOLD_MS) {
                logPrintln("[REED] Held >= 3s -> Resetting Wi-Fi credentials & entering BLE/SoftAP setup!");
                oledShowStatus("WIFI RESET!", "CLEARING SAVED WIFI", "STARTING BLE + AP", "REMOVE MAGNET NOW");
                stopMdnsAndLiveServer();
                factoryResetNvs();
                delay(700);
                runBleProvisioningMode();
                return;
            }
            if (heldMs >= 400UL) {
                magCountdown = (int)((REED_PROVISION_HOLD_MS - heldMs + 999UL) / 1000UL);
            }
        } else {
            reedLowSinceMs = 0;
        }

        // Background camera retry every 5s if Sense board wasn't ready
        if (!gCameraInitialized && now - lastCamRetryMs >= 5000UL) {
            lastCamRetryMs = now;
            if (initCamera()) {
                logPrintln("[LIVE] Camera initialized on retry!");
            }
        }

        // Background Wi-Fi reconnect every 15s (never drops into BLE setup on a router blip)
        if (WiFi.status() != WL_CONNECTED && now - lastWifiRetryMs >= LIVE_WIFI_RETRY_MS) {
            lastWifiRetryMs = now;
            if (connectWiFiFast(1)) {
                startMdnsAndLiveServer();
            }
        } else if (WiFi.status() == WL_CONNECTED && !gLiveServerStarted) {
            startMdnsAndLiveServer();
        }

        // Periodic heartbeat + OTA check every 5 min in Always-On mode
        if (!sleepWhenIdle && WiFi.status() == WL_CONNECTED && now - lastHeartbeatMs >= LIVE_HEARTBEAT_MS) {
            lastHeartbeatMs = now;
            BatteryTelemetry bt = readBatteryTelemetry();
            runHeartbeat(bt.valid ? bt.vbatMv : 0);
        }

        // Live OLED & sensor telemetry refresh every 500 ms
        if (now - lastOledMs >= LIVE_OLED_REFRESH_MS) {
            lastOledMs = now;
            BatteryTelemetry bt = readBatteryTelemetry();
            bool pirHigh = (digitalRead(PIN_PIR_WAKE) == HIGH);

            // Fast non-blocking single ToF read if sensor is present
            if (gTofInitialized) {
#if USE_VL53L1X
                uint16_t mm = tof.readSingle(true);
                if (tof.timeoutOccurred()) {
                    gTofInitialized = false;
                    gLiveTofMm = -1;
                } else if (tof.ranging_data.range_status == VL53L1X::RangeValid) {
                    gLiveTofMm = (int)mm;
                }
#else
                uint16_t mm = tof.readRangeSingleMillimeters();
                if (tof.timeoutOccurred()) {
                    gTofInitialized = false;
                    gLiveTofMm = -1;
                } else if (mm < 8190) {
                    gLiveTofMm = (int)mm;
                }
#endif
            } else if ((now / LIVE_OLED_REFRESH_MS) % 6 == 0) {
                // Retry ToF every 3s in case sensor was re-seated
                gLiveTofMm = measurePerchDistanceMm();
            }

            // Automatic bird capture in Always-On mode when PIR triggers inside perch zone
            if (!sleepWhenIdle && pirHigh && WiFi.status() == WL_CONNECTED &&
                gLiveTofMm >= MIN_PERCH_MM && gLiveTofMm <= MAX_PERCH_MM &&
                (lastPirUploadMs == 0 || (now - lastPirUploadMs) >= (rtcCooldownSec * 1000UL))) {
                lastPirUploadMs = now;
                captureAndUpload("bird_perch", gLiveTofMm, bt.valid ? bt.vbatMv : 0);
            }

            int sleepRemSec = -1;
            if (sleepWhenIdle) {
                unsigned long idleMs = now - gLastLiveClientMs;
                if (idleMs >= LIVE_VIEW_WINDOW_MS) {
                    logPrintln("[PROD] Live view window idle -> suspending camera & entering deep sleep.");
                    stopMdnsAndLiveServer();
                    ensureCameraStandbyBeforeSleep();
                    goToDeepSleep(HEARTBEAT_SLEEP_SEC);
                    return;
                }
                sleepRemSec = (int)((LIVE_VIEW_WINDOW_MS - idleMs + 999UL) / 1000UL);
            }

            renderLiveOledDashboard(bt, gLiveTofMm, pirHigh, magCountdown, sleepRemSec);
        }

        delay(10);
    }
}

#ifdef BENCH_CAM_ONLY
void runBenchCamOnlyMode() {
    logPrintln("[BENCH] Unified Always-On Live Camera Mode (DEEP_SLEEP_ENABLED=0)");
    if (!loadConfig()) {
        logPrintln("[BENCH] Wi-Fi not configured yet -> starting Dual BLE + SoftAP setup...");
        runBleProvisioningMode();
        return;
    }
    runUnifiedLiveLoop(false);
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
// PHASE-1 LIVE BREADBOARD SENSOR DIAGNOSTIC MODE (-DSENSOR_BENCH_TEST=1)
// Stays awake on USB-C and streams AM312 PIR (D0), Reed Switch (D1),
// VBAT ADC (D3), VL53L1X I2C distance (D4/D5), and Camera status every 500ms.
// ============================================================================
#ifdef SENSOR_BENCH_TEST
bool initBenchTof(bool verbose) {
    if (!gI2cStarted) {
        Wire.begin(PIN_I2C_SDA, PIN_I2C_SCL);
        Wire.setClock(100000); // 100 kHz for breadboard jumper reliability
        gI2cStarted = true;
    }
    if (verbose) {
        logPrint("[I2C SCAN] D4(SDA)/D5(SCL): ");
        int found = 0;
        for (uint8_t addr = 1; addr < 127; addr++) {
            Wire.beginTransmission(addr);
            if (Wire.endTransmission() == 0) {
                logPrintf("0x%02X ", addr);
                found++;
            }
        }
        if (found == 0) {
            logPrintln("NONE FOUND (check VIN/GND/SDA/SCL)");
        } else {
            logPrintf("(%d device(s))\n", found);
        }
    }
    tof.setTimeout(300);
    if (!tof.init()) {
        return false;
    }
#if USE_VL53L1X
    tof.setDistanceMode(VL53L1X::Medium);
    tof.setROISize(8, 8);
    tof.setROICenter(199);
    tof.setMeasurementTimingBudget(50000);
#else
    tof.setMeasurementTimingBudget(33000);
#endif
    return true;
}
#endif

// Lightweight zero-dependency 128x64 I2C SSD1306 OLED driver (0x3C / 0x3D)
// Shared across BOTH bench test and production firmware (auto-detected, 0 uA in sleep!)
static uint8_t gOledAddr = 0;
static uint8_t gOledBuf[128 * 8];

static void oledCmd(uint8_t c) {
    if (!gOledAddr) return;
    Wire.beginTransmission(gOledAddr);
    Wire.write(0x00);
    Wire.write(c);
    Wire.endTransmission();
}

static bool initBenchOled() {
    ensureI2cStarted();
    const uint8_t addrs[2] = {0x3C, 0x3D};
    gOledAddr = 0;
    for (int i = 0; i < 2; i++) {
        Wire.beginTransmission(addrs[i]);
        if (Wire.endTransmission() == 0) {
            gOledAddr = addrs[i];
            break;
        }
    }
    if (!gOledAddr) return false;
    const uint8_t initSeq[] = {
        0xAE, 0xD5, 0x80, 0xA8, 0x3F, 0xD3, 0x00, 0x40,
        0x8D, 0x14, 0x20, 0x02, 0xA1, 0xC8, 0xDA, 0x12,
        0x81, 0xCF, 0xD9, 0xF1, 0xDB, 0x40, 0xA4, 0xA6, 0xAF
    };
    for (size_t i = 0; i < sizeof(initSeq); i++) oledCmd(initSeq[i]);
    memset(gOledBuf, 0, sizeof(gOledBuf));
    return true;
}

static const uint8_t* oledGlyph(char c) {
    if (c >= 'a' && c <= 'z') c = (char)(c - 'a' + 'A');
    static const uint8_t sp[5] = {0x00,0x00,0x00,0x00,0x00};
    static const uint8_t digs[10][5] = {
        {0x3E,0x51,0x49,0x45,0x3E},{0x00,0x42,0x7F,0x40,0x00},{0x42,0x61,0x51,0x49,0x46},
        {0x21,0x41,0x45,0x4B,0x31},{0x18,0x14,0x12,0x7F,0x10},{0x27,0x45,0x45,0x45,0x39},
        {0x3C,0x4A,0x49,0x49,0x30},{0x01,0x71,0x09,0x05,0x03},{0x36,0x49,0x49,0x49,0x36},
        {0x06,0x49,0x49,0x29,0x1E}
    };
    static const uint8_t lets[26][5] = {
        {0x7E,0x11,0x11,0x11,0x7E},{0x7F,0x49,0x49,0x49,0x36},{0x3E,0x41,0x41,0x41,0x22},
        {0x7F,0x41,0x41,0x22,0x1C},{0x7F,0x49,0x49,0x49,0x41},{0x7F,0x09,0x09,0x09,0x01},
        {0x3E,0x41,0x49,0x49,0x7A},{0x7F,0x08,0x08,0x08,0x7F},{0x00,0x41,0x7F,0x41,0x00},
        {0x20,0x40,0x41,0x3F,0x01},{0x7F,0x08,0x14,0x22,0x41},{0x7F,0x40,0x40,0x40,0x40},
        {0x7F,0x02,0x0C,0x02,0x7F},{0x7F,0x04,0x08,0x10,0x7F},{0x3E,0x41,0x41,0x41,0x3E},
        {0x7F,0x09,0x09,0x09,0x06},{0x3E,0x41,0x51,0x21,0x5E},{0x7F,0x09,0x19,0x29,0x46},
        {0x46,0x49,0x49,0x49,0x31},{0x01,0x01,0x7F,0x01,0x01},{0x3F,0x40,0x40,0x40,0x3F},
        {0x1F,0x20,0x40,0x20,0x1F},{0x3F,0x40,0x38,0x40,0x3F},{0x63,0x14,0x08,0x14,0x63},
        {0x07,0x08,0x70,0x08,0x07},{0x61,0x51,0x49,0x45,0x43}
    };
    static const uint8_t col[5]={0x00,0x36,0x36,0x00,0x00};
    static const uint8_t dot[5]={0x00,0x60,0x60,0x00,0x00};
    static const uint8_t dsh[5]={0x08,0x08,0x08,0x08,0x08};
    static const uint8_t sls[5]={0x20,0x10,0x08,0x04,0x02};
    static const uint8_t lpr[5]={0x00,0x1C,0x22,0x41,0x00};
    static const uint8_t rpr[5]={0x00,0x41,0x22,0x1C,0x00};
    static const uint8_t exc[5]={0x00,0x00,0x5F,0x00,0x00};
    static const uint8_t und[5]={0x40,0x40,0x40,0x40,0x40};
    static const uint8_t equ[5]={0x14,0x14,0x14,0x14,0x14};
    static const uint8_t pct[5]={0x23,0x13,0x08,0x64,0x62};
    if (c >= '0' && c <= '9') return digs[c - '0'];
    if (c >= 'A' && c <= 'Z') return lets[c - 'A'];
    switch (c) {
        case ':': return col; case '.': return dot; case '-': return dsh;
        case '/': return sls; case '(': return lpr; case ')': return rpr;
        case '!': return exc; case '_': return und; case '=': return equ;
        case '%': return pct;
        default: return sp;
    }
}

static void oledDrawLine(uint8_t page, const char* txt) {
    if (page >= 8) return;
    uint8_t* row = &gOledBuf[page * 128];
    memset(row, 0, 128);
    int x = 0;
    for (int i = 0; txt[i] && x + 6 <= 128; i++) {
        const uint8_t* g = oledGlyph(txt[i]);
        for (int k = 0; k < 5; k++) row[x++] = g[k];
        row[x++] = 0x00;
    }
}

static void oledFlush() {
    if (!gOledAddr) return;
    // Page Addressing Mode (0xB0|page + col 0): works on ALL SSD1306 & clone controllers
    // and self-heals every row so breadboard noise can never shift or glitch the screen.
    for (uint8_t page = 0; page < 8; page++) {
        oledCmd((uint8_t)(0xB0 | page));
        oledCmd(0x00);
        oledCmd(0x10);
        const uint8_t* row = &gOledBuf[page * 128];
        for (int x = 0; x < 128; x += 16) {
            Wire.beginTransmission(gOledAddr);
            Wire.write(0x40);
            Wire.write(&row[x], 16);
            Wire.endTransmission();
        }
    }
}

static void oledSetPixel(int x, int y) {
    if (x < 0 || x >= 128 || y < 0 || y >= 64) return;
    gOledBuf[(y / 8) * 128 + x] |= (uint8_t)(1U << (y & 7));
}

static const char* oledResetReasonStr() {
    switch (esp_reset_reason()) {
        case ESP_RST_POWERON:  return "POWER ON";
        case ESP_RST_SW:       return "SW UPDATE/RST";
        case ESP_RST_DEEPSLEEP:return "WAKE SLEEP";
        case ESP_RST_TASK_WDT:
        case ESP_RST_INT_WDT:
        case ESP_RST_WDT:      return "WATCHDOG RST";
        case ESP_RST_BROWNOUT: return "BROWNOUT RST";
        case ESP_RST_PANIC:    return "CRASH RESET";
        case ESP_RST_EXT:      return "PIN RESET";
        default:               return "SYSTEM RESET";
    }
}

static void oledPlayBirdSplash() {
    if (!gOledAddr) return;
    // 3-frame 16x12 animated songbird sprite (wings up, mid, down)
    static const uint16_t birdFrames[3][12] = {
        { // Frame 0: Wings UP
            0x0300, 0x0780, 0x0FC0, 0x07E0, 0x03F8, 0x1FFC,
            0x7FFE, 0x3FF8, 0x0FF0, 0x01C0, 0x0000, 0x0000
        },
        { // Frame 1: Wings LEVEL
            0x0000, 0x0000, 0x00E0, 0x01F8, 0x0FFC, 0x7FFE,
            0x3FFF, 0x0FF8, 0x03C0, 0x0000, 0x0000, 0x0000
        },
        { // Frame 2: Wings DOWN
            0x0000, 0x0000, 0x00E0, 0x01F8, 0x0FFC, 0x7FFE,
            0x3FF8, 0x0FF0, 0x07C0, 0x0380, 0x0300, 0x0100
        }
    };
    const char* reason = oledResetReasonStr();
    char hdr[24], sub[24];
    snprintf(hdr, sizeof(hdr), "AVIANLENS %s", FW_VERSION_FULL);
    snprintf(sub, sizeof(sub), "RST: %s", reason);

    for (int f = 0; f < 16; f++) {
        esp_task_wdt_reset();
        memset(gOledBuf, 0, sizeof(gOledBuf));
        oledDrawLine(0, hdr);
        oledDrawLine(5, sub);
        // Animated flying bird across rows 2..4 (x: 4 -> 108, gentle bob in y)
        int bx = 4 + f * 7;
        int by = 18 + ((f % 4 == 1) ? -2 : (f % 4 == 3 ? 2 : 0));
        const uint16_t* spr = birdFrames[f % 3];
        for (int r = 0; r < 12; r++) {
            for (int c = 0; c < 16; c++) {
                if (spr[r] & (1U << (15 - c))) oledSetPixel(bx + c, by + r);
            }
        }
        // Clean loading bar along row 7
        int pctPx = ((f + 1) * 124) / 16;
        for (int x = 2; x < 126; x++) {
            gOledBuf[7 * 128 + x] = (x - 2 < pctPx) ? 0x3C : 0x24;
        }
        oledFlush();
        delay(110);
    }
}

static void oledShowStatus(const char* l2, const char* l3, const char* l4, const char* l5,
                           const char* l6, const char* l7) {
    if (!gOledAddr) return;
    memset(gOledBuf, 0, sizeof(gOledBuf));
    oledDrawLine(0, DEEP_SLEEP_ENABLED ? "AVIANLENS S3  PROD" : "AVIANLENS S3   DEV");
    oledDrawLine(1, "---------------------");
    if (l2) oledDrawLine(2, l2);
    if (l3) oledDrawLine(3, l3);
    if (l4) oledDrawLine(4, l4);
    if (l5) oledDrawLine(5, l5);
    if (l6) oledDrawLine(6, l6);
    if (l7) oledDrawLine(7, l7);
    oledFlush();
}

static void renderLiveOledDashboard(const BatteryTelemetry& bt,
                                    int tofMm,
                                    bool pirHigh,
                                    int magnetResetCountdownSec,
                                    int sleepCountdownSec) {
    if (!gOledAddr) return;
    char line[24];
    memset(gOledBuf, 0, sizeof(gOledBuf));

    // Row 0: Mode + Live indicator
    oledDrawLine(0, DEEP_SLEEP_ENABLED ? "AVIANLENS PROD LIVE" : "AVIANLENS DEV  LIVE");

    // Row 1: LAN IP (for app/browser live stream) or specific Wi-Fi failure reason
    if (WiFi.status() == WL_CONNECTED) {
        snprintf(line, sizeof(line), "IP:%s", WiFi.localIP().toString().c_str());
    } else if (cfgSsid.length() > 0) {
        if (gLastWifiReason != 0) {
            snprintf(line, sizeof(line), "WIFI:%s(%u)", wifiReasonShort(gLastWifiReason), (unsigned)gLastWifiReason);
        } else {
            snprintf(line, sizeof(line), "WIFI:JOINING...");
        }
    } else {
        snprintf(line, sizeof(line), "WIFI:NOT PAIRED");
    }
    oledDrawLine(1, line);

    // Row 2: ToF perch distance
    if (tofMm > 0) {
        bool inZone = (tofMm >= MIN_PERCH_MM && tofMm <= MAX_PERCH_MM);
        snprintf(line, sizeof(line), "TOF:%4dMM %s", tofMm, inZone ? "ZONE!" : "OUT");
    } else {
        snprintf(line, sizeof(line), "TOF:NO SENSOR");
    }
    oledDrawLine(2, line);

    // Row 3: Honest PIR & Camera status
    snprintf(line, sizeof(line), "PIR:%-5s CAM:%s",
             pirHigh ? "HIGH!" : "low",
             gCameraInitialized ? "OK" : "FAIL");
    oledDrawLine(3, line);

    // Row 4: Honest Cloud Upload Status + Wi-Fi RSSI
    if (WiFi.status() == WL_CONNECTED) {
        snprintf(line, sizeof(line), "UP:%-8s %dDBM", gLastUploadLabel, (int)WiFi.RSSI());
    } else {
        snprintf(line, sizeof(line), "UP:%-8s NO WIFI", gLastUploadLabel);
    }
    oledDrawLine(4, line);

    // Row 5 & Row 6: Battery & Solar (with raw D3 voltage diagnostic when divider missing/miswired)
    char batLine[24], solarLine[24];
    formatBatteryAndSolarLines(bt, batLine, sizeof(batLine), solarLine, sizeof(solarLine));
    oledDrawLine(5, batLine);
    oledDrawLine(6, solarLine);

    // Row 7: Magnet Wi-Fi reset countdown OR Prod sleep countdown OR idle hint
    if (magnetResetCountdownSec > 0) {
        snprintf(line, sizeof(line), "RESET WIFI IN %dS...", magnetResetCountdownSec);
    } else if (sleepCountdownSec >= 0) {
        snprintf(line, sizeof(line), "SLEEP %3dS  MAG:RST", sleepCountdownSec);
    } else {
        snprintf(line, sizeof(line), "MAG 3S: RESET WIFI");
    }
    oledDrawLine(7, line);
    oledFlush();
}

static void oledSleepOff() {
    if (!gOledAddr) return;
    oledCmd(0xAE); // Display OFF (~0 uA sleep)
}

#ifdef SENSOR_BENCH_TEST
void runSensorBenchTestMode() {
    logPrintln("============================================================");
    logPrintln("[SENSOR_TEST] AvianLens S3 Live Breadboard Diagnostic");
    logPrintln("  PIR | Reed | VBAT/Solar | WiFi | VL53L1X + OLED");
    logPrintln("============================================================");

    setSensorPower(true);
    bool camOk = initCamera();
    logPrintf("[SENSOR_TEST] Camera: %s\n", camOk ? "OK" : "FAIL");

    bool tofOk = initBenchTof(true);
    logPrintf("[SENSOR_TEST] VL53L1X init: %s\n", tofOk ? "OK" : "FAIL (will retry every 3s)");

    bool oledOk = initBenchOled();
    logPrintf("[SENSOR_TEST] OLED (SSD1306): %s (addr=0x%02X)\n", oledOk ? "OK" : "NOT_FOUND (will retry)", gOledAddr);
    if (oledOk) {
        oledPlayBirdSplash();
    }

    // Use canonical "feeder" NVS namespace (matching loadConfig/saveConfig!)
    bool hasCfg = loadConfig();
    if (hasCfg && cfgSsid.length() > 0) {
        WiFi.mode(WIFI_STA);
        WiFi.begin(cfgSsid.c_str(), cfgPass.c_str());
    }

    unsigned long lastPrintMs = 0;
    unsigned long lastRetryMs = millis();

    while (true) {
        esp_task_wdt_reset();
        pollSerialCommands(false, false, nullptr);

        unsigned long now = millis();
        if ((!tofOk || !oledOk) && now - lastRetryMs >= 3000UL) {
            lastRetryMs = now;
            if (!tofOk) {
                tofOk = initBenchTof(true);
                if (tofOk) logPrintln("[SENSOR_TEST] VL53L1X recovered -> OK!");
            }
            if (!oledOk) {
                oledOk = initBenchOled();
                if (oledOk) {
                    logPrintf("[SENSOR_TEST] OLED detected at 0x%02X -> OK!\n", gOledAddr);
                    oledPlayBirdSplash();
                }
            }
        }

        if (now - lastPrintMs >= 500UL) {
            lastPrintMs = now;
            int pirState  = digitalRead(PIN_PIR_WAKE);
            int reedState = digitalRead(PIN_REED_PAIR);
            BatteryTelemetry bt = readBatteryTelemetry();

            char tofBuf[64];
            char oledTof[24];
            if (tofOk) {
#if USE_VL53L1X
                uint16_t mm = tof.readSingle(true);
                if (tof.timeoutOccurred()) {
                    snprintf(tofBuf, sizeof(tofBuf), "TIMEOUT");
                    snprintf(oledTof, sizeof(oledTof), "TOF: TIMEOUT");
                    tofOk = false;
                } else if (tof.ranging_data.range_status == VL53L1X::RangeValid) {
                    bool inZone = (mm >= MIN_PERCH_MM && mm <= MAX_PERCH_MM);
                    snprintf(tofBuf, sizeof(tofBuf), "%umm (%s)", (unsigned)mm, inZone ? "IN_PERCH_ZONE" : "out_of_zone");
                    snprintf(oledTof, sizeof(oledTof), "TOF:%4umm %s", (unsigned)mm, inZone ? "IN ZONE!" : "OUT");
                } else {
                    snprintf(tofBuf, sizeof(tofBuf), "%umm (status=%u)", (unsigned)mm, (unsigned)tof.ranging_data.range_status);
                    snprintf(oledTof, sizeof(oledTof), "TOF:%4umm ST=%u", (unsigned)mm, (unsigned)tof.ranging_data.range_status);
                }
#else
                uint16_t mm = tof.readRangeSingleMillimeters();
                snprintf(tofBuf, sizeof(tofBuf), "%umm", (unsigned)mm);
                snprintf(oledTof, sizeof(oledTof), "TOF: %umm", (unsigned)mm);
#endif
            } else {
                snprintf(tofBuf, sizeof(tofBuf), "NOT_FOUND");
                snprintf(oledTof, sizeof(oledTof), "TOF: NOT FOUND");
            }

            if (oledOk) {
                char line[24], batLine[24], solarLine[24];
                oledDrawLine(0, "AVIANLENS S3   LIVE");
                oledDrawLine(1, "---------------------");
                oledDrawLine(2, oledTof);

                snprintf(line, sizeof(line), "PIR:%-5s REED:%-6s",
                         pirState == HIGH ? "HIGH!" : "low",
                         reedState == LOW ? "CLOSED" : "open");
                oledDrawLine(3, line);

                snprintf(line, sizeof(line), "CAM:%-4s  BOOT:%lu",
                         camOk ? "OK" : "FAIL", (unsigned long)rtcBootCount);
                oledDrawLine(4, line);

                if (WiFi.status() == WL_CONNECTED) {
                    snprintf(line, sizeof(line), "IP:%s", WiFi.localIP().toString().c_str());
                } else if (cfgSsid.length() > 0) {
                    snprintf(line, sizeof(line), "WIFI:JOINING...");
                } else {
                    snprintf(line, sizeof(line), "WIFI:NOT PAIRED");
                }
                oledDrawLine(5, line);

                formatBatteryAndSolarLines(bt, batLine, sizeof(batLine), solarLine, sizeof(solarLine));
                oledDrawLine(6, batLine);
                oledDrawLine(7, solarLine);
                oledFlush();
            }

            logPrintf("[SENSORS] PIR=%-4s | REED=%-6s | D3=%4dmV VBAT=%4dmV | TOF=%-24s | CAM=%s | WIFI=%s | OLED=%s\n",
                      pirState == HIGH ? "HIGH" : "low",
                      reedState == LOW ? "CLOSED" : "open",
                      bt.rawD3Mv, bt.vbatMv, tofBuf,
                      camOk ? "OK" : "FAIL",
                      WiFi.status() == WL_CONNECTED ? "OK" : "NO",
                      oledOk ? "OK" : "no");
            logFlush();
        }
        delay(10);
    }
}
#endif

// ============================================================================
// MAIN BOOT STATE MACHINE (UNIFIED DEV ALWAYS-ON & PROD SOLAR HYBRID)
// - Normal boot needs ZERO magnet: boots straight to Wi-Fi + Live Camera + OLED!
// - Magnet on D1 (held >= 3s) ONLY resets Wi-Fi & opens BLE/SoftAP re-pairing.
// ============================================================================
void setup() {
    initSerialStreams();
    delay(80);
    rtcBootCount++;
    WiFi.onEvent(onWifiEvent);

    // Initialize Task Watchdog Timer (65 s panic timeout for Render cold starts)
    esp_task_wdt_init(WDT_TIMEOUT_SEC, true);
    esp_task_wdt_add(NULL);

    gpio_hold_dis(PIN_SENS_PWR_EN);
    rtc_gpio_deinit(PIN_REED_PAIR);
    rtc_gpio_deinit(PIN_PIR_WAKE);
    pinMode(PIN_REED_PAIR, INPUT_PULLUP);
    pinMode(PIN_PIR_WAKE, INPUT_PULLDOWN);

    // Enable sensor/I2C rail BEFORE OLED & VBAT probes so switched rails are powered
    setSensorPower(true);
    ensureI2cStarted();

    // Brief boot-window serial check for PING / PROV:<json> / SNAP_USB (T-020)
    unsigned long serialWinStart = millis();
    while (millis() - serialWinStart < BOOT_SERIAL_WINDOW_MS) {
        esp_task_wdt_reset();
        pollSerialCommands(false, false, nullptr);
        delay(10);
    }

#ifdef BENCH_CAM_ONLY
    if (initBenchOled()) {
        oledPlayBirdSplash();
    }
    runBenchCamOnlyMode();
    return;
#endif

#ifdef FOCUS_CAL_MODE
    runFocusCalibrationServer();
    return;
#endif

#ifdef SENSOR_BENCH_TEST
    runSensorBenchTestMode();
    return;
#endif

    esp_sleep_wakeup_cause_t wakeCause = esp_sleep_get_wakeup_cause();

    // Auto-detect optional 0.96" OLED on D4/D5 and play animated bird splash on reset/power-on
    if (initBenchOled() && wakeCause == ESP_SLEEP_WAKEUP_UNDEFINED) {
        oledPlayBirdSplash();
    }

    // 1. Magnetic Reed Switch = Wi-Fi Reset & Re-Pair ONLY (must hold >= 3s; ignored otherwise!)
    if (digitalRead(PIN_REED_PAIR) == LOW) {
        unsigned long holdStart = millis();
        while (digitalRead(PIN_REED_PAIR) == LOW && millis() - holdStart < REED_PROVISION_HOLD_MS) {
            esp_task_wdt_reset();
            int remSec = (int)((REED_PROVISION_HOLD_MS - (millis() - holdStart) + 999UL) / 1000UL);
            char msg[24];
            snprintf(msg, sizeof(msg), "HOLD %dS TO RST WIFI", remSec);
            oledShowStatus("MAGNET DETECTED", msg, "RELEASE TO CANCEL", "NORMAL BOOT IF REL");
            delay(100);
        }
        unsigned long held = millis() - holdStart;
        if (held >= REED_PROVISION_HOLD_MS) {
            oledShowStatus("WIFI RESET!", "CLEARING SAVED WIFI", "STARTING BLE + AP", "REMOVE MAGNET NOW");
            factoryResetNvs();
            delay(600);
            runBleProvisioningMode();
            return;
        }
#if DEEP_SLEEP_ENABLED
        if (wakeCause == ESP_SLEEP_WAKEUP_EXT0) {
            logPrintln("[REED] Momentary EXT0 glitch (< 3s hold); returning to deep sleep.");
            goToDeepSleep(HEARTBEAT_SLEEP_SEC);
            return;
        }
#endif
    }
#if DEEP_SLEEP_ENABLED
    else if (wakeCause == ESP_SLEEP_WAKEUP_EXT0) {
        logPrintln("[REED] Momentary EXT0 glitch (pin already HIGH); returning to deep sleep.");
        goToDeepSleep(HEARTBEAT_SLEEP_SEC);
        return;
    }
#endif

    if (!loadConfig()) {
        runBleProvisioningMode();
        return;
    }

#if !DEEP_SLEEP_ENABLED
    // DEV / BENCH ALWAYS-ON LIVE MODE (default right now; Prod flips DEEP_SLEEP_ENABLED=1)
    runUnifiedLiveLoop(false);
    return;
#else
    // PRODUCTION SOLAR HYBRID MODE (-DDEEP_SLEEP_ENABLED=1)
    BatteryTelemetry bt = readBatteryTelemetry();
    int vbatMv = bt.vbatMv;
    char batLine[24], solarLine[24];
    formatBatteryAndSolarLines(bt, batLine, sizeof(batLine), solarLine, sizeof(solarLine));

    if (avianlens::shouldEnterLowBatteryMode(vbatMv, LOW_VBAT_VALID_MIN_MV, LOW_VBAT_CUTOFF_MV)) {
        logPrintf("[POWER] Low battery (%d mV < %d mV) — skipping camera/Wi-Fi/OTA, sleeping %u s\n",
                  vbatMv, LOW_VBAT_CUTOFF_MV, (unsigned)LOW_VBAT_SLEEP_SEC);
        oledShowStatus(batLine, "BELOW 3.40V CUTOFF", "SLEEPING 1 HR", solarLine);
        delay(3000);
        setSensorPower(false);
        if (wakeCause == ESP_SLEEP_WAKEUP_UNDEFINED) {
            ensureCameraStandbyBeforeSleep();
        }
        goToDeepSleep(LOW_VBAT_SLEEP_SEC);
        return;
    }

    // Cold Boot / Reset in Prod -> Open 3-minute Live View Window (auto-extends while app watches /snap!)
    if (wakeCause == ESP_SLEEP_WAKEUP_UNDEFINED) {
        runUnifiedLiveLoop(true);
        return;
    }

    // Timed Heartbeat Wake (30 min) -> Telemetry + Remote Check + OTA
    if (wakeCause == ESP_SLEEP_WAKEUP_TIMER) {
        oledShowStatus("MODE: HEARTBEAT", batLine, solarLine, "SYNCING WIFI...");
        runHeartbeat(vbatMv);
        delay(1500);
        uint32_t nextSleep = avianlens::computeWifiBackoffSleepSec(
            rtcWifiFailCount, HEARTBEAT_SLEEP_SEC, MAX_BACKOFF_SLEEP_SEC);
        goToDeepSleep(nextSleep);
        return;
    }

    // PIR Motion Wake -> Enforce Real RTC Hardware Cooldown + VL53L1X Perch Gate
    int64_t nowSec = getRtcEpochSec();
    if (wakeCause == ESP_SLEEP_WAKEUP_EXT1 &&
        avianlens::isCooldownActive(nowSec, rtcLastUploadEpoch, rtcHasUploaded, rtcCooldownSec)) {
        logPrintln("[GATE] Hardware cooldown active. Skipping.");
        setSensorPower(false);
        goToDeepSleep(HEARTBEAT_SLEEP_SEC);
        return;
    }

    int distMm = measurePerchDistanceMm();
    logPrintf("[TOF] Median perch distance = %d mm (VBAT = %d mV)\n", distMm, vbatMv);

    {
        char l2[24], l3[24];
        bool inZone = (distMm >= MIN_PERCH_MM && distMm <= MAX_PERCH_MM);
        snprintf(l2, sizeof(l2), "TOF:%4dMM %s", distMm, inZone ? "ZONE!" : "OUT");
        snprintf(l3, sizeof(l3), "PIR:%-5s WIFI:JOIN", digitalRead(PIN_PIR_WAKE) == HIGH ? "HIGH!" : "low");
        oledShowStatus(l2, l3, batLine, solarLine);
    }

    if (wakeCause == ESP_SLEEP_WAKEUP_EXT1 && (distMm < MIN_PERCH_MM || distMm > MAX_PERCH_MM)) {
        logPrintln("[GATE] Outside perch zone (wind/rain/background). Sleeping.");
        delay(1200);
        goToDeepSleep(HEARTBEAT_SLEEP_SEC);
        return;
    }

    // Capture & Upload Frame
    captureAndUpload("bird_perch", distMm, vbatMv);

    {
        char l2[24], l3[24];
        snprintf(l2, sizeof(l2), "TOF:%4dMM CAM:%s", distMm, gCameraInitialized ? "OK" : "ERR");
        snprintf(l3, sizeof(l3), "UP:%-7s %dDBM", gLastUploadLabel, (int)WiFi.RSSI());
        oledShowStatus(l2, l3, batLine, solarLine, "ENTERING DEEP SLEEP", "MAG 3S: RESET WIFI");
        delay(2500);
    }

    ensureCameraStandbyBeforeSleep();
    goToDeepSleep(HEARTBEAT_SLEEP_SEC);
#endif
}

void loop() {
    // Unified state machine executes inside setup()
}
