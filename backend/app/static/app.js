const DEVICE_ID = "feeder-01";
const STORAGE_TOUR_DONE = "avianlens_tour_done_v1";
const STORAGE_SHOWCASE = "avianlens_showcase_on_v1";
const STORAGE_THEME = "avianlens_theme_v1";

// Curated demo samples shown ONLY during first-time guided tour (auto-cleared on tour end / user update / toggle off)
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
    field_note: "Chickadees remember thousands of hidden seed caches across winter using seasonal hippocampus growth.",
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
    field_note: "Strict seed eaters that molt twice a year — turning brilliant gold in spring and soft olive in winter.",
    favorite: 1,
    user_notes: ""
  }
];

const TOUR_STEPS = [
  {
    tab: "feed",
    title: "Welcome to AvianLens S3",
    body: "Meet your smart backyard bird sanctuary! We've loaded 3 sample bird visits so you can explore every feature right now. Notice our strict ≥ 85% AI accuracy gate — blurry frames, wind, and squirrels are automatically rejected."
  },
  {
    tab: "feed",
    title: "Interactive Sightings & Lightbox",
    body: "Filter by species or favorites, or tap any bird card to open the full-res field guide modal with Top-3 AI confidence scores, plumage notes, personal journal notes, and 1-tap species correction."
  },
  {
    tab: "lifelist",
    title: "Life List Milestones & Activity Trackers",
    body: "Every unique bird you discover unlocks yard badges, advances your Backyard Birder progress bar, and charts peak visiting hours across the day."
  },
  {
    tab: "settings",
    title: "Live USB Camera, Wi-Fi & 85% Filter Control",
    body: "Even before attaching your Wi-Fi antenna, tap 'Snap USB Photo' anytime to pull a real live photo from your ESP32-S3 camera. You can tune the 85% confidence slider, region geofence, or dark theme right here."
  },
  {
    tab: "feed",
    title: "Ready for Real Visitors!",
    body: "Clicking Finish below clears the sample birds so your feed stays 100% real. You can always replay this guided showcase from Settings when presenting your feeder!"
  }
];

let state = {
  tab: "feed",
  filter: "all",
  sightings: [],
  lifelist: [],
  analytics: null,
  status: null,
  tourStep: 0,
  showcaseActive: false,
  lastRejected: null
};

// --- Theme Management ---
function initTheme() {
  const saved = localStorage.getItem(STORAGE_THEME) || "light";
  document.documentElement.setAttribute("data-theme", saved);
  document.getElementById("theme-btn").textContent = saved === "dark" ? "☀️" : "🌙";
}
function toggleTheme() {
  const cur = document.documentElement.getAttribute("data-theme") || "light";
  const next = cur === "dark" ? "light" : "dark";
  localStorage.setItem(STORAGE_THEME, next);
  document.documentElement.setAttribute("data-theme", next);
  document.getElementById("theme-btn").textContent = next === "dark" ? "☀️" : "🌙";
}

// --- Showcase & Tour Lifecycle (Auto-Disappears on Tour End / User Update / Settings Off) ---
function initShowcaseState(realSightingsCount) {
  const tourDone = localStorage.getItem(STORAGE_TOUR_DONE) === "1";
  const explicit = localStorage.getItem(STORAGE_SHOWCASE);
  if (explicit === "0") {
    state.showcaseActive = false;
  } else if (explicit === "1") {
    state.showcaseActive = true;
  } else {
    // First visit with no real birds yet -> enable showcase & launch guided tour automatically!
    state.showcaseActive = !tourDone && realSightingsCount === 0;
  }
  const chk = document.getElementById("toggle-showcase");
  if (chk) chk.checked = state.showcaseActive;
  document.getElementById("demo-banner").classList.toggle("hidden", !state.showcaseActive);

  if (state.showcaseActive && !tourDone) {
    openTour(0);
  }
}

function disableShowcase(reason) {
  localStorage.setItem(STORAGE_TOUR_DONE, "1");
  localStorage.setItem(STORAGE_SHOWCASE, "0");
  state.showcaseActive = false;
  const chk = document.getElementById("toggle-showcase");
  if (chk) chk.checked = false;
  document.getElementById("demo-banner").classList.add("hidden");
  document.getElementById("tour-modal").classList.add("hidden");
  renderAll();
}

