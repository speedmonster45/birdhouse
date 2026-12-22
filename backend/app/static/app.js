const DEFAULT_DEVICE_ID = "feeder-01";
const STORAGE_TOUR_DONE = "avianlens_tour_done_v2";
const STORAGE_SHOWCASE = "avianlens_showcase_on_v2";
const STORAGE_THEME_MODE = "avianlens_theme_mode_v2"; // "auto" | "light" | "dark"
const STORAGE_WEB_LAN_IP = "avianlens_web_lan_ip_v1";

// Sample showcase sightings — stay visible until a real photo is captured OR turned off in Settings
const nowSec = Math.floor(Date.now() / 1000);
const SAMPLE_SIGHTINGS = [
  {
    id: "sample-cardinal",
    is_sample: true,
    timestamp: nowSec - 1800,
    image_path: "/static/samples/cardinal.jpg",
    trigger_reason: "bird_perch",
    distance_mm: 218,
    classifier_species: "Cardinalis cardinalis",
    verified_species: "Northern Cardinal",
    classifier_confidence: 0.94,
    top3_json: JSON.stringify([
      { species: "Northern Cardinal", confidence: 0.94 },
      { species: "Pyrrhuloxia", confidence: 0.03 },
      { species: "Scarlet Tanager", confidence: 0.01 }
    ]),
    plumage_notes: "Adult male in vivid crimson breeding plumage with jet-black facial mask.",
    behavior: "Cracking black-oil sunflower seeds on the ribbed perch",
    field_note: "Male Northern Cardinals defend feeding territories year-round and often arrive right at sunrise.",
    favorite: 1,
    user_notes: ""
  },
  {
    id: "sample-chickadee",
    is_sample: true,
    timestamp: nowSec - 7200,
    image_path: "/static/samples/chickadee.jpg",
    trigger_reason: "bird_perch",
    distance_mm: 210,
    classifier_species: "Poecile atricapillus",
    verified_species: "Black-capped Chickadee",
    classifier_confidence: 0.91,
    top3_json: JSON.stringify([
      { species: "Black-capped Chickadee", confidence: 0.91 },
      { species: "Carolina Chickadee", confidence: 0.06 },
      { species: "Tufted Titmouse", confidence: 0.02 }
    ]),
    plumage_notes: "Crisp black cap and bib with bright white cheek patches.",
    behavior: "Grabbing a single sunflower seed to cache on a nearby branch",
    field_note: "Chickadees remember thousands of hidden seed caches across winter.",
    favorite: 0,
    user_notes: ""
  },
  {
    id: "sample-goldfinch",
    is_sample: true,
    timestamp: nowSec - 14400,
    image_path: "/static/samples/goldfinch.jpg",
    trigger_reason: "bird_perch",
    distance_mm: 224,
    classifier_species: "Spinus tristis",
    verified_species: "American Goldfinch",
    classifier_confidence: 0.89,
    top3_json: JSON.stringify([
      { species: "American Goldfinch", confidence: 0.89 },
      { species: "Lesser Goldfinch", confidence: 0.05 },
      { species: "Yellow Warbler", confidence: 0.02 }
    ]),
    plumage_notes: "Bright lemon-yellow body with contrasting black cap and white wingbars.",
    behavior: "Perching calmly in warm morning sun",
    field_note: "Strict seed eaters that molt twice a year — turning brilliant gold in spring.",
    favorite: 1,
    user_notes: ""
  }
];

const TOUR_STEPS = [
  {
    tab: "feed",
    selector: "#bento-stats",
    title: "Live Sanctuary Metrics & ≥ 85% Gate",
    body: "Track unique species, verified visits, and automatically blocked low-confidence or non-bird frames at a glance."
  },
  {
    tab: "feed",
    selector: "#feed-toolbar",
    title: "Search & Filter Your Visits",
    body: "Filter sightings by Favorites or specific species, and click any bird card below to inspect Top-3 AI scores and add journal notes."
  },
  {
    tab: "lifelist",
    selector: "#milestone-panel",
    title: "Life List Milestones & Badges",
    body: "Unlock backyard ornithology badges, watch your species progress grow, and scroll below for 24-hour peak visiting hours."
  },
  {
    tab: "settings",
    selector: "#settings-panel",
    title: "AI Threshold, Night Mode & Showcase",
    body: "Tune the 85% match gate, switch between automatic time-based Night Mode or manual theme, and toggle Sample Birds anytime."
  },
  {
    tab: "feed",
    selector: "#btn-photo-upload",
    title: "Capture Your First Real Bird Photo",
    body: "Tap Photo ID anytime to snap or upload a bird photo from your phone, or connect your backyard feeder on Wi-Fi. Sample birds stay visible until your first real bird is saved!"
  }
];

let state = {
  tab: "feed",
  filter: "all",
  sightings: [],
  lifelist: [],
  analytics: null,
  status: null,
  activeDeviceId: DEFAULT_DEVICE_ID,
  lanStreamActive: false,
  lanStreamTimer: null,
  tourStep: 0,
  tourOpen: false,
  showcaseActive: false,
  lastRejected: null,
  env: "prod",
  isDev: false,
  visitorId: "",
  variants: {
    confidence_display: "A",
    feed_layout: "A",
    tour_cta: "A",
    forecast_card_style: "A",
    rarity_badge_style: "A",
    compare_layout: "A",
    cad_default_view: "A",
    biome_theme_badge: "A",
    watch_default_style: "A",
    schedule_card_style: "A"
  },
  flags: {
    usb_snap_bench: false,
    phone_camera_capture: true,
    bird_song_catcher: true,
    google_sso_auth: true,
    lan_only_feeder_control: true,
    showcase_3d_model: true,
    dev_ab_switcher: false,
    sample_showcase_mode: true,
    dev_activity_forecast: false,
    dev_rarity_badges: false,
    dev_species_compare: false,
    dev_cad_blueprint: false,
    dev_biome_themes: false,
    dev_watch_styles: false,
    dev_bird_schedules: false
  },
  auth: {
    authenticated: false,
    user: null,
    google_enabled: false,
    apple_web_enabled: false,
    mode: "login"
  },
  userLifeEntries: []
};

async function initFlagsAndAuth() {
  try {
    const fData = await fetch("/api/v1/flags?surface=web").then((r) => r.json());
    state.flags = { ...state.flags, ...(fData.flags || {}) };
    state.env = fData.env || state.env;
    state.isDev = Boolean(fData.is_dev);
  } catch {}
  applyFeatureFlagsToUI();

  try {
    const [cfg, me] = await Promise.all([
      fetch("/api/v1/auth/config").then((r) => r.json()),
      fetch("/api/v1/auth/me").then((r) => r.json())
    ]);
    state.auth.google_enabled = Boolean(cfg.google_enabled);
    state.auth.apple_web_enabled = Boolean(cfg.apple_web_enabled);
    state.auth.authenticated = Boolean(me.authenticated);
    state.auth.user = me.user || null;
  } catch {}
  syncAccountButton();
  if (state.auth.authenticated) {
    await pullUserCloudState();
  }
}

async function pullUserCloudState() {
  if (!state.auth.authenticated) return;
  try {
    const [prefsRes, llRes] = await Promise.all([
      fetch("/api/v1/user/preferences"),
      fetch("/api/v1/user/life-list")
    ]);
    if (prefsRes.ok) {
      const p = await prefsRes.json();
      if (p.theme_mode) {
        localStorage.setItem(STORAGE_THEME_MODE, p.theme_mode);
        applyTheme();
      }
      if (p.tour_done) localStorage.setItem(STORAGE_TOUR_DONE, "1");
      if (typeof p.showcase_enabled === "boolean") {
        localStorage.setItem(STORAGE_SHOWCASE, p.showcase_enabled ? "1" : "0");
        state.showcaseActive = p.showcase_enabled;
        syncShowcaseUi();
      }
      if (p.min_confidence) {
        const pct = Math.round(p.min_confidence * 100);
        const slider = document.getElementById("set-min-conf");
        const readout = document.getElementById("conf-readout");
        if (slider) slider.value = pct;
        if (readout) readout.textContent = pct + "%";
      }
      if (p.country_iso3 && document.getElementById("set-country")) {
        document.getElementById("set-country").value = p.country_iso3;
      }
      if (p.admin1_region && document.getElementById("set-region")) {
        document.getElementById("set-region").value = p.admin1_region;
      }
    }
    if (llRes.ok) {
      const llData = await llRes.json();
      state.userLifeEntries = (llData.entries || []).map((e) => ({
        id: e.id,
        device_id: e.source_device || "synced",
        timestamp: e.timestamp,
        image_path: e.image_url || "/static/samples/cardinal.jpg",
        trigger_reason: e.media_type === "audio" ? "audio_field_catch" : "cloud_sync",
        distance_mm: 0,
        classifier_species: e.species,
        verified_species: e.species,
        classifier_confidence: e.confidence || 0.9,
        top3_json: JSON.stringify([{ species: e.species, confidence: e.confidence || 0.9 }]),
        plumage_notes: e.location_label ? `Synced from ${e.location_label}` : "Synced across devices",
        behavior: e.media_type === "audio" ? "Bird Song Catch" : "Synced Sighting",
        field_note: e.field_note || "",
        favorite: e.favorite ? 1 : 0,
        user_notes: e.user_notes || "",
        is_synced_cloud: true
      }));
    }
  } catch {}
}

function pushUserPreferencesPatch(patch) {
  if (!state.auth.authenticated) return;
  fetch("/api/v1/user/preferences", {
    method: "PATCH",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(patch)
  }).catch(() => {});
}

function applyFeatureFlagsToUI() {
  const usbOn = Boolean(state.flags.usb_snap_bench);
  const photoOn = Boolean(state.flags.phone_camera_capture);
  const authOn = Boolean(state.flags.google_sso_auth);
  const devBarOn = Boolean(state.isDev && state.flags.dev_ab_switcher);

  const btnUsb = document.getElementById("btn-usb-snap");
  const devUsbBox = document.getElementById("dev-usb-bench-box");
  const btnPhoto = document.getElementById("btn-photo-upload");
  const btnAcct = document.getElementById("btn-account");
  const devBar = document.getElementById("dev-ab-bar");
  const flagBtnUsb = document.getElementById("flag-btn-usb");

  if (btnUsb) btnUsb.classList.toggle("hidden", !usbOn);
  if (devUsbBox) devUsbBox.classList.toggle("hidden", !usbOn);
  if (btnPhoto) btnPhoto.classList.toggle("hidden", !photoOn);
  if (btnAcct) btnAcct.classList.toggle("hidden", !authOn);
  if (devBar) devBar.classList.toggle("hidden", !devBarOn);
  if (flagBtnUsb) {
    flagBtnUsb.textContent = `USB: ${usbOn ? "ON" : "OFF"}`;
    flagBtnUsb.classList.toggle("active", usbOn);
  }
  if (window.AvianBiomeBackdrop) {
    window.AvianBiomeBackdrop.setEnabled(Boolean(state.flags.dev_biome_themes));
    syncBiomeDevButtons();
  }
  syncDevAbButtons();

  if (usbOn) {
    fetch("/api/v1/usb-ports")
      .then((r) => (r.ok ? r.json() : null))
      .then((info) => {
        const el = document.getElementById("dev-usb-port-status");
        if (!el || !info) return;
        el.textContent = info.esp32_detected
          ? `ESP32-S3 detected on ${info.esp32_port} (iPhone USB ports safely ignored).`
          : "Waiting for XIAO ESP32-S3 on USB-C (iPhone USB ports automatically skipped).";
      })
      .catch(() => {});
  }
}

