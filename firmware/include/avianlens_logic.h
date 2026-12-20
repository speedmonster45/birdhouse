#pragma once

#include <algorithm>
#include <cctype>
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

namespace avianlens {

inline std::string trimWhitespace(const std::string& s) {
    size_t start = 0;
    while (start < s.size() && std::isspace(static_cast<unsigned char>(s[start]))) {
        start++;
    }
    size_t end = s.size();
    while (end > start && std::isspace(static_cast<unsigned char>(s[end - 1]))) {
        end--;
    }
    return s.substr(start, end - start);
}

inline std::string toLowerAscii(std::string s) {
    for (char& c : s) {
        c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    }
    return s;
}

inline std::string normalizeApiUrl(const std::string& raw) {
    std::string out = trimWhitespace(raw);
    size_t sep = out.find("://");
    if (sep != std::string::npos && sep > 0) {
        std::string scheme = toLowerAscii(out.substr(0, sep));
        out = scheme + out.substr(sep);
    }
    while (!out.empty() && out.back() == '/') {
        out.pop_back();
    }
    return out;
}

inline bool isValidHttpUrl(const std::string& raw) {
    std::string url = normalizeApiUrl(raw);
    size_t schemeEnd = 0;
    if (url.rfind("https://", 0) == 0) {
        schemeEnd = 8;
    } else if (url.rfind("http://", 0) == 0) {
        schemeEnd = 7;
    } else {
        return false;
    }
    if (url.size() <= schemeEnd) return false;
    char firstHost = url[schemeEnd];
    return firstHost != '/' && firstHost != '?' && firstHost != '#' && !std::isspace(static_cast<unsigned char>(firstHost));
}

// Extracts normalized origin: "<scheme>://<lower-host>[:non-default-port]"
inline std::string extractUrlOrigin(const std::string& rawUrl) {
    std::string url = trimWhitespace(rawUrl);
    size_t sep = url.find("://");
    if (sep == std::string::npos || sep == 0) return "";

    std::string scheme = toLowerAscii(url.substr(0, sep));
    if (scheme != "http" && scheme != "https") return "";

    size_t hostStart = sep + 3;
    size_t pathStart = url.find_first_of("/?#", hostStart);
    std::string authority = (pathStart == std::string::npos)
        ? url.substr(hostStart)
        : url.substr(hostStart, pathStart - hostStart);
    if (authority.empty()) return "";

    // Strip userinfo if ever present
    size_t atPos = authority.rfind('@');
    if (atPos != std::string::npos) {
        authority = authority.substr(atPos + 1);
    }
    if (authority.empty()) return "";

    std::string host;
    std::string port;
    if (authority[0] == '[') {
        size_t closeBracket = authority.find(']');
        if (closeBracket == std::string::npos) return "";
        host = toLowerAscii(authority.substr(0, closeBracket + 1));
        if (closeBracket + 1 < authority.size() && authority[closeBracket + 1] == ':') {
            port = authority.substr(closeBracket + 2);
        }
    } else {
        size_t colonPos = authority.rfind(':');
        if (colonPos != std::string::npos) {
            host = toLowerAscii(authority.substr(0, colonPos));
            port = authority.substr(colonPos + 1);
        } else {
            host = toLowerAscii(authority);
        }
    }
    if (host.empty()) return "";

    // Normalize default ports
    if ((scheme == "http" && port == "80") || (scheme == "https" && port == "443")) {
        port.clear();
    }

    std::string origin = scheme + "://" + host;
    if (!port.empty()) {
        origin += ":" + port;
    }
    return origin;
}

inline bool urlsShareOrigin(const std::string& a, const std::string& b) {
    std::string originA = extractUrlOrigin(a);
    std::string originB = extractUrlOrigin(b);
    return !originA.empty() && originA == originB;
}

inline std::string resolveRelativeUrl(const std::string& baseUrl, const std::string& targetUrl) {
    std::string target = trimWhitespace(targetUrl);
    if (target.empty()) return "";
    if (target.rfind("https://", 0) == 0 || target.rfind("http://", 0) == 0) {
        return target;
    }

    std::string base = normalizeApiUrl(baseUrl);
    if (base.empty()) return target;

    if (target.rfind("//", 0) == 0) {
        size_t sep = base.find("://");
        if (sep == std::string::npos) return "";
        return base.substr(0, sep + 1) + target;
    }

    if (target[0] == '/') {
        std::string origin = extractUrlOrigin(base);
        if (origin.empty()) return "";
        return origin + target;
    }

    return base + "/" + target;
}

// Hardware cooldown check using real RTC epoch seconds from gettimeofday()
inline bool isCooldownActive(int64_t nowEpochSec,
                             int64_t lastUploadEpochSec,
                             bool hasUploaded,
                             uint32_t cooldownSec) {
    if (!hasUploaded || cooldownSec == 0) return false;
    if (nowEpochSec < lastUploadEpochSec) return false;
    return static_cast<uint64_t>(nowEpochSec - lastUploadEpochSec) < static_cast<uint64_t>(cooldownSec);
}

// Exponential upward Wi-Fi outage backoff (never shrinks baseHeartbeatSec)
inline uint32_t computeWifiBackoffSleepSec(uint32_t failCount,
                                           uint32_t baseHeartbeatSec,
                                           uint32_t maxBackoffSec) {
    if (failCount == 0) return baseHeartbeatSec;
    uint32_t shift = (failCount > 1) ? std::min<uint32_t>(failCount - 1, 10U) : 0U;
    uint64_t candidate = static_cast<uint64_t>(baseHeartbeatSec) << shift;
    if (candidate > maxBackoffSec) candidate = maxBackoffSec;
    if (candidate < baseHeartbeatSec) candidate = baseHeartbeatSec;
    return static_cast<uint32_t>(candidate);
}

inline bool shouldEnterLowBatteryMode(int vbatMv, int minValidMv, int cutoffMv) {
    return vbatMv > minValidMv && vbatMv < cutoffMv;
}

inline int selectMedianValidSample(const int* samples, size_t count) {
    if (!samples || count == 0) return -1;
    if (count == 1) return samples[0];
    if (count == 2) return (samples[0] + samples[1]) / 2;
    int v[3] = {samples[0], samples[1], samples[2]};
    if (v[0] > v[1]) std::swap(v[0], v[1]);
    if (v[1] > v[2]) std::swap(v[1], v[2]);
    if (v[0] > v[1]) std::swap(v[0], v[1]);
    return v[1];
}

inline bool constantTimeHexEquals(const std::string& expectedHex, const std::string& actualHex) {
    std::string a = toLowerAscii(trimWhitespace(expectedHex));
    std::string b = toLowerAscii(trimWhitespace(actualHex));
    if (a.size() != 64 || b.size() != 64) return false;
    unsigned char diff = 0;
    for (size_t i = 0; i < 64; i++) {
        diff |= static_cast<unsigned char>(a[i] ^ b[i]);
    }
    return diff == 0;
}

struct WifiScanEntry {
    std::string ssid;
    int rssi;
};

inline std::string escapeJsonString(const std::string& raw) {
    std::string out;
    out.reserve(raw.size() + 4);
    for (unsigned char ch : raw) {
        if (ch == '"') {
            out += "\\\"";
        } else if (ch == '\\') {
            out += "\\\\";
        } else if (ch >= 0x20 && ch <= 0x7E) {
            out.push_back(static_cast<char>(ch));
        }
    }
    return out;
}

// Deduplicates mesh SSIDs (keeping strongest RSSI), sorts strongest-first, and
// serializes compact BLE GATT JSON: [{"s":"505WiFi","r":-57},...]
inline std::vector<WifiScanEntry> deduplicateAndSortWifiScans(const std::vector<WifiScanEntry>& raw,
                                                              size_t maxEntries = 10) {
    std::vector<WifiScanEntry> dedup;
    for (const auto& item : raw) {
        if (item.ssid.empty()) continue;
        bool merged = false;
        for (auto& existing : dedup) {
            if (existing.ssid == item.ssid) {
                if (item.rssi > existing.rssi) {
                    existing.rssi = item.rssi;
                }
                merged = true;
                break;
            }
        }
        if (!merged) {
            dedup.push_back(item);
        }
    }
    std::sort(dedup.begin(), dedup.end(), [](const WifiScanEntry& a, const WifiScanEntry& b) {
        if (a.rssi != b.rssi) return a.rssi > b.rssi;
        return a.ssid < b.ssid;
    });
    if (dedup.size() > maxEntries) {
        dedup.resize(maxEntries);
    }
    return dedup;
}

inline std::string buildBleScanJson(const std::vector<WifiScanEntry>& raw,
                                    size_t maxBytes = 460,
                                    size_t maxEntries = 10) {
    auto sorted = deduplicateAndSortWifiScans(raw, maxEntries);
    std::string json = "[";
    bool first = true;
    for (const auto& item : sorted) {
        std::string entry = "{\"s\":\"" + escapeJsonString(item.ssid) + "\",\"r\":" + std::to_string(item.rssi) + "}";
        size_t needed = json.size() + (first ? 0 : 1) + entry.size() + 1;
        if (needed > maxBytes) break;
        if (!first) json += ",";
        json += entry;
        first = false;
    }
    json += "]";
    return json;
}

}  // namespace avianlens
