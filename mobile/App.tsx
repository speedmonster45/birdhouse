import React, { useEffect, useRef, useState } from "react";
import {
  Alert,
  FlatList,
  Image,
  Linking,
  Platform,
  RefreshControl,
  SafeAreaView,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  TouchableOpacity,
  View,
} from "react-native";
import * as Device from "expo-device";
import * as Notifications from "expo-notifications";
import { decode as b64Decode, encode as b64Encode } from "base-64";
import { CONFIG } from "./src/config";

// Lazy-load native BLE so the app runs cleanly inside Expo Go (zero Xcode required!)
let NativeBleManager: any = null;
try {
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  const blePkg = require("react-native-ble-plx");
  NativeBleManager = blePkg?.BleManager ?? null;
} catch {
  NativeBleManager = null;
}

Notifications.setNotificationHandler({
  handleNotification: async () => ({
    shouldShowAlert: true,
    shouldPlaySound: true,
    shouldSetBadge: false,
  }),
});

type Tab = "feed" | "lifelist" | "check" | "ble";

export default function App() {
  const [tab, setTab] = useState<Tab>("feed");
  const [sightings, setSightings] = useState<any[]>([]);
  const [lifeList, setLifeList] = useState<any[]>([]);
  const [status, setStatus] = useState<any>(null);
  const [refreshing, setRefreshing] = useState(false);

  // BLE Wi-Fi provisioning state (auto-detects Expo Go vs Native EAS build)
  const bleRef = useRef<any>(null);
  const [hasNativeBle, setHasNativeBle] = useState(false);
  const [bleLog, setBleLog] = useState(
    "Hold a magnet against the rear cover target for 3 seconds to start dual BLE + SoftAP setup."
  );
  const [ssid, setSsid] = useState("");
  const [wifiPass, setWifiPass] = useState("");
  const [apiUrl, setApiUrl] = useState(CONFIG.API_BASE);
  const [popPin, setPopPin] = useState(CONFIG.BLE_POP_PIN);
  const [deviceId, setDeviceId] = useState(CONFIG.DEFAULT_DEVICE_ID);
  const [bleBusy, setBleBusy] = useState(false);

  // Settings form state
  const [regionCountry, setRegionCountry] = useState("USA");
  const [regionAdmin1, setRegionAdmin1] = useState("NC");
  const [cooldownSec, setCooldownSec] = useState("30");

  useEffect(() => {
    if (NativeBleManager) {
      try {
        bleRef.current = new NativeBleManager();
        setHasNativeBle(true);
      } catch {
        setHasNativeBle(false);
      }
    }
    registerForPushNotifications();
    refreshAll();
    return () => {
      bleRef.current?.destroy?.();
    };
  }, []);

  async function registerForPushNotifications() {
    if (!Device.isDevice) return;
    const { status: existing } = await Notifications.getPermissionsAsync();
    let finalStatus = existing;
    if (existing !== "granted") {
      const req = await Notifications.requestPermissionsAsync();
      finalStatus = req.status;
    }
    if (finalStatus !== "granted") return;

    const token = (await Notifications.getExpoPushTokenAsync()).data;
    await fetch(`${apiUrl}/api/v1/push/register`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        token,
        platform: Platform.OS,
        quiet_start_hour: 22,
        quiet_end_hour: 6,
      }),
    }).catch(() => {});
  }

  async function refreshAll() {
    setRefreshing(true);
    try {
      const [sRes, lRes, fRes] = await Promise.all([
        fetch(`${apiUrl}/api/v1/sightings`),
        fetch(`${apiUrl}/api/v1/lifelist`),
        fetch(`${apiUrl}/api/v1/feeder/status/${deviceId}`),
      ]);
      setSightings(await sRes.json());
      setLifeList(await lRes.json());
      const st = await fRes.json();
      setStatus(st);
      if (st?.country_iso3) setRegionCountry(st.country_iso3);
      if (st?.admin1_region) setRegionAdmin1(st.admin1_region);
      if (st?.cooldown_sec) setCooldownSec(String(st.cooldown_sec));
    } catch {
      // Backend unreachable on local LAN
    } finally {
      setRefreshing(false);
    }
  }

  async function triggerFeederCheck() {
    await fetch(`${apiUrl}/api/v1/feeder/check/${deviceId}`, { method: "POST" });
    Alert.alert(
      "Snapshot Queued",
      "The feeder will capture and upload a diagnostic photo on its next wake."
    );
    refreshAll();
  }

  async function saveFeederSettings() {
    await fetch(`${apiUrl}/api/v1/feeder/settings/${deviceId}`, {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        cooldown_sec: parseInt(cooldownSec, 10) || 30,
        country_iso3: regionCountry.trim().toUpperCase(),
        admin1_region: regionAdmin1.trim().toUpperCase(),
        notify_squirrels: false,
      }),
    });
    Alert.alert("Saved", "Region geofence and cooldown updated.");
    refreshAll();
  }

  function promptSpeciesCorrection(id: string, current: string) {
    Alert.prompt(
      "Correct Bird Species",
      `Current ID: ${current}`,
      async (text) => {
        if (!text?.trim()) return;
        await fetch(`${apiUrl}/api/v1/sightings/${id}`, {
          method: "PATCH",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ species: text.trim() }),
        });
        refreshAll();
      },
      "plain-text",
      current
    );
  }

  function startBleProvisioning() {
    if (!ssid.trim()) {
      Alert.alert("Missing Wi-Fi SSID", "Enter your 2.4 GHz home Wi-Fi network name first.");
      return;
    }
    const ble = bleRef.current;
    if (!ble) return;

    setBleBusy(true);
    setBleLog("Scanning for AvianLens-* over Bluetooth LE...");

    ble.startDeviceScan([CONFIG.BLE_SERVICE_UUID], null, async (error, device) => {
      if (error) {
        setBleLog(`BLE Scan Error: ${error.message}`);
        setBleBusy(false);
        return;
      }
      if (!device || !device.name?.startsWith(CONFIG.BLE_NAME_PREFIX)) return;

      ble.stopDeviceScan();
      setBleLog(`Found ${device.name}. Connecting...`);

      try {
        let connected = await device.connect();
        if (Platform.OS === "android") {
          connected = await connected.requestMTU(256);
        }
        await connected.discoverAllServicesAndCharacteristics();

        connected.monitorCharacteristicForService(
          CONFIG.BLE_SERVICE_UUID,
          CONFIG.BLE_CHAR_STATUS_UUID,
          (monErr, ch) => {
            if (!monErr && ch?.value) {
              const msg = b64Decode(ch.value);
              setBleLog(`Feeder Status: ${msg}`);
              if (msg.startsWith("CONNECTED:") || msg.includes("FAIL") || msg.includes("ERR")) {
                setBleBusy(false);
              }
            }
          }
        );

        const payload = JSON.stringify({
          pop: popPin.trim(),
          ssid: ssid.trim(),
          pass: wifiPass,
          api_url: apiUrl.trim().replace(/\/$/, ""),
          api_key: CONFIG.API_KEY,
          device_id: deviceId.trim(),
        });

        setBleLog("Sending encrypted Wi-Fi & backend config...");
        await connected.writeCharacteristicWithResponseForService(
          CONFIG.BLE_SERVICE_UUID,
          CONFIG.BLE_CHAR_CONFIG_UUID,
          b64Encode(payload)
        );
      } catch (e: any) {
        setBleLog(`Provisioning Error: ${e.message}`);
        setBleBusy(false);
      }
    });
  }

  return (
    <SafeAreaView style={styles.root}>
      <View style={styles.header}>
        <Text style={styles.title}>AvianLens S3</Text>
        <Text style={styles.sub}>
          {status
            ? `${status.online ? "Online" : "Sleeping"} • Bat ${status.battery_pct}% • ${status.rssi} dBm • v${status.fw_version}`
            : "Connecting to backend..."}
        </Text>
      </View>

      {tab === "feed" && (
        <FlatList
          data={sightings}
          keyExtractor={(item) => item.id}
          refreshControl={<RefreshControl refreshing={refreshing} onRefresh={refreshAll} />}
          contentContainerStyle={{ padding: 12 }}
          ListEmptyComponent={
            <Text style={styles.empty}>No sightings yet. Pull down to refresh.</Text>
          }
          renderItem={({ item }) => {
            const label = item.user_corrected_species || item.verified_species;
            const imgUri = `${apiUrl}${item.thumb_path || item.image_path}`;
            return (
              <View style={styles.card}>
                <Image source={{ uri: imgUri }} style={styles.photo} />
                <View style={styles.cardBody}>
                  <View style={styles.rowBetween}>
                    <Text style={styles.species}>{label}</Text>
                    <Text style={styles.badge}>
                      {Math.round((item.classifier_confidence || 0) * 100)}%
                    </Text>
                  </View>
                  <Text style={styles.meta}>
                    {new Date(item.timestamp * 1000).toLocaleString()} • {item.behavior}
                    {item.distance_mm ? ` • ${item.distance_mm} mm` : ""}
                  </Text>
                  <Text style={styles.note}>{item.field_note}</Text>
                  <TouchableOpacity onPress={() => promptSpeciesCorrection(item.id, label)}>
                    <Text style={styles.link}>Wrong species? Edit ID</Text>
                  </TouchableOpacity>
                </View>
              </View>
            );
          }}
        />
      )}

      {tab === "lifelist" && (
        <FlatList
          data={lifeList}
          keyExtractor={(item) => item.species}
          refreshControl={<RefreshControl refreshing={refreshing} onRefresh={refreshAll} />}
          contentContainerStyle={{ padding: 14 }}
          ListEmptyComponent={
            <Text style={styles.empty}>Your yard life list will populate as birds visit.</Text>
          }
          renderItem={({ item }) => (
            <View style={styles.lifeRow}>
              <Text style={styles.species}>{item.species}</Text>
              <Text style={styles.meta}>{item.visits} visits</Text>
            </View>
          )}
        />
      )}

      {tab === "check" && (
        <ScrollView contentContainerStyle={{ padding: 16 }}>
          <View style={styles.cardBody}>
            <Text style={styles.sectionTitle}>Feeder Telemetry & Controls</Text>
            <Text style={styles.stat}>
              Battery: {status?.battery_pct ?? "--"}% ({status?.battery_mv ?? 0} mV)
            </Text>
            <Text style={styles.stat}>Wi-Fi RSSI: {status?.rssi ?? "--"} dBm</Text>
            <Text style={styles.stat}>Firmware: v{status?.fw_version ?? "unknown"}</Text>
            <Text style={styles.stat}>
              Last Seen:{" "}
              {status?.last_seen ? new Date(status.last_seen * 1000).toLocaleString() : "Never"}
            </Text>
            <Text style={styles.stat}>
              Seed Tray: {status?.seed_low ? "Low — Refill Soon" : "OK"}
            </Text>
            <TouchableOpacity style={styles.btn} onPress={triggerFeederCheck}>
              <Text style={styles.btnText}>
                {status?.snapshot_requested ? "Snapshot Queued..." : "Request Live Test Snapshot"}
              </Text>
            </TouchableOpacity>
          </View>

          <View style={[styles.cardBody, { marginTop: 14 }]}>
            <Text style={styles.sectionTitle}>Region Geofence & Cooldown</Text>
            <TextInput
              style={styles.input}
              placeholder="Country ISO3 (e.g. USA)"
              value={regionCountry}
              onChangeText={setRegionCountry}
              autoCapitalize="characters"
            />
            <TextInput
              style={styles.input}
              placeholder="State / Region (e.g. NC)"
              value={regionAdmin1}
              onChangeText={setRegionAdmin1}
              autoCapitalize="characters"
            />
            <TextInput
              style={styles.input}
              placeholder="Hardware Cooldown (sec)"
              keyboardType="numeric"
              value={cooldownSec}
              onChangeText={setCooldownSec}
            />
            <TouchableOpacity style={styles.btnSecondary} onPress={saveFeederSettings}>
              <Text style={styles.btnText}>Save Settings</Text>
            </TouchableOpacity>
          </View>
        </ScrollView>
      )}

      {tab === "ble" && (
        <ScrollView contentContainerStyle={{ padding: 16 }}>
          <Text style={styles.sectionTitle}>Feeder Wi-Fi Setup</Text>
          {!hasNativeBle ? (
            <View style={styles.cardBody}>
              <Text style={styles.note}>
                Running in Expo Go (Zero-Xcode Mode). Use the feeder's instant built-in Wi-Fi
                Captive Portal or Web Bluetooth — no native Xcode build required:
              </Text>
              <Text style={styles.stat}>
                1. Hold a magnet against the feeder's rear cover for 3 seconds (or power on an
                unconfigured feeder).
              </Text>
              <Text style={styles.stat}>
                2. In iPhone Settings → Wi-Fi, join "AvianLens-Setup-XXXX" (password: BIRD-2026).
              </Text>
              <Text style={styles.stat}>
                3. Tap below to open the setup page, enter your home 2.4 GHz Wi-Fi and Backend URL,
                and save!
              </Text>
              <TouchableOpacity
                style={styles.btn}
                onPress={() => Linking.openURL("http://192.168.4.1")}
              >
                <Text style={styles.btnText}>Open Feeder Captive Portal (192.168.4.1)</Text>
              </TouchableOpacity>
              <TouchableOpacity
                style={styles.btnSecondary}
                onPress={() => Linking.openURL(`${apiUrl}/setup`)}
              >
                <Text style={styles.btnText}>Open Web Bluetooth Setup (Chrome / Bluefy)</Text>
              </TouchableOpacity>
            </View>
          ) : (
            <>
              <Text style={styles.meta}>{bleLog}</Text>
              <TextInput
                style={styles.input}
                placeholder="Home 2.4 GHz Wi-Fi SSID"
                value={ssid}
                onChangeText={setSsid}
              />
              <TextInput
                style={styles.input}
                placeholder="Wi-Fi Password"
                secureTextEntry
                value={wifiPass}
                onChangeText={setWifiPass}
              />
              <TextInput
                style={styles.input}
                placeholder="Backend API URL (http://192.168.1.50:8000)"
                value={apiUrl}
                onChangeText={setApiUrl}
                autoCapitalize="none"
              />
              <TextInput
                style={styles.input}
                placeholder="Proof-of-Possession PIN (BIRD-2026)"
                value={popPin}
                onChangeText={setPopPin}
                autoCapitalize="characters"
              />
              <TextInput
                style={styles.input}
                placeholder="Device ID (feeder-01)"
                value={deviceId}
                onChangeText={setDeviceId}
                autoCapitalize="none"
              />
              <TouchableOpacity
                style={[styles.btn, bleBusy && { opacity: 0.5 }]}
                disabled={bleBusy}
                onPress={startBleProvisioning}
              >
                <Text style={styles.btnText}>
                  {bleBusy ? "Provisioning..." : "Pair & Send Wi-Fi to Feeder"}
                </Text>
              </TouchableOpacity>
            </>
          )}
        </ScrollView>
      )}

      <View style={styles.tabs}>
        {(["feed", "lifelist", "check", "ble"] as Tab[]).map((t) => (
          <TouchableOpacity key={t} style={styles.tabBtn} onPress={() => setTab(t)}>
            <Text style={[styles.tabText, tab === t && styles.tabActive]}>{t.toUpperCase()}</Text>
          </TouchableOpacity>
        ))}
      </View>
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: "#F5F5F0" },
  header: { padding: 16, backgroundColor: "#1D1F22" },
  title: { color: "#FFF", fontSize: 19, fontWeight: "700" },
  sub: { color: "#A9B0B8", fontSize: 12, marginTop: 2 },
  card: { backgroundColor: "#FFF", borderRadius: 12, marginBottom: 14, overflow: "hidden" },
  photo: { width: "100%", height: 220, backgroundColor: "#222" },
  cardBody: { padding: 14, backgroundColor: "#FFF", borderRadius: 12 },
  rowBetween: { flexDirection: "row", justifyContent: "space-between", alignItems: "center" },
  species: { fontSize: 17, fontWeight: "700", color: "#1D1F22" },
  badge: {
    backgroundColor: "#E8F5E9",
    color: "#2E7D32",
    paddingHorizontal: 8,
    paddingVertical: 2,
    borderRadius: 8,
    fontWeight: "600",
  },
  meta: { color: "#666", fontSize: 12, marginVertical: 4 },
  note: { color: "#222", fontSize: 14, marginTop: 4 },
  link: { color: "#D95D39", fontSize: 12, fontWeight: "600", marginTop: 8 },
  empty: { textAlign: "center", color: "#777", marginTop: 40, fontSize: 14 },
  lifeRow: {
    backgroundColor: "#FFF",
    padding: 14,
    borderRadius: 10,
    marginBottom: 8,
    flexDirection: "row",
    justifyContent: "space-between",
  },
  sectionTitle: { fontSize: 18, fontWeight: "700", marginBottom: 10 },
  stat: { fontSize: 15, marginBottom: 8, color: "#222" },
  input: {
    backgroundColor: "#FFF",
    borderRadius: 8,
    padding: 12,
    marginTop: 10,
    borderWidth: 1,
    borderColor: "#DDD",
  },
  btn: {
    backgroundColor: "#D95D39",
    padding: 14,
    borderRadius: 10,
    alignItems: "center",
    marginTop: 16,
  },
  btnSecondary: {
    backgroundColor: "#2E3136",
    padding: 14,
    borderRadius: 10,
    alignItems: "center",
    marginTop: 14,
  },
  btnText: { color: "#FFF", fontWeight: "700" },
  tabs: { flexDirection: "row", backgroundColor: "#FFF", borderTopWidth: 1, borderColor: "#E2E2DC" },
  tabBtn: { flex: 1, paddingVertical: 14, alignItems: "center" },
  tabText: { fontSize: 12, fontWeight: "600", color: "#888" },
  tabActive: { color: "#D95D39" },
});