async function toggleDevFlag(key) {
  if (!state.isDev) return;
  const nextVal = !state.flags[key];
  try {
    const res = await fetch("/api/v1/flags", {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ key, enabled: nextVal })
    });
    if (res.ok) {
      const data = await res.json();
      state.flags = { ...state.flags, ...(data.flags || {}) };
      applyFeatureFlagsToUI();
      renderAll();
    }
  } catch {}
}

function syncAccountButton() {
  const btn = document.getElementById("btn-account");
  if (!btn) return;
  if (state.auth.authenticated && state.auth.user) {
    const first = (state.auth.user.display_name || state.auth.user.email || "Account").split(" ")[0];
    btn.textContent = `👤 ${first}`;
  } else {
    btn.textContent = "👤 Sign In";
  }
}

function openAuthModal(mode = "login") {
  state.auth.mode = mode;
  renderAuthModal();
  document.getElementById("auth-modal").classList.remove("hidden");
}

function closeAuthModal() {
  document.getElementById("auth-modal").classList.add("hidden");
}

function renderAuthModal(errorMsg = "") {
  const box = document.getElementById("auth-modal-content");
  if (!box) return;
  if (state.auth.authenticated && state.auth.user) {
    const u = state.auth.user;
    box.innerHTML = `<div class="modal-pad">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:12px">
        <h2 id="auth-title" style="font-family:Georgia,serif;margin:0">Your AvianLens Account</h2>
        <button class="btn btn-subtle" onclick="closeAuthModal()">✕</button>
      </div>
      <div style="padding:14px;border-radius:12px;background:var(--surface-alt);margin-bottom:14px">
        <strong style="font-size:16px">${escapeHtml(u.display_name)}</strong>
        <div class="meta-line" style="margin:2px 0 0">${escapeHtml(u.email)} • Signed in via ${escapeHtml(u.auth_provider === "google" ? "Google SSO" : "Email")}</div>
      </div>
      <p style="font-size:13px;color:var(--ink-soft);margin-top:0">Your Life List &amp; field captures sync seamlessly between this Web Prod site and the AvianLens iOS app. Physical feeder remote controls remain strictly limited to your local home Wi-Fi.</p>
      <button class="btn btn-danger" style="width:100%" onclick="signOutAccount()">Sign Out</button>
    </div>`;
    return;
  }

  const isSignup = state.auth.mode === "signup";
  box.innerHTML = `<div class="modal-pad">
    <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px">
      <h2 id="auth-title" style="font-family:Georgia,serif;margin:0">${isSignup ? "Create Sanctuary Account" : "Sign In to AvianLens"}</h2>
      <button class="btn btn-subtle" onclick="closeAuthModal()">✕</button>
    </div>
    <p class="panel-sub">Sync your Life List, bird photos, and on-the-go bird songs across Web Prod and your iPhone app.</p>
    <button class="btn btn-subtle" style="width:100%;margin-bottom:8px;padding:11px;font-size:14px" onclick="startGoogleSSO()">
      <span style="font-weight:900;color:#4285F4">G</span> Continue with Google
    </button>
    <button class="btn" style="width:100%;margin-bottom:12px;padding:11px;font-size:14px;background:#111;color:#fff" onclick="startAppleSSO()">
       Continue with Apple
    </button>
    ${!state.auth.google_enabled ? `<div style="font-size:11.5px;color:var(--ink-soft);margin:-6px 0 10px">Set <code>GOOGLE_CLIENT_ID</code> &amp; <code>GOOGLE_CLIENT_SECRET</code> in server env for Google SSO.</div>` : ""}
    ${!state.auth.apple_web_enabled ? `<div style="font-size:11.5px;color:var(--ink-soft);margin:-4px 0 12px">Native Apple Sign-In works immediately in the iPhone app; set <code>APPLE_WEB_SERVICE_ID</code> for web Apple SSO.</div>` : ""}
    <div style="text-align:center;font-size:12px;color:var(--ink-soft);margin:8px 0">— or with email —</div>
    ${errorMsg ? `<div style="background:rgba(209,77,47,.14);color:var(--accent);padding:9px 11px;border-radius:10px;font-size:12.5px;font-weight:700;margin-bottom:10px">${escapeHtml(errorMsg)}</div>` : ""}
    ${isSignup ? `<div class="form-group"><label for="auth-name">Display Name</label><input id="auth-name" type="text" placeholder="Nathan"></div>` : ""}
    <div class="form-group"><label for="auth-email">Email</label><input id="auth-email" type="text" placeholder="you@example.com"></div>
    <div class="form-group"><label for="auth-pass">Password (min 8 chars)</label><input id="auth-pass" type="password" style="width:100%;padding:10px 12px;border-radius:10px;border:1px solid var(--border);background:var(--bg);color:var(--ink);font-size:14px" placeholder="••••••••"></div>
    <button class="btn btn-primary" style="width:100%;margin-bottom:10px" onclick="submitEmailAuth()">${isSignup ? "Create Account" : "Sign In"}</button>
    <div style="text-align:center;font-size:12.5px">
      <button class="text-link" onclick="openAuthModal('${isSignup ? "login" : "signup"}')">${isSignup ? "Already have an account? Sign In" : "New here? Create an account"}</button>
    </div>
  </div>`;
}

function startGoogleSSO() {
  window.location.href = "/api/v1/auth/google/start?platform=web";
}

function startAppleSSO() {
  window.location.href = "/api/v1/auth/apple/start";
}

async function submitEmailAuth() {
  const isSignup = state.auth.mode === "signup";
  const email = (document.getElementById("auth-email")?.value || "").trim();
  const password = document.getElementById("auth-pass")?.value || "";
  const display_name = (document.getElementById("auth-name")?.value || "").trim();
  try {
    const res = await fetch(isSignup ? "/api/v1/auth/signup" : "/api/v1/auth/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, password, display_name, device_label: "web" })
    });
    const data = await res.json();
    if (!res.ok) {
      renderAuthModal(data.detail || "Authentication failed.");
      return;
    }
    state.auth.authenticated = true;
    state.auth.user = data.user;
    syncAccountButton();
    closeAuthModal();
    await pullUserCloudState();
    renderAll();
  } catch (err) {
    renderAuthModal(String(err));
  }
}

async function signOutAccount() {
  await fetch("/api/v1/auth/logout", { method: "POST" }).catch(() => {});
  state.auth.authenticated = false;
  state.auth.user = null;
  state.userLifeEntries = [];
  syncAccountButton();
  closeAuthModal();
  renderAll();
}

async function handleWebPhotoSelected(input) {
  const file = input?.files?.[0];
  if (!file) return;
  input.value = "";
  document.getElementById("hdr-status").textContent = "Identifying your bird photo...";
  try {
    const res = await fetch("/api/v1/mobile/photo?location_label=Camera+Upload", {
      method: "POST",
      headers: { "Content-Type": file.type || "image/jpeg" },
      body: file
    });
    const data = await res.json();
    if (!res.ok) {
      alert("Photo ID Error: " + (data.detail || JSON.stringify(data)));
    } else if (!data.accepted) {
      state.lastRejected = data;
      showTab("feed");
    } else {
      state.lastRejected = null;
      autoClearSamplesOnRealCapture();
      showTab("feed");
    }
  } catch (err) {
    alert("Photo upload failed: " + err);
  }
  refreshAll();
}

async function initExperiments() {
  try {
    const data = await fetch("/api/v1/experiments").then((r) => r.json());
    state.env = data.env || "prod";
    state.isDev = Boolean(data.is_dev);
    state.visitorId = data.visitor_id || "";
    state.variants = { ...state.variants, ...(data.variants || {}) };

    if (state.isDev) {
      document.getElementById("dev-ab-bar").classList.remove("hidden");
      syncDevAbButtons();
    }
    trackAbEvent("feed_layout", "page_view");
    trackAbEvent("confidence_display", "page_view");
    if (state.isDev) {
      trackAbEvent("forecast_card_style", "impression");
      trackAbEvent("rarity_badge_style", "impression");
    }
  } catch {}
}

function syncBiomeDevButtons() {
  if (!window.AvianBiomeBackdrop) return;
  const bBtn = document.getElementById("dev-btn-biome");
  const sBtn = document.getElementById("dev-btn-season");
  const bm = window.AvianBiomeBackdrop.getCurrentBiomeMeta();
  const sm = window.AvianBiomeBackdrop.getCurrentSeasonMeta();
  if (bBtn) {
    bBtn.textContent = bm.label;
    bBtn.setAttribute("data-tooltip", `Biome Backdrop: ${bm.label} (${bm.birds}) — click to switch`);
  }
  if (sBtn) sBtn.textContent = sm.label;
}

function cycleWebBiome() {
  if (!window.AvianBiomeBackdrop) return;
  window.AvianBiomeBackdrop.cycleBiome();
  syncBiomeDevButtons();
  renderAll();
  trackAbEvent("biome_theme_badge", "web_cycle_biome");
}

function cycleWebSeason() {
  if (!window.AvianBiomeBackdrop) return;
  window.AvianBiomeBackdrop.cycleSeason();
  syncBiomeDevButtons();
  renderAll();
  trackAbEvent("biome_theme_badge", "web_cycle_season");
}

function syncDevAbButtons() {
  const map = [
    ["ab-btn-conf", "Badge", "confidence_display"],
    ["ab-btn-layout", "Layout", "feed_layout"],
    ["ab-btn-forecast", "Forecast", "forecast_card_style"],
    ["ab-btn-rarity", "Rarity", "rarity_badge_style"],
    ["ab-btn-compare", "Compare", "compare_layout"],
    ["ab-btn-cad", "3D CAD", "cad_default_view"],
    ["ab-btn-sched", "Sched", "schedule_card_style"]
  ];
  for (const [id, label, key] of map) {
    const btn = document.getElementById(id);
    if (!btn) continue;
    const v = state.variants[key] || "A";
    btn.textContent = `${label}: ${v}`;
    btn.classList.toggle("active", v === "B");
  }
}