function onToggleShowcase(enabled) {
  if (!enabled) {
    disableShowcase("settings_off");
  } else {
    localStorage.setItem(STORAGE_SHOWCASE, "1");
    state.showcaseActive = true;
    document.getElementById("demo-banner").classList.remove("hidden");
    renderAll();
  }
}

function replayTour() {
  localStorage.setItem(STORAGE_SHOWCASE, "1");
  state.showcaseActive = true;
  document.getElementById("toggle-showcase").checked = true;
  document.getElementById("demo-banner").classList.remove("hidden");
  renderAll();
  openTour(0);
}

function openTour(stepIdx) {
  state.tourStep = stepIdx;
  const s = TOUR_STEPS[stepIdx];
  showTab(s.tab);
  document.getElementById("tour-pill").textContent = `STEP ${stepIdx + 1} OF ${TOUR_STEPS.length}`;
  document.getElementById("tour-title").textContent = s.title;
  document.getElementById("tour-body").textContent = s.body;
  document.getElementById("tour-prev").style.visibility = stepIdx === 0 ? "hidden" : "visible";
  document.getElementById("tour-next").textContent =
    stepIdx === TOUR_STEPS.length - 1 ? "Finish & Clear Samples" : "Next →";
  document.getElementById("tour-dots").innerHTML = TOUR_STEPS.map(
    (_, i) => `<span class="tour-dot ${i === stepIdx ? "active" : ""}"></span>`
  ).join("");
  document.getElementById("tour-modal").classList.remove("hidden");
}

function stepTour(delta) {
  const next = state.tourStep + delta;
  if (next >= TOUR_STEPS.length) {
    disableShowcase("completed");
    showTab("feed");
    return;
  }
  if (next >= 0) openTour(next);
}

// --- Navigation ---
function showTab(t) {
  state.tab = t;
  for (const name of ["feed", "lifelist", "settings"]) {
    document.getElementById("tab-" + name).classList.toggle("hidden", name !== t);
    document.getElementById("nav-" + name).classList.toggle("active", name === t);
  }
}

// --- Data Loading ---
async function refreshAll(isInitial = false) {
  try {
    const [sightings, lifelist, analytics, status] = await Promise.all([
      fetch("/api/v1/sightings").then((r) => r.json()),
      fetch("/api/v1/lifelist").then((r) => r.json()),
      fetch("/api/v1/analytics?device_id=" + DEVICE_ID).then((r) => r.json()),
      fetch("/api/v1/feeder/status/" + DEVICE_ID).then((r) => r.json())
    ]);
    state.sightings = sightings;
    state.lifelist = lifelist;
    state.analytics = analytics;
    state.status = status;

    // Sync settings inputs cleanly
    const confPct = Math.round((status.min_confidence ?? 0.85) * 100);
    document.getElementById("set-min-conf").value = confPct;
    document.getElementById("conf-readout").textContent = confPct + "%";
    if (status.country_iso3) document.getElementById("set-country").value = status.country_iso3;
    if (status.admin1_region) document.getElementById("set-region").value = status.admin1_region;
    if (status.cooldown_sec) document.getElementById("set-cooldown").value = status.cooldown_sec;

    if (isInitial) {
      initShowcaseState(sightings.length);
    } else if (sightings.length > 0 && localStorage.getItem(STORAGE_SHOWCASE) !== "1") {
      // Real bird arrived -> auto-hide showcase!
      state.showcaseActive = false;
      document.getElementById("demo-banner").classList.add("hidden");
    }

    renderAll();
  } catch (e) {
    document.getElementById("hdr-status").textContent = "Backend disconnected";
  }
}

function getEffectiveSightings() {
  return state.showcaseActive ? [...SAMPLE_SIGHTINGS, ...state.sightings] : state.sightings;
}