function flipDevVariant(expKey) {
  if (!state.isDev) return;
  state.variants[expKey] = state.variants[expKey] === "A" ? "B" : "A";
  syncDevAbButtons();
  trackAbEvent(expKey, "variant_switched");
  renderAll();
  if (expKey === "cad_default_view" && cadViewerInstance && document.body.classList.contains("cad-open")) {
    cadViewerInstance.blueprintMode = state.variants.cad_default_view === "B";
    const bpBtn = document.getElementById("cad-btn-blueprint");
    if (bpBtn) bpBtn.classList.toggle("active", cadViewerInstance.blueprintMode);
    cadViewerInstance._applyRenderMode();
  }
}

async function openDevLabModal() {
  const modal = document.getElementById("dev-lab-modal");
  const box = document.getElementById("dev-lab-content");
  if (!modal || !box) return;
  modal.classList.remove("hidden");
  box.innerHTML = `<div class="modal-pad"><p>Loading live Dev Flags &amp; A/B metrics...</p></div>`;
  let summary = null;
  try {
    summary = await fetch("/api/v1/experiments/summary").then((r) => r.json());
  } catch {}

  const devFlagDefs = [
    ["dev_activity_forecast", "Prime Birding Activity Forecast", "forecast_card_style", "A: Dawn/Dusk Banner", "B: 6-Hr Strip + Seed ETA"],
    ["dev_rarity_badges", "Species Rarity & Discovery XP", "rarity_badge_style", "A: Subtle Rarity Pill", "B: Gold XP + Points"],
    ["dev_species_compare", "Look-Alike Species Compare Helper", "compare_layout", "A: Look-Alike Hints", "B: Field-Mark Checklist"],
    ["dev_cad_blueprint", "3D CAD Blueprint Drawing Mode", "cad_default_view", "A: Printed Studio", "B: CAD Blueprint Default"],
    ["dev_biome_themes", "Living Parallax Biome & Regional Birds", "biome_theme_badge", "A: Compact Pill", "B: Atmospheric Ribbon"],
    ["dev_watch_styles", "Apple Watch Upgradeable Styles", "watch_default_style", "A: Field Compass", "B: Trail Instrument"],
    ["dev_bird_schedules", "Regional Bird Schedules & 3% Alerts", "schedule_card_style", "A: Active Carousel", "B: Inline 3% Alert Rows"],
    ["usb_snap_bench", "USB-C Bench Snap (iPhone-safe)", null, "", ""]
  ];

  const rowsHtml = devFlagDefs.map(([flagKey, title, expKey, labelA, labelB]) => {
    const on = Boolean(state.flags[flagKey]);
    const variant = expKey ? (state.variants[expKey] || "A") : null;
    const stats = expKey && summary?.experiments?.[expKey] ? summary.experiments[expKey] : null;
    const aCnt = stats?.A?.events || 0;
    const bCnt = stats?.B?.events || 0;
    return `<div class="dev-lab-row">
      <div style="flex:1">
        <strong>${escapeHtml(title)}</strong>
        <div style="font-size:11px;color:var(--ink-soft)">
          Flag <code>${flagKey}</code> (OFF in Prod)
          ${expKey ? ` · ${labelA} vs ${labelB}` : ""}
          ${expKey ? `<br>Live A/B Events — <b>A:</b> ${aCnt} · <b>B:</b> ${bCnt}` : ""}
        </div>
      </div>
      <div style="display:flex;gap:6px;align-items:center">
        <button class="btn ${on ? "btn-primary" : "btn-subtle"}" style="padding:5px 10px;font-size:11.5px" onclick="toggleDevFlag('${flagKey}').then(openDevLabModal)">${on ? "ON" : "OFF"}</button>
        ${expKey ? `<button class="btn btn-subtle" style="padding:5px 10px;font-size:11.5px" onclick="flipDevVariant('${expKey}');openDevLabModal()">Var ${variant}</button>` : ""}
      </div>
    </div>`;
  }).join("");

  box.innerHTML = `<div class="modal-pad">
    <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:8px">
      <h2 id="dev-lab-title" style="font-family:Georgia,serif;margin:0">🧪 Dev Feature Flags &amp; A/B Lab</h2>
      <button class="btn btn-subtle" onclick="closeDevLabModal()">✕ Close</button>
    </div>
    <p class="panel-sub" style="margin-bottom:12px">All experimental features below are strictly <b>OFF in Prod</b> and ON in Dev. Flip Variant A/B live and verify conversion events below.</p>
    ${rowsHtml}
    <div style="display:flex;justify-content:space-between;align-items:center;margin-top:12px;font-size:12px;color:var(--ink-soft)">
      <span>Total tracked A/B events: <b>${summary?.total_events ?? 0}</b></span>
      <div style="display:flex;gap:10px">
        <a href="/api/v1/flags" target="_blank" style="color:var(--accent);font-weight:700">Flags JSON</a>
        <a href="/api/v1/experiments/summary" target="_blank" style="color:var(--accent);font-weight:700">Summary JSON</a>
      </div>
    </div>
  </div>`;
}

function closeDevLabModal() {
  document.getElementById("dev-lab-modal")?.classList.add("hidden");
}

function trackAbEvent(experiment, eventName) {
  if (!state.visitorId) return;
  fetch("/api/v1/experiments/event", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      visitor_id: state.visitorId,
      experiment,
      variant: state.variants[experiment] || "A",
      event_name: eventName
    })
  }).catch(() => {});
}

// ============================================================================
// 1. TIME-DEPENDENT NIGHT MODE + MANUAL TOGGLE
// ============================================================================
function isNightTimeNow() {
  const hr = new Date().getHours();
  return hr >= 19 || hr < 7; // Night mode 7:00 PM – 6:59 AM
}

function applyTheme() {
  const mode = localStorage.getItem(STORAGE_THEME_MODE) || "auto";
  const resolved = mode === "auto" ? (isNightTimeNow() ? "dark" : "light") : mode;
  document.documentElement.setAttribute("data-theme", resolved);

  const btn = document.getElementById("theme-btn");
  if (btn) {
    btn.textContent = resolved === "dark" ? "☀️" : "🌙";
    const modeLabel = mode === "auto" ? `Auto (${resolved === "dark" ? "Night" : "Day"})` : `Manual ${resolved === "dark" ? "Night" : "Day"}`;
    btn.setAttribute("data-tooltip", `Theme: ${modeLabel} — click to switch manually`);
  }
  const sel = document.getElementById("set-theme-mode");
  if (sel) sel.value = mode;
}

function setThemeMode(mode) {
  localStorage.setItem(STORAGE_THEME_MODE, mode);
  applyTheme();
  pushUserPreferencesPatch({ theme_mode: mode });
}

function toggleTheme() {
  const cur = document.documentElement.getAttribute("data-theme") || "light";
  const next = cur === "dark" ? "light" : "dark";
  localStorage.setItem(STORAGE_THEME_MODE, next);
  applyTheme();
  pushUserPreferencesPatch({ theme_mode: next });
}

// ============================================================================
// 2. ACCESSIBLE VIEWPORT-CLAMPED HOVER TOOLTIPS
// ============================================================================
function initTooltips() {
  const tip = document.getElementById("ui-tooltip");
  let activeTarget = null;

  function showTip(el) {
    const text = el.getAttribute("data-tooltip");
    if (!text) return;
    activeTarget = el;
    tip.textContent = text;
    tip.classList.add("visible");

    const rect = el.getBoundingClientRect();
    const tw = tip.offsetWidth;
    const th = tip.offsetHeight;
    let left = rect.left + rect.width / 2 - tw / 2;
    left = Math.max(10, Math.min(window.innerWidth - tw - 10, left));
    let top = rect.bottom + 8;
    if (top + th > window.innerHeight - 10) {
      top = rect.top - th - 8;
    }
    tip.style.left = `${Math.round(left)}px`;
    tip.style.top = `${Math.round(Math.max(8, top))}px`;
  }

  function hideTip() {
    activeTarget = null;
    tip.classList.remove("visible");
  }

  document.addEventListener("pointerover", (e) => {
    const el = e.target.closest?.("[data-tooltip]");
    if (el && el !== activeTarget) showTip(el);
  });
  document.addEventListener("pointerout", (e) => {
    if (activeTarget && !e.relatedTarget?.closest?.("[data-tooltip]")) hideTip();
  });
  document.addEventListener("focusin", (e) => {
    const el = e.target.closest?.("[data-tooltip]");
    if (el) showTip(el);
  });
  document.addEventListener("focusout", hideTip);
  window.addEventListener("scroll", hideTip, true);
}

// ============================================================================
// 3. SPOTLIGHT GUIDED TOUR & SAMPLE SHOWCASE LIFECYCLE
//    Samples remain visible until an ACTUAL photo is captured OR turned off!
// ============================================================================
function initShowcaseState(realSightingsCount) {
  const tourDone = localStorage.getItem(STORAGE_TOUR_DONE) === "1";
  const explicit = localStorage.getItem(STORAGE_SHOWCASE);

  if (realSightingsCount > 0) {
    // An actual photo exists -> auto-hide showcase unless user manually re-enabled it
    state.showcaseActive = explicit === "1";
  } else if (explicit === "0") {
    state.showcaseActive = false;
  } else {
    state.showcaseActive = true;
  }

  syncShowcaseUi();
  if (!tourDone && realSightingsCount === 0 && state.showcaseActive) {
    setTimeout(() => openTour(0), 220);
  }
}

function syncShowcaseUi() {
  const chk = document.getElementById("toggle-showcase");
  if (chk) chk.checked = state.showcaseActive;
  document.getElementById("demo-banner").classList.toggle("hidden", !state.showcaseActive);
}

function setShowcaseEnabled(enabled) {
  localStorage.setItem(STORAGE_SHOWCASE, enabled ? "1" : "0");
  state.showcaseActive = enabled;
  if (!enabled) closeTourOnly();
  syncShowcaseUi();
  renderAll();
  pushUserPreferencesPatch({ showcase_enabled: enabled });
}

function autoClearSamplesOnRealCapture() {
  // Real photo captured -> permanently dismiss samples & tour unless user re-enables in Settings
  localStorage.setItem(STORAGE_TOUR_DONE, "1");
  localStorage.setItem(STORAGE_SHOWCASE, "0");
  state.showcaseActive = false;
  closeTourOnly();
  syncShowcaseUi();
}

function blockTourScroll(e) {
  if (!state.tourOpen) return;
  if (e.target && e.target.closest && e.target.closest("#tour-popover")) return;
  e.preventDefault();
}

function setTourScrollLocked(locked) {
  document.body.classList.toggle("tour-locked", locked);
  document.getElementById("tour-blocker").classList.toggle("hidden", !locked);
  if (locked) {
    window.addEventListener("wheel", blockTourScroll, { passive: false });
    window.addEventListener("touchmove", blockTourScroll, { passive: false });
  } else {
    window.removeEventListener("wheel", blockTourScroll);
    window.removeEventListener("touchmove", blockTourScroll);
  }
}

function closeTourOnly() {
  localStorage.setItem(STORAGE_TOUR_DONE, "1");
  state.tourOpen = false;
  setTourScrollLocked(false);
  document.getElementById("tour-spotlight").classList.add("hidden");
  document.getElementById("tour-popover").classList.add("hidden");
  pushUserPreferencesPatch({ tour_done: true });
}

function replayTour() {
  state.showcaseActive = true;
  localStorage.setItem(STORAGE_SHOWCASE, "1");
  syncShowcaseUi();
  renderAll();
  openTour(0);
}

function getStickyHeaderBottom() {
  const bar = document.querySelector(".topbar");
  return bar ? Math.ceil(bar.getBoundingClientRect().height) : 72;
}

function positionSpotlightAndPopover() {
  if (!state.tourOpen) return;
  const step = TOUR_STEPS[state.tourStep];
  const target = document.querySelector(step.selector);
  const spot = document.getElementById("tour-spotlight");
  const pop = document.getElementById("tour-popover");

  if (!target) {
    spot.classList.add("hidden");
    return;
  }

  const vw = window.innerWidth;
  const vh = window.innerHeight;
  const isMobile = vw <= 640;
  const headerH = getStickyHeaderBottom();
  const navH = 66;
  const isTopHeaderEl = step.selector === "#btn-photo-upload" || step.selector === "#btn-usb-snap";
  const r = target.getBoundingClientRect();
  const pad = isMobile ? 4 : 6;

  // Clamp spotlight strictly BELOW the sticky topbar (unless highlighting a button inside topbar)
  const minTop = isTopHeaderEl ? 4 : headerH + 6;
  const maxBot = vh - navH - 4;
  const rawTop = r.top - pad;
  const rawBot = r.bottom + pad;
  const spotTop = Math.max(minTop, Math.min(maxBot - 32, rawTop));
  const spotBot = Math.max(spotTop + 28, Math.min(maxBot, rawBot));
  const spotLeft = Math.max(4, r.left - pad);
  const spotW = Math.min(vw - spotLeft - 4, r.width + pad * 2);
  const spotH = spotBot - spotTop;

  spot.classList.remove("hidden");
  spot.style.top = `${Math.round(spotTop)}px`;
  spot.style.left = `${Math.round(spotLeft)}px`;
  spot.style.width = `${Math.round(Math.max(24, spotW))}px`;
  spot.style.height = `${Math.round(Math.max(24, spotH))}px`;

  pop.classList.remove("hidden");
  const pw = pop.offsetWidth;
  const ph = pop.offsetHeight;

  if (isMobile) {
    const popLeft = Math.round((vw - pw) / 2);
    const spaceBelow = maxBot - spotBot;
    const spaceAbove = spotTop - minTop;
    let popTop;
    if (spaceBelow >= ph + 10) {
      popTop = spotBot + 10;
    } else if (spaceAbove >= ph + 10) {
      popTop = spotTop - ph - 10;
    } else {
      popTop = maxBot - ph - 4;
    }
    popTop = Math.max(headerH + 8, Math.min(maxBot - ph - 4, popTop));
    pop.style.left = `${Math.max(10, popLeft)}px`;
    pop.style.top = `${Math.round(popTop)}px`;
    return;
  }

  let popLeft = r.left + r.width / 2 - pw / 2;
  popLeft = Math.max(12, Math.min(vw - pw - 12, popLeft));

  let popTop = spotBot + 14;
  if (popTop + ph > maxBot) {
    popTop = spotTop - ph - 14;
  }
  popTop = Math.max(headerH + 8, Math.min(maxBot - ph - 4, popTop));

  pop.style.left = `${Math.round(popLeft)}px`;
  pop.style.top = `${Math.round(popTop)}px`;
}

function openTour(stepIdx) {
  state.tourStep = stepIdx;
  state.tourOpen = true;
  const s = TOUR_STEPS[stepIdx];

  setTourScrollLocked(false);
  showTab(s.tab);

  document.getElementById("tour-pill").textContent = `STEP ${stepIdx + 1} / ${TOUR_STEPS.length}`;
  document.getElementById("tour-title").textContent = s.title;
  document.getElementById("tour-body").textContent = s.body;
  document.getElementById("tour-prev").style.visibility = stepIdx === 0 ? "hidden" : "visible";
  document.getElementById("tour-next").textContent =
    stepIdx === TOUR_STEPS.length - 1 ? "Done ✓" : "Next →";
  document.getElementById("tour-dots").innerHTML = TOUR_STEPS.map(
    (_, i) => `<span class="tour-dot ${i === stepIdx ? "active" : ""}"></span>`
  ).join("");

  const target = document.querySelector(s.selector);
  if (target) {
    // Measure ACTUAL live sticky header height so the highlighted component is NEVER covered!
    const headerH = getStickyHeaderBottom();
    const rect = target.getBoundingClientRect();
    const absTop = rect.top + window.scrollY;
    const isTopHeaderEl = s.selector === "#btn-photo-upload" || s.selector === "#btn-usb-snap";
    const desiredScrollY = isTopHeaderEl
      ? 0
      : Math.max(0, absTop - headerH - 18);
    window.scrollTo({ top: desiredScrollY, behavior: "instant" });
  }

  requestAnimationFrame(() => {
    positionSpotlightAndPopover();
    setTourScrollLocked(true);
  });
}

function stepTour(delta) {
  const next = state.tourStep + delta;
  if (next >= TOUR_STEPS.length) {
    closeTourOnly();
    showTab("feed");
    return;
  }
  if (next >= 0) openTour(next);
}

window.addEventListener("resize", positionSpotlightAndPopover);

// ============================================================================
// 4. NAVIGATION & DATA LOADING
// ============================================================================
function showTab(t) {
  state.tab = t;
  for (const name of ["feed", "lifelist", "settings"]) {
    document.getElementById("tab-" + name).classList.toggle("hidden", name !== t);
    document.getElementById("nav-" + name).classList.toggle("active", name === t);
  }
}

async function refreshAll(isInitial = false) {
  try {
    const activeFeeder = await fetch("/api/v1/feeder/active")
      .then((r) => (r.ok ? r.json() : null))
      .catch(() => null);
    if (activeFeeder && activeFeeder.device_id) {
      state.activeDeviceId = activeFeeder.device_id;
    }
    const devId = state.activeDeviceId || DEFAULT_DEVICE_ID;
    const [sightings, lifelist, analytics, status] = await Promise.all([
      fetch("/api/v1/sightings").then((r) => r.json()),
      fetch("/api/v1/lifelist").then((r) => r.json()),
      fetch("/api/v1/analytics?device_id=" + encodeURIComponent(devId)).then((r) => r.json()),
      activeFeeder ? Promise.resolve(activeFeeder) : fetch("/api/v1/feeder/status/" + encodeURIComponent(devId)).then((r) => r.json())
    ]);
    const hadRealBefore = state.sightings.length > 0;
    state.sightings = sightings;
    state.lifelist = lifelist;
    state.analytics = analytics;
    state.status = status;

    const confPct = Math.round((status.min_confidence ?? 0.85) * 100);
    document.getElementById("set-min-conf").value = confPct;
    document.getElementById("conf-readout").textContent = confPct + "%";
    if (status.country_iso3) document.getElementById("set-country").value = status.country_iso3;
    if (status.admin1_region) document.getElementById("set-region").value = status.admin1_region;
    if (status.cooldown_sec) document.getElementById("set-cooldown").value = status.cooldown_sec;

    if (isInitial) {
      initShowcaseState(sightings.length);
    } else if (!hadRealBefore && sightings.length > 0) {
      // First real bird captured by ESP32 or user -> automatically dismiss samples!
      autoClearSamplesOnRealCapture();
    }

    renderAll();
    if (state.tourOpen) setTimeout(positionSpotlightAndPopover, 60);
  } catch (e) {
    document.getElementById("hdr-status").textContent = "Backend disconnected";
  }
}

function getEffectiveSightings() {
  const merged = [...state.sightings];
  const seen = new Set(merged.map((s) => s.id));
  for (const e of state.userLifeEntries || []) {
    if (!seen.has(e.id)) {
      merged.push(e);
      seen.add(e.id);
    }
  }
  merged.sort((a, b) => (b.timestamp || 0) - (a.timestamp || 0));
  return state.showcaseActive ? [...SAMPLE_SIGHTINGS, ...merged] : merged;
}

function getEffectiveLifeList() {
  if (!state.showcaseActive) return state.lifelist;
  const map = new Map();
  for (const s of getEffectiveSightings()) {
    const name = s.user_corrected_species || s.verified_species;
    const prev = map.get(name) || {
      species: name, visits: 0, first_seen: s.timestamp, last_seen: s.timestamp,
      best_confidence: 0, best_image: s.image_path, favorites: 0
    };
    prev.visits += 1;
    prev.first_seen = Math.min(prev.first_seen, s.timestamp);
    prev.last_seen = Math.max(prev.last_seen, s.timestamp);
    if ((s.classifier_confidence || 0) >= prev.best_confidence) {
      prev.best_confidence = s.classifier_confidence || 0;
      prev.best_image = s.image_path;
    }
    if (s.favorite) prev.favorites += 1;
    map.set(name, prev);
  }
  return Array.from(map.values()).sort((a, b) => b.visits - a.visits);
}