function getEffectiveLifeList() {
  if (!state.showcaseActive) return state.lifelist;
  const map = new Map();
  for (const s of getEffectiveSightings()) {
    const name = s.user_corrected_species || s.verified_species;
    const prev = map.get(name) || {
      species: name,
      visits: 0,
      first_seen: s.timestamp,
      last_seen: s.timestamp,
      best_confidence: 0,
      best_image: s.image_path,
      favorites: 0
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

// --- Rendering ---
function renderAll() {
  const st = state.status || {};
  const confPct = Math.round((st.min_confidence ?? 0.85) * 100);
  const sightings = getEffectiveSightings();
  const lifelist = getEffectiveLifeList();

  // Header
  const dot = document.getElementById("hdr-dot");
  dot.classList.toggle("idle", !st.online);
  document.getElementById("hdr-status").textContent = st.last_seen
    ? `${st.online ? "Connected" : "Idle"} • v${st.fw_version || "1.0"} • Gate ≥ ${confPct}%`
    : `USB Camera Ready • Gate ≥ ${confPct}%`;

  // Hero Bento
  document.getElementById("stat-species").textContent = lifelist.length;
  document.getElementById("stat-visits").textContent = sightings.length;
  document.getElementById("stat-gate-hint").textContent = `Strict ≥ ${confPct}% AI match gate`;
  document.getElementById("stat-rejected").textContent =
    (state.analytics?.rejected_count || 0) + (state.showcaseActive ? 14 : 0);
  document.getElementById("stat-battery").textContent = st.battery_pct
    ? `${st.battery_pct}%`
    : "USB";
  document.getElementById("stat-rssi").textContent = st.rssi
    ? `${st.rssi} dBm Wi-Fi`
    : "Direct USB-C Demo Mode";

  renderRejectBanner();
  renderFeed(sightings);
  renderLifeListAndTrackers(sightings, lifelist);
  renderTelemetry(st, confPct);
}

function renderRejectBanner() {
  const el = document.getElementById("reject-banner");
  const r = state.lastRejected;
  if (!r) {
    el.classList.add("hidden");
    return;
  }
  const pct = Math.round((r.confidence || 0) * 100);
  const gate = Math.round((r.threshold || 0.85) * 100);
  el.classList.remove("hidden");
  el.innerHTML = `
    <img src="${r.preview_url}" alt="Rejected preview">
    <div class="reject-body">
      <strong>🛡️ Filtered Out (${pct}% &lt; ${gate}% Minimum Match)</strong>
      <div class="meta-line">Top guess: ${escapeHtml(r.species || "None")} (${pct}%). Not added to your Feed or Life List. Point at a well-lit bird ~22 cm away and snap again!</div>
      <div style="display:flex;gap:8px;flex-wrap:wrap">
        <button class="btn btn-subtle" onclick="promoteRejected()">Save Anyway (Manual ID)</button>
        <button class="btn btn-danger" onclick="state.lastRejected=null;renderRejectBanner()">Dismiss</button>
      </div>
    </div>`;
}

function renderFeed(sightings) {
  const query = (document.getElementById("search-input").value || "").toLowerCase().trim();
  const speciesList = [...new Set(sightings.map((s) => s.user_corrected_species || s.verified_species))];

  // Filter Pills
  const pillsEl = document.getElementById("filter-pills");
  const pills = [
    { id: "all", label: `All (${sightings.length})` },
    { id: "fav", label: `♥ Favorites (${sightings.filter((s) => s.favorite).length})` },
    ...speciesList.slice(0, 5).map((sp) => ({ id: "sp:" + sp, label: sp }))
  ];
  pillsEl.innerHTML = pills
    .map(
      (p) =>
        `<button class="pill ${state.filter === p.id ? "active" : ""}" onclick="state.filter='${escapeJs(p.id)}';renderAll()">${escapeHtml(p.label)}</button>`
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
  if (!filtered.length) {
    grid.innerHTML = `<div class="empty-state" style="grid-column:1/-1">
      <h3 style="font-family:Georgia,serif;margin:0 0 8px">No verified bird sightings yet</h3>
      <p style="color:var(--ink-soft);max-width:460px;margin:0 auto 18px">
        Only clear matches ≥ ${Math.round((state.status?.min_confidence ?? 0.85) * 100)}% appear here.
        Hold a bright bird photo ~22 cm in front of your ESP32-S3 lens and click <b>Snap USB Photo</b>!
      </p>
      <button class="btn btn-primary" onclick="triggerUsbSnap()">📷 Snap Live USB Photo</button>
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
      return `<article class="bird-card">
        <div class="photo-wrap" onclick="openLightbox('${escapeJs(s.id)}')">
          <img src="${s.image_path}" alt="${escapeHtml(name)}" loading="lazy">
          <div class="photo-badges">
            <span class="conf-pill">${pct}% match</span>
            <div style="display:flex;gap:6px;align-items:center">
              ${s.is_sample ? `<span class="sample-tag">DEMO</span>` : ""}
              <button class="fav-btn ${s.favorite ? "is-fav" : ""}" onclick="event.stopPropagation();toggleFavorite('${escapeJs(s.id)}', ${s.favorite ? "false" : "true"})" aria-label="Favorite sighting">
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
            <button class="text-link" onclick="openLightbox('${escapeJs(s.id)}')">Details &amp; Edit →</button>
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
    uniqueCount === 0
      ? "Sanctuary Ready"
      : uniqueCount < 3
      ? "Backyard Spotter"
      : uniqueCount < 10
      ? "Field Naturalist"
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
      (b) => `<div class="ach-badge ${b.ok ? "unlocked" : ""}">
        <span class="ach-icon">${b.icon}</span>
        <span class="ach-title">${b.title}</span>
        <span class="ach-desc">${b.desc}</span>
      </div>`
    )
    .join("");

  // 24-Hour Peak Chart
  const hours = state.showcaseActive
    ? [0, 0, 0, 0, 0, 1, 3, 6, 5, 4, 2, 2, 1, 2, 3, 5, 4, 2, 1, 0, 0, 0, 0, 0]
    : state.analytics?.hourly_histogram || new Array(24).fill(0);
  const maxH = Math.max(1, ...hours);
  document.getElementById("hour-chart").innerHTML = hours
    .map((cnt, hr) => {
      const hPct = cnt ? Math.max(12, Math.round((cnt / maxH) * 100)) : 5;
      const label = `${hr === 0 ? 12 : hr > 12 ? hr - 12 : hr}${hr < 12 ? "a" : "p"}: ${cnt} visits`;
      return `<div class="hour-bar-col" title="${label}">
        <div class="hour-bar ${cnt === 0 ? "zero" : ""}" style="height:${hPct}%"></div>
      </div>`;
    })
    .join("");

  // Species Cards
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
  const rows = [
    ["Connection", st.online ? "Online" : "USB Bench / Deep Sleep"],
    ["Battery", st.battery_mv ? `${st.battery_pct}% (${st.battery_mv} mV)` : "USB-C Powered"],
    ["Wi-Fi Signal", st.rssi ? `${st.rssi} dBm` : "No u.FL Antenna / USB Mode"],
    ["Firmware", `v${st.fw_version || "1.0.0"}`],
    ["Active AI Match Gate", `≥ ${confPct}%`],
    ["Frames Auto-Filtered", `${st.rejected_count || 0}`],
    ["Last Contact", st.last_seen ? new Date(st.last_seen * 1000).toLocaleString() : "Never"]
  ];
  document.getElementById("telemetry-rows").innerHTML = rows
    .map(([k, v]) => `<div class="kv-row"><span>${k}</span><strong>${escapeHtml(v)}</strong></div>`)
    .join("");
}

// --- Lightbox Modal ---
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

  document.getElementById("lightbox-content").innerHTML = `
    <img class="modal-img" src="${s.image_path}" alt="${escapeHtml(name)}">
    <div class="modal-pad">
      <div style="display:flex;justify-content:space-between;align-items:center;gap:10px">
        <h2 id="lb-title" style="font-family:Georgia,serif;margin:0">${escapeHtml(name)}</h2>
        <button class="btn btn-subtle" onclick="closeLightbox()">✕ Close</button>
      </div>
      <div class="meta-line">${new Date(s.timestamp * 1000).toLocaleString()} • ${s.distance_mm || 220} mm focal zone</div>
      <p style="margin:10px 0">${escapeHtml(s.field_note || "")}</p>
      ${s.plumage_notes ? `<p style="font-size:13px;color:var(--ink-soft)"><b>Plumage:</b> ${escapeHtml(s.plumage_notes)}</p>` : ""}
      ${barsHtml ? `<div style="margin:14px 0"><strong style="font-size:12px;text-transform:uppercase;color:var(--ink-soft)">Top-3 AI Match Scores</strong>${barsHtml}</div>` : ""}
      ${
        s.is_sample
          ? `<p class="meta-line">This is a guided tour sample card. Capture a real photo or finish the tour to edit real sightings.</p>`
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
            <button class="btn btn-primary" onclick="saveSightingEdit('${escapeJs(s.id)}')">Save Changes</button>
            <a class="btn btn-subtle" href="${s.image_path}" download="${escapeHtml(name)}.jpg">Download</a>
          </div>
          <button class="btn btn-danger" onclick="deleteSighting('${escapeJs(s.id)}')">Delete</button>
        </div>`
      }
    </div>`;
  document.getElementById("lightbox").classList.remove("hidden");
}

function closeLightbox() {
  document.getElementById("lightbox").classList.add("hidden");
}

// --- Actions (Automatically turn off first-time Demo Showcase when user updates app!) ---
async function triggerUsbSnap() {
  disableShowcase("user_snapped_photo");
  document.getElementById("hdr-status").textContent = "Capturing live photo from ESP32-S3 over USB-C...";
  try {
    const res = await fetch("/api/v1/usb-snap", { method: "POST" });
    const data = await res.json();
    if (!res.ok) {
      alert("USB Snap Error: " + (data.detail || JSON.stringify(data)));
    } else if (!data.accepted) {
      state.lastRejected = data;
      showTab("feed");
    } else {
      state.lastRejected = null;
      showTab("feed");
    }
  } catch (e) {
    alert("USB Snap failed: " + e);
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
  refreshAll();
}

async function toggleFavorite(id, fav) {
  if (id.startsWith("sample-")) {
    const item = SAMPLE_SIGHTINGS.find((x) => x.id === id);
    if (item) item.favorite = fav ? 1 : 0;
    renderAll();
    return;
  }
  disableShowcase("user_updated");
  await fetch(`/api/v1/sightings/${id}`, {
    method: "PATCH",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ favorite: fav })
  });
  refreshAll();
}

async function saveSightingEdit(id) {
  disableShowcase("user_updated");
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
  disableShowcase("user_updated");
  await fetch(`/api/v1/sightings/${id}`, { method: "DELETE" });
  closeLightbox();
  refreshAll();
}

async function saveSettings() {
  disableShowcase("settings_updated");
  const min_confidence = parseInt(document.getElementById("set-min-conf").value, 10) / 100.0;
  const country_iso3 = document.getElementById("set-country").value.trim().toUpperCase();
  const admin1_region = document.getElementById("set-region").value.trim().toUpperCase();
  const cooldown_sec = parseInt(document.getElementById("set-cooldown").value, 10) || 30;
  await fetch(`/api/v1/feeder/settings/${DEVICE_ID}`, {
    method: "PATCH",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ min_confidence, country_iso3, admin1_region, cooldown_sec })
  });
  alert(`Settings saved! Auto-accept gate is now ≥ ${Math.round(min_confidence * 100)}%.`);
  refreshAll();
}

async function queueRemoteSnap() {
  disableShowcase("user_updated");
  await fetch(`/api/v1/feeder/check/${DEVICE_ID}`, { method: "POST" });
  alert("Remote Wi-Fi snapshot queued for the feeder's next wake.");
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

window.addEventListener("keydown", (e) => {
  if (e.key === "Escape") {
    closeLightbox();
    if (!document.getElementById("tour-modal").classList.contains("hidden")) {
      disableShowcase("esc");
    }
  }
});

initTheme();
refreshAll(true);
setInterval(() => refreshAll(false), 6000);