// ============================================================================
// 5. RENDERING
// ============================================================================
function renderAll() {
  const st = state.status || {};
  const confPct = Math.round((st.min_confidence ?? 0.85) * 100);
  const sightings = getEffectiveSightings();
  const lifelist = getEffectiveLifeList();

  const dot = document.getElementById("hdr-dot");
  dot.classList.toggle("idle", !st.online);
  document.getElementById("hdr-status").textContent = st.last_seen
    ? `${st.online ? "Connected" : "Idle"} • v${st.fw_version || "1.0"} • Gate ≥ ${confPct}%`
    : `USB Camera Ready • Gate ≥ ${confPct}%`;

  document.getElementById("stat-species").textContent = lifelist.length;
  document.getElementById("stat-visits").textContent = sightings.length;
  document.getElementById("stat-gate-hint").textContent = `Strict ≥ ${confPct}% AI match gate`;
  document.getElementById("stat-rejected").textContent =
    (state.analytics?.rejected_count || 0) + (state.showcaseActive ? 14 : 0);
  const batEl = document.getElementById("stat-battery");
  const rssiEl = document.getElementById("stat-rssi");
  if (st.battery_valid && st.battery_mv > 0) {
    batEl.textContent = st.solar_charging ? `☀️ ${st.battery_pct}%` : `🔋 ${st.battery_pct}%`;
    const volts = (st.battery_mv / 1000).toFixed(2);
    const solarTxt = st.solar_charging ? "Solar Charging" : "Battery";
    rssiEl.textContent = st.rssi ? `${solarTxt} · ${volts}V · ${st.rssi} dBm` : `${solarTxt} · ${volts}V`;
  } else {
    batEl.textContent = "🔌 USB";
    rssiEl.textContent = st.rssi ? `${st.rssi} dBm Wi-Fi · No VBAT div` : "Direct USB-C Power";
  }

  renderRejectBanner();
  renderWebLiveCamera(st);
  renderDevForecast(sightings);
  renderDevBirdSchedules();
  renderFeed(sightings);
  renderLifeListAndTrackers(sightings, lifelist);
  renderTelemetry(st, confPct);
}

// ============================================================================
// DEV-GATED FEATURE 1: Prime Birding Activity Forecast (A/B: forecast_card_style)
// ============================================================================
function renderDevForecast(sightings) {
  const slot = document.getElementById("dev-forecast-slot");
  if (!slot) return;
  if (!state.flags.dev_activity_forecast) {
    slot.classList.add("hidden");
    slot.innerHTML = "";
    return;
  }
  slot.classList.remove("hidden");
  const nowHr = new Date().getHours();
  const variant = state.variants.forecast_card_style || "A";
  const nextPeak = nowHr < 8 ? "6:30–8:30 AM Dawn Chorus" : nowHr < 17 ? "5:15–6:45 PM Golden Hour" : "Tomorrow 6:30 AM Dawn Rush";
  const seedDays = Math.max(1, 5 - Math.min(4, Math.floor(sightings.length / 8)));

  if (variant === "A") {
    slot.innerHTML = `<div class="dev-forecast-card" onclick="trackAbEvent('forecast_card_style','banner_click')" style="cursor:pointer">
      <div class="dev-forecast-head">
        <div>
          <span class="dev-pill-tag">🧪 Dev A/B · Var A</span>
          <strong style="margin-left:8px;font-size:14px">🌅 Prime Birding Window: ${nextPeak}</strong>
        </div>
        <span style="font-size:12px;color:var(--ink-soft)">Est. hopper refill in <b>${seedDays} days</b> · Tap to log A/B click</span>
      </div>
    </div>`;
    return;
  }

  // Variant B: 6-Hour Activity Probability Strip + Seed Refill ETA
  const curve = [10, 8, 7, 6, 12, 34, 78, 92, 84, 62, 48, 38, 34, 36, 44, 66, 82, 88, 56, 22, 12, 10, 8, 8];
  const slots = [];
  for (let i = 0; i < 6; i++) {
    const hr = (nowHr + i) % 24;
    const prob = curve[hr];
    const lbl = hr === 0 ? "12a" : hr === 12 ? "12p" : hr > 12 ? `${hr - 12}p` : `${hr}a`;
    slots.push({ lbl, prob, peak: prob >= 75 });
  }
  slot.innerHTML = `<div class="dev-forecast-card">
    <div class="dev-forecast-head">
      <div>
        <span class="dev-pill-tag">🧪 Dev A/B · Var B</span>
        <strong style="margin-left:8px;font-size:14px">📈 6-Hour Backyard Activity Forecast</strong>
      </div>
      <span style="font-size:12px;color:var(--ink-soft)">Next Peak: <b>${nextPeak}</b> · Seed ETA: <b>${seedDays}d</b></span>
    </div>
    <div class="forecast-strip">
      ${slots.map((x) => `<div class="forecast-slot ${x.peak ? "peak" : ""}" onclick="trackAbEvent('forecast_card_style','hour_slot_click')">
        <div style="font-size:11px;font-weight:700;color:var(--ink-soft)">${x.lbl}</div>
        <div class="forecast-bar-track"><div class="forecast-bar-fill" style="width:${x.prob}%"></div></div>
        <div style="font-size:11.5px;font-weight:800">${x.prob}%</div>
      </div>`).join("")}
    </div>
  </div>`;
}

// ============================================================================
// DEV-GATED FEATURE 5: Regional Bird Schedules & Exact 3% Wake/Sleep Alerts
// ============================================================================
const WEB_BIRD_SCHEDULES = [
  { id: "northern-cardinal", species: "Northern Cardinal", biomes: ["classic", "nc_blue_ridge", "national_park", "swamp_wetlands"], wake: [360, 540], sleep: [1050, 1170], tip: "First at dawn, last at dusk — clear 'cheer-cheer-cheer' whistles." },
  { id: "carolina-wren", species: "Carolina Wren", biomes: ["classic", "nc_blue_ridge", "nc_coast_ocean", "swamp_wetlands"], wake: [375, 570], sleep: [1020, 1125], tip: "Ringing 'tea-kettle, tea-kettle' bursts right after sunrise." },
  { id: "barred-owl", species: "Barred Owl", biomes: ["nc_blue_ridge", "swamp_wetlands", "national_park", "mn_northwoods"], wake: [1170, 1380], sleep: [270, 390], tip: "Classic 'Who cooks for you?' hooting right after dusk & before first light." },
  { id: "common-loon", species: "Common Loon", biomes: ["mn_northwoods", "mn_north_shore", "national_park"], wake: [330, 510], sleep: [1140, 1290], tip: "Haunting wails & tremolos across calm lakes at dawn and dusk." },
  { id: "black-capped-chickadee", species: "Black-capped Chickadee", biomes: ["mn_northwoods", "mn_north_shore", "classic", "national_park"], wake: [390, 630], sleep: [975, 1080], tip: "Sweet 'fee-bee' whistle & 'chick-a-dee-dee' flock chatter." },
  { id: "brown-pelican", species: "Brown Pelican", biomes: ["nc_coast_ocean"], wake: [390, 630], sleep: [1050, 1170], tip: "Low skimming V-lines over Atlantic surf & piers." },
  { id: "prothonotary-warbler", species: "Prothonotary Warbler", biomes: ["swamp_wetlands", "nc_blue_ridge"], wake: [360, 570], sleep: [1050, 1140], tip: "Ringing 'sweet-sweet-sweet!' over flooded cypress sloughs." },
  { id: "great-blue-heron", species: "Great Blue Heron", biomes: ["swamp_wetlands", "nc_coast_ocean", "mn_northwoods", "mn_north_shore"], wake: [360, 540], sleep: [1080, 1200], tip: "Prehistoric 'frahnk' call along shallow marshes & coves." },
  { id: "gambels-quail", species: "Gambel's Quail", biomes: ["az_desert"], wake: [360, 525], sleep: [1050, 1155], tip: "Lively 'chi-CA-go!' covey calls before desert heat builds." },
  { id: "cactus-wren", species: "Cactus Wren", biomes: ["az_desert"], wake: [375, 570], sleep: [1035, 1140], tip: "Mechanical 'chug-chug-chug' call perched atop saguaro arms." }
];

function fmtMinOfDay(m) {
  const n = ((m % 1440) + 1440) % 1440;
  const h24 = Math.floor(n / 60);
  const mm = String(n % 60).padStart(2, "0");
  const h12 = h24 % 12 === 0 ? 12 : h24 % 12;
  return `${h12}:${mm} ${h24 < 12 ? "AM" : "PM"}`;
}

function threePctTime(win) {
  const dur = Math.max(1, win[1] - win[0]);
  return fmtMinOfDay(win[0] + Math.max(1, Math.round(dur * 0.03)));
}

function toggleWebScheduleAlert(key, species, kind, fireTime) {
  const saved = JSON.parse(localStorage.getItem("avianlens_web_sched_alerts_v1") || "{}");
  saved[key] = !saved[key];
  localStorage.setItem("avianlens_web_sched_alerts_v1", JSON.stringify(saved));
  trackAbEvent("schedule_card_style", saved[key] ? `enable_${kind}_3pct` : `disable_${kind}_3pct`);
  if (saved[key] && "Notification" in window && Notification.permission === "default") {
    Notification.requestPermission().catch(() => {});
  }
  renderDevBirdSchedules();
}

function renderDevBirdSchedules() {
  const slot = document.getElementById("dev-schedule-slot");
  if (!slot) return;
  if (!state.flags.dev_bird_schedules) {
    slot.classList.add("hidden");
    slot.innerHTML = "";
    return;
  }
  slot.classList.remove("hidden");
  const biomeId = window.AvianBiomeBackdrop ? window.AvianBiomeBackdrop.biome : "nc_blue_ridge";
  const biomeLabel = window.AvianBiomeBackdrop ? window.AvianBiomeBackdrop.getCurrentBiomeMeta().label : "🏔️ NC Blue Ridge";
  const nowMin = new Date().getHours() * 60 + new Date().getMinutes();
  const variant = state.variants.schedule_card_style || "A";
  const savedAlerts = JSON.parse(localStorage.getItem("avianlens_web_sched_alerts_v1") || "{}");

  const birds = WEB_BIRD_SCHEDULES.filter((b) => b.biomes.includes(biomeId));
  const list = birds.length ? birds : WEB_BIRD_SCHEDULES.slice(0, 4);

  const cardsHtml = list.map((b) => {
    const inWake = nowMin >= b.wake[0] && nowMin <= b.wake[1];
    const inSleep = nowMin >= b.sleep[0] && nowMin <= b.sleep[1];
    const phase = inWake ? "🌅 Wake Chorus" : inSleep ? "🌙 Evening Roost" : (nowMin > b.wake[1] && nowMin < b.sleep[0] ? "☀️ Foraging" : "💤 Quiet");
    const wake3 = threePctTime(b.wake);
    const sleep3 = threePctTime(b.sleep);
    const wOn = Boolean(savedAlerts[`${b.id}:wake`]);
    const sOn = Boolean(savedAlerts[`${b.id}:sleep`]);

    if (variant === "A") {
      return `<div class="forecast-slot" style="text-align:left;padding:10px" onclick="toggleWebScheduleAlert('${b.id}:wake','${escapeJs(b.species)}','wake','${wake3}')">
        <div style="font-weight:800;font-size:12.5px">${escapeHtml(b.species)}</div>
        <div style="font-size:11px;color:var(--accent);font-weight:700;margin:2px 0">${phase}</div>
        <div style="font-size:10.5px;color:var(--ink-soft)">🌅 3%: <b>${wake3}</b> · 🌙 3%: <b>${sleep3}</b></div>
        <div style="font-size:10px;margin-top:4px;font-weight:700;color:${wOn ? "#25A168" : "var(--ink-soft)"}">${wOn ? "🔔 Wake 3% ON" : "Tap to arm Wake 3%"}</div>
      </div>`;
    }
    return `<div class="dev-lab-row" style="flex-direction:column;align-items:stretch;gap:6px">
      <div style="display:flex;justify-content:space-between;align-items:center">
        <strong>${escapeHtml(b.species)}</strong>
        <span style="font-size:11px;font-weight:700;color:var(--accent)">${phase}</span>
      </div>
      <div style="font-size:11.5px;color:var(--ink-soft)">${escapeHtml(b.tip)}</div>
      <div style="display:flex;gap:6px;flex-wrap:wrap">
        <button class="btn ${wOn ? "btn-primary" : "btn-subtle"}" style="padding:4px 9px;font-size:11px" onclick="toggleWebScheduleAlert('${b.id}:wake','${escapeJs(b.species)}','wake','${wake3}')">🌅 Wake 3% · ${wake3} (${fmtMinOfDay(b.wake[0])}–${fmtMinOfDay(b.wake[1])})</button>
        <button class="btn ${sOn ? "btn-primary" : "btn-subtle"}" style="padding:4px 9px;font-size:11px" onclick="toggleWebScheduleAlert('${b.id}:sleep','${escapeJs(b.species)}','sleep','${sleep3}')">🌙 Roost 3% · ${sleep3} (${fmtMinOfDay(b.sleep[0])}–${fmtMinOfDay(b.sleep[1])})</button>
      </div>
    </div>`;
  }).join("");

  slot.innerHTML = `<div class="dev-forecast-card">
    <div class="dev-forecast-head">
      <div>
        <span class="dev-pill-tag">🗓️ Bird Schedules · Var ${variant}</span>
        <strong style="margin-left:8px;font-size:14px">Expected Birds in ${escapeHtml(biomeLabel)}</strong>
      </div>
      <span style="font-size:11.5px;color:var(--ink-soft)">Optional alerts fire at <b>3%</b> into Wake &amp; Sleep windows</span>
    </div>
    ${variant === "A" ? `<div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(175px,1fr));gap:8px">${cardsHtml}</div>` : `<div>${cardsHtml}</div>`}
  </div>`;
}

// ============================================================================
// DEV-GATED FEATURE 2 & 3 HELPERS: Species Rarity XP + Look-Alike Field Marks
// ============================================================================
function getSpeciesRarity(speciesName) {
  const s = (speciesName || "").toLowerCase();
  if (s.includes("tanager") || s.includes("bunting") || s.includes("oriole") || s.includes("grosbeak")) {
    return { tier: "Rare Visitor", xp: 150, icon: "✨" };
  }
  if (s.includes("goldfinch") || s.includes("bluebird") || s.includes("woodpecker") || s.includes("nuthatch")) {
    return { tier: "Uncommon", xp: 85, icon: "🌟" };
  }
  return { tier: "Yard Regular", xp: 40, icon: "🌿" };
}

function getSpeciesCompareInfo(speciesName) {
  const s = (speciesName || "").toLowerCase();
  if (s.includes("cardinal")) {
    return {
      lookAlike: "Pyrrhuloxia / Scarlet Tanager",
      tip: "Look for the thick conical coral-red bill, crisp black face mask, and tall pointed crest (Tanagers lack a crest and have black wings).",
      marks: ["Thick conical coral-red seed bill", "Distinct black facial mask around bill", "Pointed red head crest"]
    };
  }
  if (s.includes("chickadee")) {
    return {
      lookAlike: "Carolina Chickadee / Tufted Titmouse",
      tip: "Bright white cheeks framed by a solid black cap and bib, with clean pale wing-feather edgings.",
      marks: ["Solid jet-black cap & throat bib", "Bright snow-white cheek patches", "Pale white edging on secondary wing feathers"]
    };
  }
  if (s.includes("goldfinch")) {
    return {
      lookAlike: "Yellow Warbler / Pine Siskin",
      tip: "Conical pinkish-orange seed bill plus bold jet-black wings with bright white wingbars.",
      marks: ["Short conical finch bill", "Black forehead cap & dark wings", "Crisp white wingbars"]
    };
  }
  return {
    lookAlike: "Regional Backyard Songbirds",
    tip: "Compare bill shape (conical seed-eater vs slender insectivore), wingbars, and eye-ring contrast.",
    marks: ["Bill shape matches species diet", "Distinctive head/crown pattern", "Wingbar or tail feather markings visible"]
  };
}

function renderRejectBanner() {
  const el = document.getElementById("reject-banner");
  const r = state.lastRejected;
  if (!r) { el.classList.add("hidden"); return; }
  const pct = Math.round((r.confidence || 0) * 100);
  const gate = Math.round((r.threshold || 0.85) * 100);
  el.classList.remove("hidden");
  el.innerHTML = `
    <img src="${r.preview_url}" alt="Rejected preview">
    <div class="reject-body">
      <strong>🛡️ Filtered Out (${pct}% &lt; ${gate}% Minimum Match)</strong>
      <div class="meta-line">Top guess: ${escapeHtml(r.species || "None")} (${pct}%). Not added to Feed or Life List. Hold a clear bird photo ~22 cm away in bright light and snap again!</div>
      <div style="display:flex;gap:8px;flex-wrap:wrap">
        <button class="btn btn-subtle" onclick="promoteRejected()" data-tooltip="Manually override the 85% filter and save this bench photo">Save Anyway (Manual ID)</button>
        <button class="btn btn-danger" onclick="state.lastRejected=null;renderRejectBanner()" data-tooltip="Discard this rejected preview">Dismiss</button>
      </div>
    </div>`;
}

function renderFeed(sightings) {
  const query = (document.getElementById("search-input").value || "").toLowerCase().trim();
  const speciesList = [...new Set(sightings.map((s) => s.user_corrected_species || s.verified_species))];

  const pillsEl = document.getElementById("filter-pills");
  const pills = [
    { id: "all", label: `All (${sightings.length})`, tip: "Show all verified bird sightings" },
    { id: "fav", label: `♥ Favorites (${sightings.filter((s) => s.favorite).length})`, tip: "Show only sightings you starred as favorites" },
    ...speciesList.slice(0, 5).map((sp) => ({ id: "sp:" + sp, label: sp, tip: `Filter sightings to ${sp}` }))
  ];
  pillsEl.innerHTML = pills
    .map(
      (p) =>
        `<button class="pill ${state.filter === p.id ? "active" : ""}" data-tooltip="${escapeHtml(p.tip)}" onclick="state.filter='${escapeJs(p.id)}';renderAll()">${escapeHtml(p.label)}</button>`
    )
    .join("");

  const filtered = sightings.filter((s) => {
    const name = s.user_corrected_species || s.verified_species || "";
    if (state.filter === "fav" && !s.favorite) return false;
    if (state.filter.startsWith("sp:") && name !== state.filter.slice(3)) return false;
    if (query) {
      const hay = `${name} ${s.field_note || ""} ${s.user_notes || ""} ${s.behavior || ""}`.toLowerCase();
      if (!hay.includes(query)) return false;
    }
    return true;
  });

  const grid = document.getElementById("feed-grid");
  grid.classList.toggle("variant-b", state.variants.feed_layout === "B");
  if (!filtered.length) {
    grid.innerHTML = `<div class="empty-state" style="grid-column:1/-1">
      <h3 style="font-family:Georgia,serif;margin:0 0 8px">No verified bird sightings yet</h3>
      <p style="color:var(--ink-soft);max-width:460px;margin:0 auto 18px">
        Only clear matches ≥ ${Math.round((state.status?.min_confidence ?? 0.85) * 100)}% appear here.
        Hold a bright bird photo ~22 cm in front of your ESP32-S3 lens and click <b>Snap USB Photo</b>!
      </p>
      <button class="btn btn-primary" onclick="triggerUsbSnap()" data-tooltip="Pull a live photo straight from your plugged-in ESP32-S3 camera">📷 Snap Live USB Photo</button>
    </div>`;
    return;
  }

  grid.innerHTML = filtered
    .map((s) => {
      const name = s.user_corrected_species || s.verified_species || "Unknown";
      const pct = Math.round((s.classifier_confidence || 0) * 100);
      const dt = new Date(s.timestamp * 1000).toLocaleString([], {
        month: "short", day: "numeric", hour: "numeric", minute: "2-digit"
      });
      const confLabel =
        state.variants.confidence_display === "B"
          ? `${pct >= 92 ? "Verified High" : "Verified"} · ${pct}%`
          : `${pct}% match`;
      const rarity = getSpeciesRarity(name);
      const rarityHtml = state.flags.dev_rarity_badges
        ? state.variants.rarity_badge_style === "B"
          ? `<span class="rarity-xp-gold" onclick="event.stopPropagation();trackAbEvent('rarity_badge_style','xp_badge_click')">${rarity.icon} +${rarity.xp} XP · ${rarity.tier}</span>`
          : `<span class="rarity-pill" onclick="event.stopPropagation();trackAbEvent('rarity_badge_style','pill_click')">${rarity.icon} ${rarity.tier}</span>`
        : "";
      return `<article class="bird-card">
        <div class="photo-wrap" onclick="openLightbox('${escapeJs(s.id)}')" data-tooltip="Open full-resolution photo, Top-3 AI scores, and edit tools">
          <img src="${s.image_path}" alt="${escapeHtml(name)}" loading="lazy">
          <div class="photo-badges">
            <div style="display:flex;gap:5px;flex-wrap:wrap;align-items:center">
              <span class="conf-pill">${confLabel}</span>
              ${rarityHtml}
            </div>
            <div style="display:flex;gap:6px;align-items:center">
              ${s.is_sample ? `<span class="sample-tag">DEMO</span>` : ""}
              <button class="fav-btn ${s.favorite ? "is-fav" : ""}" data-tooltip="${s.favorite ? "Remove from Favorites" : "Save to Favorites"}" onclick="event.stopPropagation();toggleFavorite('${escapeJs(s.id)}', ${s.favorite ? "false" : "true"})" aria-label="Favorite sighting">
                ${s.favorite ? "♥" : "♡"}
              </button>
            </div>
          </div>
        </div>
        <div class="card-body">
          <h3 class="species-name">${escapeHtml(name)}</h3>
          <div class="meta-line">${dt} ${s.distance_mm ? `• ${s.distance_mm} mm` : ""}</div>
          <p class="field-note">${escapeHtml(s.user_notes || s.field_note || s.behavior || "")}</p>
          <div class="card-footer">
            <span style="color:var(--ink-soft)">${s.is_sample ? "Sample tour card" : escapeHtml(s.trigger_reason)}</span>
            <button class="text-link" onclick="openLightbox('${escapeJs(s.id)}')" data-tooltip="Inspect Top-3 AI predictions, correct species ID, or add notes">Details &amp; Edit →</button>
          </div>
        </div>
      </article>`;
    })
    .join("");
}

function renderLifeListAndTrackers(sightings, lifelist) {
  const uniqueCount = lifelist.length;
  const target = uniqueCount < 10 ? 10 : uniqueCount < 25 ? 25 : 50;
  const rank =
    uniqueCount === 0 ? "Sanctuary Ready"
    : uniqueCount < 3 ? "Backyard Spotter"
    : uniqueCount < 10 ? "Field Naturalist"
    : "Master Ornithologist";

  document.getElementById("milestone-rank").textContent = rank;
  document.getElementById("milestone-count").textContent = `${uniqueCount} / ${target} species`;
  document.getElementById("milestone-fill").style.width = `${Math.min(100, Math.round((uniqueCount / target) * 100))}%`;

  const hasCardinal = lifelist.some((x) => x.species.toLowerCase().includes("cardinal"));
  const hasHighConf = sightings.some((s) => (s.classifier_confidence || 0) >= 0.92);
  const hasEarly = sightings.some((s) => new Date(s.timestamp * 1000).getHours() < 9);
  const hasFav = sightings.some((s) => s.favorite);

  const badges = [
    { icon: "🌱", title: "First Visitor", desc: "Log 1 verified bird", ok: sightings.length >= 1 },
    { icon: "🦜", title: "3-Species Flock", desc: "3 unique species", ok: uniqueCount >= 3 },
    { icon: "❤️", title: "Cardinal Club", desc: "Spot a Cardinal", ok: hasCardinal },
    { icon: "🎯", title: "Sharp Focus", desc: "≥ 92% AI match", ok: hasHighConf },
    { icon: "🌅", title: "Dawn Chorus", desc: "Morning visitor", ok: hasEarly },
    { icon: "⭐", title: "Curator", desc: "Favorite a sighting", ok: hasFav }
  ];
  document.getElementById("achievements-grid").innerHTML = badges
    .map(
      (b) => `<div class="ach-badge ${b.ok ? "unlocked" : ""}" data-tooltip="${b.ok ? "Unlocked: " : "Locked: "}${escapeHtml(b.desc)}">
        <span class="ach-icon">${b.icon}</span>
        <span class="ach-title">${b.title}</span>
        <span class="ach-desc">${b.desc}</span>
      </div>`
    )
    .join("");

  const hours = state.showcaseActive
    ? [0, 0, 0, 0, 0, 1, 3, 6, 5, 4, 2, 2, 1, 2, 3, 5, 4, 2, 1, 0, 0, 0, 0, 0]
    : state.analytics?.hourly_histogram || new Array(24).fill(0);
  const maxH = Math.max(1, ...hours);
  document.getElementById("hour-chart").innerHTML = hours
    .map((cnt, hr) => {
      const hPct = cnt ? Math.max(12, Math.round((cnt / maxH) * 100)) : 5;
      const label = `${hr === 0 ? 12 : hr > 12 ? hr - 12 : hr}${hr < 12 ? " AM" : " PM"}: ${cnt} visit${cnt === 1 ? "" : "s"}`;
      return `<div class="hour-bar-col" data-tooltip="${label}">
        <div class="hour-bar ${cnt === 0 ? "zero" : ""}" style="height:${hPct}%"></div>
      </div>`;
    })
    .join("");

  const lg = document.getElementById("life-grid");
  if (!lifelist.length) {
    lg.innerHTML = `<div class="empty-state" style="grid-column:1/-1">Your discovered species will appear here as verified birds visit.</div>`;
    return;
  }
  lg.innerHTML = lifelist
    .map((x) => {
      const first = new Date(x.first_seen * 1000).toLocaleDateString([], { month: "short", day: "numeric" });
      const bestPct = Math.round((x.best_confidence || 0) * 100);
      return `<div class="life-card">
        <img src="${x.best_image || "/static/samples/cardinal.jpg"}" alt="${escapeHtml(x.species)}">
        <div>
          <div style="font-family:Georgia,serif;font-weight:700;font-size:16px">${escapeHtml(x.species)}</div>
          <div class="meta-line">${x.visits} visit${x.visits === 1 ? "" : "s"} • Peak ${bestPct}% • First seen ${first}</div>
        </div>
      </div>`;
    })
    .join("");
}

function renderTelemetry(st, confPct) {
  const batText = st.battery_valid && st.battery_mv > 0
    ? `${st.battery_pct}% (${(st.battery_mv / 1000).toFixed(2)} V)`
    : (st.raw_d3_mv > 0 ? `USB / No Divider (D3: ${(st.raw_d3_mv / 1000).toFixed(2)} V)` : "USB-C / No VBAT Divider");
  const solarText = st.battery_valid
    ? (st.solar_charging ? "☀️ Charging (Solar Active)" : "🔋 Battery Standby")
    : "Check 100kΩ/100kΩ D3 Midpoint";
  const rows = [
    ["Active Feeder ID", st.device_id || state.activeDeviceId || DEFAULT_DEVICE_ID],
    ["Connection", st.online ? "Online" : "USB Bench / Deep Sleep"],
    ["Battery", batText],
    ["Solar Status", solarText],
    ["Wi-Fi Signal", st.rssi ? `${st.rssi} dBm` : "No u.FL Antenna / USB Mode"],
    ["Firmware", `v${st.fw_version || "1.0.0"}`],
    ["Last Contact", st.last_seen ? new Date(st.last_seen * 1000).toLocaleString() : "Never"]
  ];
  document.getElementById("telemetry-rows").innerHTML = rows
    .map(([k, v]) => `<div class="kv-row"><span>${k}</span><strong>${escapeHtml(v)}</strong></div>`)
    .join("");
}

function renderWebLiveCamera(st) {
  const dot = document.getElementById("web-cam-dot");
  const pill = document.getElementById("web-cam-device-pill");
  const sub = document.getElementById("web-cam-sub");
  const img = document.getElementById("web-cam-img");
  const empty = document.getElementById("web-cam-empty");
  const ipInput = document.getElementById("web-lan-ip");
  const btn = document.getElementById("web-lan-toggle-btn");
  if (!dot || !img || !empty) return;

  if (ipInput && !ipInput.value) {
    const savedIp = localStorage.getItem(STORAGE_WEB_LAN_IP) || "";
    if (savedIp) ipInput.value = savedIp;
  }

  const devId = st?.device_id || state.activeDeviceId || DEFAULT_DEVICE_ID;
  const isOnline = Boolean(st?.online || state.lanStreamActive);
  dot.classList.toggle("idle", !isOnline);
  if (pill) {
    const batTxt = st?.battery_valid && st?.battery_mv
      ? ` · ${st.solar_charging ? "☀️" : "🔋"} ${st.battery_pct}%`
      : "";
    const rssiTxt = st?.rssi ? ` · ${st.rssi} dBm` : "";
    pill.textContent = state.lanStreamActive
      ? `LIVE LAN · ${ipInput?.value?.trim() || devId}`
      : (st?.last_seen ? `${devId}${batTxt}${rssiTxt}` : "Waiting for feeder...");
  }
  if (btn) {
    btn.textContent = state.lanStreamActive ? "⏹ Stop LAN" : "▶ Stream LAN";
  }

  if (state.lanStreamActive) {
    return; // Managed by setInterval LAN frame puller
  }

  if (st?.has_latest_frame && st?.latest_image_url) {
    const ts = st.last_seen ? new Date(st.last_seen * 1000).toLocaleTimeString() : "just now";
    if (sub) sub.textContent = `Latest cloud camera snapshot from ${devId} (updated ${ts}). Enter local IP for direct live video.`;
    img.onload = () => {
      img.style.display = "block";
      empty.style.display = "none";
    };
    img.onerror = () => {
      img.style.display = "none";
      empty.style.display = "block";
    };
    img.src = `${st.latest_image_url}?t=${Date.now()}`;
  } else {
    img.style.display = "none";
    empty.style.display = "block";
  }
}

function refreshWebCameraFrame() {
  const ipInput = document.getElementById("web-lan-ip");
  const img = document.getElementById("web-cam-img");
  const empty = document.getElementById("web-cam-empty");
  if (!img || !empty) return;

  if (state.lanStreamActive) {
    const rawIp = (ipInput?.value || "").trim().replace(/^https?:\/\//i, "").replace(/\/.*$/, "");
    if (!rawIp) return;
    img.onload = () => {
      img.style.display = "block";
      empty.style.display = "none";
    };
    img.src = `http://${rawIp}/snap?t=${Date.now()}`;
    return;
  }
  renderWebLiveCamera(state.status || {});
}

function toggleWebLanStream() {
  const ipInput = document.getElementById("web-lan-ip");
  const sub = document.getElementById("web-cam-sub");
  if (state.lanStreamActive) {
    state.lanStreamActive = false;
    if (state.lanStreamTimer) {
      clearInterval(state.lanStreamTimer);
      state.lanStreamTimer = null;
    }
    renderWebLiveCamera(state.status || {});
    return;
  }
  const rawIp = (ipInput?.value || "").trim().replace(/^https?:\/\//i, "").replace(/\/.*$/, "");
  if (!rawIp) {
    alert("Enter your feeder's local IP address (shown on its OLED screen, e.g. 192.168.1.50).");
    return;
  }
  localStorage.setItem(STORAGE_WEB_LAN_IP, rawIp);
  state.lanStreamActive = true;
  if (sub) sub.textContent = `Streaming live directly from http://${rawIp}/snap on your home Wi-Fi.`;
  renderWebLiveCamera(state.status || {});
  refreshWebCameraFrame();
  state.lanStreamTimer = setInterval(refreshWebCameraFrame, 700);
}

// ============================================================================
// 6. LIGHTBOX & ACTIONS
// ============================================================================
function openLightbox(id) {
  const s = getEffectiveSightings().find((x) => x.id === id);
  if (!s) return;
  const name = s.user_corrected_species || s.verified_species || "Unknown";
  let top3 = [];
  try { top3 = JSON.parse(s.top3_json || "[]"); } catch {}

  const barsHtml = top3.length
    ? top3
        .map((c) => {
          const p = Math.round((c.confidence || 0) * 100);
          return `<div class="conf-bar-row">
            <div style="display:flex;justify-content:space-between"><span>${escapeHtml(c.species)}</span><strong>${p}%</strong></div>
            <div class="conf-bar-track"><div class="conf-bar-fill" style="width:${p}%"></div></div>
          </div>`;
        })
        .join("")
    : "";

  let compareHtml = "";
  if (state.flags.dev_species_compare) {
    const cmp = getSpeciesCompareInfo(name);
    const cmpVar = state.variants.compare_layout || "A";
    trackAbEvent("compare_layout", "drawer_viewed");
    if (cmpVar === "A") {
      compareHtml = `<div class="compare-box">
        <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:6px">
          <strong style="font-size:12.5px">🔎 Look-Alike Guide: vs. ${escapeHtml(cmp.lookAlike)}</strong>
          <span class="dev-pill-tag">Dev A/B · Var A</span>
        </div>
        <p style="font-size:12.5px;color:var(--ink-soft);margin:0">${escapeHtml(cmp.tip)}</p>
      </div>`;
    } else {
      compareHtml = `<div class="compare-box">
        <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:6px">
          <strong style="font-size:12.5px">✅ Field-Mark Verification Checklist (vs. ${escapeHtml(cmp.lookAlike)})</strong>
          <span class="dev-pill-tag">Dev A/B · Var B</span>
        </div>
        ${cmp.marks.map((mk, idx) => `<label class="compare-check-row" onclick="this.classList.toggle('checked');trackAbEvent('compare_layout','mark_checked_${idx}')">
          <input type="checkbox" style="width:16px;height:16px;accent-color:#25A168">
          <span>${escapeHtml(mk)}</span>
        </label>`).join("")}
      </div>`;
    }
  }

  document.getElementById("lightbox-content").innerHTML = `
    <img class="modal-img" src="${s.image_path}" alt="${escapeHtml(name)}">
    <div class="modal-pad">
      <div style="display:flex;justify-content:space-between;align-items:center;gap:10px">
        <h2 id="lb-title" style="font-family:Georgia,serif;margin:0">${escapeHtml(name)}</h2>
        <button class="btn btn-subtle" onclick="closeLightbox()" data-tooltip="Close details view">✕ Close</button>
      </div>
      <div class="meta-line">${new Date(s.timestamp * 1000).toLocaleString()} • ${s.distance_mm || 220} mm focal zone</div>
      <p style="margin:10px 0">${escapeHtml(s.field_note || "")}</p>
      ${s.plumage_notes ? `<p style="font-size:13px;color:var(--ink-soft)"><b>Plumage:</b> ${escapeHtml(s.plumage_notes)}</p>` : ""}
      ${barsHtml ? `<div style="margin:14px 0"><strong style="font-size:12px;text-transform:uppercase;color:var(--ink-soft)">Top-3 AI Match Scores</strong>${barsHtml}</div>` : ""}
      ${compareHtml}
      ${
        s.is_sample
          ? `<p class="meta-line">Sample preview card — stays visible until your first real bird photo is captured.</p>`
          : `
        <div class="form-group">
          <label for="lb-species">Correct Species Name</label>
          <input id="lb-species" type="text" value="${escapeHtml(name)}">
        </div>
        <div class="form-group">
          <label for="lb-notes">Personal Field Journal Note</label>
          <input id="lb-notes" type="text" value="${escapeHtml(s.user_notes || "")}" placeholder="e.g., Arrived right after refilling sunflower seeds">
        </div>
        <div style="display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap">
          <div style="display:flex;gap:8px">
            <button class="btn btn-primary" onclick="saveSightingEdit('${escapeJs(s.id)}')" data-tooltip="Save species correction and personal note">Save Changes</button>
            <a class="btn btn-subtle" href="${s.image_path}" download="${escapeHtml(name)}.jpg" data-tooltip="Download full-resolution JPEG photo">Download</a>
          </div>
          <button class="btn btn-danger" onclick="deleteSighting('${escapeJs(s.id)}')" data-tooltip="Permanently remove this sighting">Delete</button>
        </div>`
      }
    </div>`;
  document.getElementById("lightbox").classList.remove("hidden");
}

function closeLightbox() {
  document.getElementById("lightbox").classList.add("hidden");
}

async function triggerUsbSnap() {
  document.getElementById("hdr-status").textContent = "Capturing live photo from ESP32-S3 over USB-C...";
  try {
    const res = await fetch("/api/v1/usb-snap", { method: "POST" });
    const rawText = await res.text();
    let data = null;
    try {
      data = rawText ? JSON.parse(rawText) : {};
    } catch {
      data = { detail: rawText || `HTTP ${res.status} server error` };
    }
    if (!res.ok) {
      alert("USB Snap Error (" + res.status + "): " + (data.detail || JSON.stringify(data)));
    } else if (!data.accepted) {
      state.lastRejected = data;
      showTab("feed");
    } else {
      // Actual verified photo captured -> clear samples!
      state.lastRejected = null;
      autoClearSamplesOnRealCapture();
      showTab("feed");
    }
  } catch (e) {
    alert("USB Snap failed: " + (e.message || e));
  }
  refreshAll();
}

async function promoteRejected() {
  const r = state.lastRejected;
  if (!r) return;
  const label = prompt("Enter species name to save this bench photo:", r.species || "Test Bird");
  if (!label || !label.trim()) return;
  await fetch("/api/v1/sightings/promote", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      sighting_id: r.sighting_id,
      species: label.trim(),
      confidence: r.confidence || 0
    })
  });
  state.lastRejected = null;
  autoClearSamplesOnRealCapture();
  refreshAll();
}

async function toggleFavorite(id, fav) {
  if (id.startsWith("sample-")) {
    const item = SAMPLE_SIGHTINGS.find((x) => x.id === id);
    if (item) item.favorite = fav ? 1 : 0;
    renderAll();
    return;
  }
  await fetch(`/api/v1/sightings/${id}`, {
    method: "PATCH",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ favorite: fav })
  });
  refreshAll();
}

async function saveSightingEdit(id) {
  const species = document.getElementById("lb-species").value.trim();
  const user_notes = document.getElementById("lb-notes").value.trim();
  await fetch(`/api/v1/sightings/${id}`, {
    method: "PATCH",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ species, user_notes })
  });
  closeLightbox();
  refreshAll();
}

async function deleteSighting(id) {
  if (!confirm("Delete this sighting permanently?")) return;
  await fetch(`/api/v1/sightings/${id}`, { method: "DELETE" });
  closeLightbox();
  refreshAll();
}

async function saveSettings() {
  const min_confidence = parseInt(document.getElementById("set-min-conf").value, 10) / 100.0;
  const country_iso3 = document.getElementById("set-country").value.trim().toUpperCase();
  const admin1_region = document.getElementById("set-region").value.trim().toUpperCase();
  const cooldown_sec = parseInt(document.getElementById("set-cooldown").value, 10) || 30;
  const devId = state.activeDeviceId || DEFAULT_DEVICE_ID;
  const headers = { "Content-Type": "application/json" };
  if (state.isDev) headers["X-Api-Key"] = "dev-feeder-key";
  const res = await fetch(`/api/v1/feeder/settings/${encodeURIComponent(devId)}`, {
    method: "PATCH",
    headers,
    body: JSON.stringify({ min_confidence, country_iso3, admin1_region, cooldown_sec })
  });
  pushUserPreferencesPatch({ min_confidence, country_iso3, admin1_region });
  if (!res.ok) {
    const err = await res.json().catch(() => ({}));
    alert(`Feeder settings update failed (${res.status}): ${err.detail || "Check API key / local Wi-Fi"}`);
  } else {
    alert(`Settings saved for ${devId}! Auto-accept gate is now ≥ ${Math.round(min_confidence * 100)}%.`);
  }
  refreshAll();
}

async function queueRemoteSnap() {
  const devId = state.activeDeviceId || DEFAULT_DEVICE_ID;
  const headers = {};
  if (state.isDev) headers["X-Api-Key"] = "dev-feeder-key";
  const res = await fetch(`/api/v1/feeder/check/${encodeURIComponent(devId)}`, { method: "POST", headers });
  if (!res.ok) {
    const err = await res.json().catch(() => ({}));
    alert(`Could not queue snapshot (${res.status}): ${err.detail || "Check API key / local Wi-Fi"}`);
  } else {
    alert(`Remote Wi-Fi snapshot queued for ${devId}'s next wake.`);
  }
  refreshAll();
}

function escapeHtml(str) {
  return String(str ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}
function escapeJs(str) {
  return String(str ?? "").replace(/\\/g, "\\\\").replace(/'/g, "\\'");
}

// ============================================================================
// 7. HIDDEN LAZY-LOADED 3D ASSEMBLY STAGE (ZERO STARTUP COST!)
//    Loads Three.js & builds the 3D scene ONLY when the user clicks the bird icon!
// ============================================================================
let cadViewerInstance = null;
let cadLoading = false;

async function openHidden3DShowcase() {
  closeTourOnly();
  const stage = document.getElementById("cad-stage");
  stage.setAttribute("aria-hidden", "false");
  document.body.classList.add("cad-open");

  const startInBlueprint = Boolean(state.flags.dev_cad_blueprint && state.variants.cad_default_view === "B");
  trackAbEvent("cad_default_view", "cad_open");

  if (!cadViewerInstance && !cadLoading) {
    cadLoading = true;
    const card = document.getElementById("cad-annotation-card");
    if (card) card.innerHTML = `<div class="cad-anno-empty">Initializing High-Detail 3D Printed &amp; Blueprint CAD Assembly...</div>`;
    try {
      const mod = await import("/static/cad_viewer.js");
      cadViewerInstance = new mod.AvianLens3DViewer(stage, { initialBlueprint: startInBlueprint });
      cadViewerInstance.selectPart(null);
      cadViewerInstance.start();
    } catch (err) {
      if (card) card.innerHTML = `<div class="cad-anno-empty">3D Viewer Error: ${escapeHtml(String(err))}</div>`;
    } finally {
      cadLoading = false;
    }
  } else if (cadViewerInstance) {
    cadViewerInstance.blueprintMode = startInBlueprint;
    const bpBtn = document.getElementById("cad-btn-blueprint");
    if (bpBtn) bpBtn.classList.toggle("active", startInBlueprint);
    cadViewerInstance._applyRenderMode();
    cadViewerInstance.start();
  }
}

function closeHidden3DShowcase() {
  document.body.classList.remove("cad-open");
  document.getElementById("cad-stage").setAttribute("aria-hidden", "true");
  if (cadViewerInstance) cadViewerInstance.pause();
}

window.addEventListener("keydown", (e) => {
  if (e.key === "Escape") {
    if (document.body.classList.contains("cad-open")) {
      closeHidden3DShowcase();
      return;
    }
    closeLightbox();
    closeDevLabModal();
    if (state.tourOpen) closeTourOnly();
  }
});

applyTheme();
initTooltips();
Promise.all([initFlagsAndAuth(), initExperiments()]).then(() => refreshAll(true));
setInterval(() => refreshAll(false), 6000);
setInterval(applyTheme, 300000); // Re-evaluate time-based Auto Night Mode every 5 min
