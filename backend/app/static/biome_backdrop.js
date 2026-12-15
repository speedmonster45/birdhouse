// ============================================================================
// AVIANLENS S3 — LIVING Z-DEPTH PARALLAX BIOME BACKDROP (WEB DEV)
// Draws multi-layer landscapes (NC Blue Ridge, MN Northwoods + Aurora,
// Carolina Coast ≤10 mi, MN Lake Superior North Shore, Swamps & Sax-Zim Bog,
// AZ Sonoran Desert, National Park Woods) with scroll-linked Z parallax,
// gentle horizontal drift, seasonal particles, and biome-native animated birds!
// ============================================================================
(function () {
  const BIOME_LIST = [
    { id: "nc_blue_ridge", label: "🏔️ NC Blue Ridge", birds: "Red-tailed Hawk & Scarlet Tanager" },
    { id: "mn_northwoods", label: "🌲 MN Northwoods", birds: "Common Loon & Bald Eagle" },
    { id: "nc_coast_ocean", label: "🌊 Carolina Coast", birds: "Brown Pelican & Laughing Gull" },
    { id: "mn_north_shore", label: "⛵ MN North Shore", birds: "Herring Gull & Peregrine Falcon" },
    { id: "swamp_wetlands", label: "🌿 Swamp & Bog", birds: "Great Blue Heron & Prothonotary Warbler" },
    { id: "az_desert", label: "🌵 AZ Sonoran Desert", birds: "Harris's Hawk & Vermilion Flycatcher" },
    { id: "national_park", label: "🏞️ National Park", birds: "Golden Eagle & Mountain Bluebird" },
    { id: "classic", label: "🏡 Classic Sanctuary", birds: "Northern Cardinal & Chickadee" }
  ];

  const SEASON_LIST = [
    { id: "spring", label: "🌸 Spring" },
    { id: "summer", label: "☀️ Summer" },
    { id: "autumn", label: "🍁 Autumn" },
    { id: "winter", label: "❄️ Winter" }
  ];

  function currentCalendarSeason() {
    const m = new Date().getMonth() + 1;
    if (m >= 3 && m <= 5) return "spring";
    if (m >= 6 && m <= 8) return "summer";
    if (m >= 9 && m <= 11) return "autumn";
    return "winter";
  }

  class BiomeBackdropEngine {
    constructor() {
      this.canvas = null;
      this.ctx = null;
      this.enabled = false;
      this.biome = localStorage.getItem("avianlens_web_biome_v1") || "nc_blue_ridge";
      this.season = localStorage.getItem("avianlens_web_season_v1") || currentCalendarSeason();
      this.rafId = null;
      this.startTs = performance.now();
      this._boundResize = () => this.resize();
      this._boundTick = (now) => this.tick(now);
    }

    init() {
      this.canvas = document.getElementById("biome-backdrop-canvas");
      if (!this.canvas) return;
      this.ctx = this.canvas.getContext("2d");
      window.addEventListener("resize", this._boundResize);
      this.resize();
    }

    resize() {
      if (!this.canvas) return;
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      this.w = window.innerWidth;
      this.h = window.innerHeight;
      this.canvas.width = Math.floor(this.w * dpr);
      this.canvas.height = Math.floor(this.h * dpr);
      this.canvas.style.width = `${this.w}px`;
      this.canvas.style.height = `${this.h}px`;
      if (this.ctx) this.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    }

    setEnabled(on) {
      this.enabled = Boolean(on);
      if (!this.canvas) this.init();
      if (!this.canvas) return;
      this.canvas.classList.toggle("hidden", !this.enabled);
      document.body.classList.toggle("biome-backdrop-active", this.enabled);
      if (this.enabled) {
        this.resize();
        if (!this.rafId) this.rafId = requestAnimationFrame(this._boundTick);
      } else if (this.rafId) {
        cancelAnimationFrame(this.rafId);
        this.rafId = null;
      }
    }

    cycleBiome() {
      const idx = BIOME_LIST.findIndex((b) => b.id === this.biome);
      this.biome = BIOME_LIST[(idx + 1) % BIOME_LIST.length].id;
      localStorage.setItem("avianlens_web_biome_v1", this.biome);
      return this.getCurrentBiomeMeta();
    }

    cycleSeason() {
      const idx = SEASON_LIST.findIndex((s) => s.id === this.season);
      this.season = SEASON_LIST[(idx + 1) % SEASON_LIST.length].id;
      localStorage.setItem("avianlens_web_season_v1", this.season);
      return this.getCurrentSeasonMeta();
    }

    getCurrentBiomeMeta() {
      return BIOME_LIST.find((b) => b.id === this.biome) || BIOME_LIST[0];
    }

    getCurrentSeasonMeta() {
      return SEASON_LIST.find((s) => s.id === this.season) || SEASON_LIST[0];
    }

    isNight() {
      return (document.documentElement.getAttribute("data-theme") || "light") === "dark";
    }

    tick(now) {
      if (!this.enabled) {
        this.rafId = null;
        return;
      }
      this.rafId = requestAnimationFrame(this._boundTick);
      if (document.hidden || !this.ctx || !this.w || !this.h) return;

      const t = (now - this.startTs) * 0.001;
      const scrollY = window.scrollY || 0;
      this.draw(t, scrollY);
    }

    clamp(v, lo, hi) {
      return Math.max(lo, Math.min(hi, v));
    }

    skyColors(biome, season, night) {
      if (night) {
        if (biome === "az_desert") return ["#0D0A1A", "#1D1530", "#2B1D36"];
        if (biome === "nc_coast_ocean" || biome === "mn_north_shore") return ["#05101B", "#0C2236", "#133249"];
        if (biome === "mn_northwoods") return ["#051014", "#0B2329", "#112E34"];
        if (biome === "swamp_wetlands") return ["#0A100A", "#162116", "#1D2B1B"];
        return ["#081312", "#112422", "#172F2B"];
      }
      if (biome === "az_desert") return ["#E8B98E", "#F5DAC0", "#FAF3EA"];
      if (biome === "nc_coast_ocean") return ["#A9D9E8", "#DCF0F4", "#F7F4EC"];
      if (biome === "mn_north_shore") return ["#B3CFE6", "#DDEAF5", "#F2F5F8"];
      if (biome === "swamp_wetlands") return ["#CBD6BC", "#E5EBDC", "#F4F3EB"];
      if (biome === "nc_blue_ridge") return season === "autumn" ? ["#C6D5E3", "#E7DFD3", "#F3F2EE"] : ["#B6CFE0", "#DCE8F0", "#F2F5F7"];
      if (biome === "mn_northwoods") return ["#BBD7D0", "#DFECE8", "#F4F6F3"];
      return ["#CBE2D6", "#E8EFE8", "#F6F4EE"];
    }

    birdsForBiome(biome, night) {
      switch (biome) {
        case "nc_blue_ridge":
          return [
            { speed: 26, yFrac: 0.21, scale: 1.35, flapHz: 0.9, color: night ? "#99AFC2" : "#4A3728", style: "hawk", phase: 0.2, right: true },
            { speed: 44, yFrac: 0.35, scale: 0.9, flapHz: 5.2, color: "#D14D2F", style: "songbird", phase: 2.3, right: false },
            { speed: 40, yFrac: 0.43, scale: 0.85, flapHz: 4.9, color: "#2563EB", style: "songbird", phase: 4.8, right: true }
          ];
        case "mn_northwoods":
          return [
            { speed: 52, yFrac: 0.27, scale: 1.2, flapHz: 3.4, color: night ? "#A7F3D0" : "#1B2B26", style: "loon", phase: 0.3, right: true },
            { speed: 51, yFrac: 0.31, scale: 1.08, flapHz: 3.4, color: night ? "#A7F3D0" : "#1B2B26", style: "loon", phase: 0.85, right: true },
            { speed: 24, yFrac: 0.18, scale: 1.48, flapHz: 0.8, color: night ? "#E2E8F0" : "#2B2118", style: "hawk", phase: 3.5, right: false }
          ];
        case "nc_coast_ocean":
          return [
            { speed: 34, yFrac: 0.33, scale: 1.28, flapHz: 1.5, color: night ? "#BAE6FD" : "#4A433B", style: "pelican", phase: 0.0, right: true },
            { speed: 34, yFrac: 0.36, scale: 1.2, flapHz: 1.5, color: night ? "#BAE6FD" : "#4A433B", style: "pelican", phase: 0.7, right: true },
            { speed: 42, yFrac: 0.22, scale: 0.96, flapHz: 2.8, color: night ? "rgba(255,255,255,0.65)" : "rgba(255,255,255,0.92)", style: "pelican", phase: 3.9, right: false }
          ];
        case "mn_north_shore":
          return [
            { speed: 38, yFrac: 0.26, scale: 1.1, flapHz: 2.4, color: night ? "rgba(255,255,255,0.72)" : "rgba(255,255,255,0.92)", style: "pelican", phase: 1.0, right: true },
            { speed: 62, yFrac: 0.20, scale: 1.15, flapHz: 3.8, color: night ? "#93C5FD" : "#1E293B", style: "loon", phase: 2.7, right: false },
            { speed: 35, yFrac: 0.34, scale: 0.98, flapHz: 2.6, color: night ? "rgba(255,255,255,0.68)" : "rgba(255,255,255,0.88)", style: "pelican", phase: 5.1, right: true }
          ];
        case "swamp_wetlands":
          return [
            { speed: 22, yFrac: 0.25, scale: 1.45, flapHz: 1.2, color: night ? "#A3E685" : "#465C6E", style: "heron", phase: 0.4, right: true },
            { speed: 45, yFrac: 0.41, scale: 0.82, flapHz: 5.5, color: "#EAB308", style: "songbird", phase: 2.2, right: false },
            { speed: 42, yFrac: 0.46, scale: 0.78, flapHz: 5.1, color: "#F59E0B", style: "songbird", phase: 4.9, right: true }
          ];
        case "az_desert":
          return [
            { speed: 24, yFrac: 0.19, scale: 1.42, flapHz: 0.85, color: night ? "#F07B4A" : "#542B1D", style: "hawk", phase: 0.3, right: true },
            { speed: 44, yFrac: 0.37, scale: 0.88, flapHz: 5.0, color: "#E11D48", style: "songbird", phase: 2.8, right: false },
            { speed: 28, yFrac: 0.26, scale: 1.24, flapHz: 1.0, color: night ? "#F4B44E" : "#6B3A26", style: "hawk", phase: 4.5, right: true }
          ];
        case "national_park":
          return [
            { speed: 23, yFrac: 0.18, scale: 1.52, flapHz: 0.75, color: night ? "#F5C66E" : "#3D2B1F", style: "hawk", phase: 0.9, right: true },
            { speed: 42, yFrac: 0.34, scale: 0.88, flapHz: 4.8, color: "#38BDF8", style: "songbird", phase: 3.1, right: false },
            { speed: 39, yFrac: 0.41, scale: 0.84, flapHz: 5.0, color: "#D97706", style: "songbird", phase: 5.2, right: true }
          ];
        default:
          return [
            { speed: 40, yFrac: 0.27, scale: 0.95, flapHz: 4.8, color: "#D14D2F", style: "songbird", phase: 0.3, right: true },
            { speed: 45, yFrac: 0.36, scale: 0.82, flapHz: 5.4, color: night ? "#9BB2AC" : "#263834", style: "songbird", phase: 2.7, right: false },
            { speed: 36, yFrac: 0.21, scale: 0.9, flapHz: 4.4, color: "#E89B2D", style: "songbird", phase: 4.4, right: true }
          ];
      }
    }

    drawPine(ctx, x, baseY, w, h, color) {
      ctx.fillStyle = color;
      ctx.beginPath();
      ctx.moveTo(x, baseY - h);
      ctx.lineTo(x + w * 0.36, baseY - h * 0.62);
      ctx.lineTo(x + w * 0.22, baseY - h * 0.62);
      ctx.lineTo(x + w * 0.46, baseY - h * 0.30);
      ctx.lineTo(x + w * 0.30, baseY - h * 0.30);
      ctx.lineTo(x + w * 0.56, baseY);
      ctx.lineTo(x - w * 0.56, baseY);
      ctx.lineTo(x - w * 0.30, baseY - h * 0.30);
      ctx.lineTo(x - w * 0.46, baseY - h * 0.30);
      ctx.lineTo(x - w * 0.22, baseY - h * 0.62);
      ctx.lineTo(x - w * 0.36, baseY - h * 0.62);
      ctx.closePath();
      ctx.fill();
    }

    drawSaguaro(ctx, x, baseY, h, color) {
      ctx.fillStyle = color;
      ctx.strokeStyle = color;
      ctx.lineCap = "round";
      ctx.lineJoin = "round";
      ctx.beginPath();
      ctx.roundRect(x - 5, baseY - h, 10, h, 5);
      ctx.fill();
      ctx.lineWidth = 7;
      ctx.beginPath();
      ctx.moveTo(x - 2, baseY - h * 0.48);
      ctx.lineTo(x - 16, baseY - h * 0.48);
      ctx.lineTo(x - 16, baseY - h * 0.78);
      ctx.moveTo(x + 2, baseY - h * 0.36);
      ctx.lineTo(x + 15, baseY - h * 0.36);
      ctx.lineTo(x + 15, baseY - h * 0.64);
      ctx.stroke();
    }

    drawCypress(ctx, x, baseY, h, t, color) {
      ctx.fillStyle = color;
      ctx.beginPath();
      ctx.moveTo(x - 11, baseY);
      ctx.lineTo(x - 3, baseY - h);
      ctx.lineTo(x + 3, baseY - h);
      ctx.lineTo(x + 11, baseY);
      ctx.closePath();
      ctx.fill();
      ctx.beginPath();
      ctx.ellipse(x, baseY - h - 2, 32, 12, 0, 0, Math.PI * 2);
      ctx.fill();
      const sway = Math.sin(t * 0.9 + x * 0.04) * 3.5;
      ctx.strokeStyle = color;
      ctx.lineWidth = 2;
      for (const dx of [-18, -6, 8, 20]) {
        ctx.beginPath();
        ctx.moveTo(x + dx, baseY - h + 4);
        ctx.quadraticCurveTo(x + dx + sway * 0.5, baseY - h + 16, x + dx + sway, baseY - h + 28);
        ctx.stroke();
      }
    }

    draw(t, scrollY) {
      const ctx = this.ctx;
      const w = this.w;
      const h = this.h;
      const night = this.isNight();
      const biome = this.biome;
      const season = this.season;

      // 1. Sky
      const [c0, c1, c2] = this.skyColors(biome, season, night);
      const grad = ctx.createLinearGradient(0, 0, 0, h);
      grad.addColorStop(0, c0);
      grad.addColorStop(0.55, c1);
      grad.addColorStop(1, c2);
      ctx.fillStyle = grad;
      ctx.fillRect(0, 0, w, h);

      // 2. Celestial + Aurora (Z = 0.05)
      const zCel = -this.clamp(scrollY * 0.05, -70, 70);
      if (night) {
        for (let i = 0; i < 40; i++) {
          const sx = (((i * 97 + 19) % 100) / 100) * w;
          const sy = (((i * 53 + 7) % 52) / 100) * h + zCel * 0.4;
          const tw = 0.3 + 0.6 * (0.5 + 0.5 * Math.sin(t * (1.1 + (i % 5) * 0.35) + i));
          ctx.fillStyle = `rgba(255,255,255,${tw.toFixed(2)})`;
          ctx.beginPath();
          ctx.arc(sx, sy, i % 6 === 0 ? 1.8 : 1.1, 0, Math.PI * 2);
          ctx.fill();
        }
        if (biome === "mn_northwoods" || biome === "mn_north_shore") {
          for (let b = 0; b < 2; b++) {
            ctx.strokeStyle = b === 0 ? "rgba(52,211,153,0.20)" : "rgba(56,189,248,0.16)";
            ctx.lineWidth = 26;
            ctx.lineCap = "round";
            ctx.beginPath();
            const by = h * (0.14 + b * 0.08) + zCel;
            for (let x = 0; x <= w; x += 28) {
              const y = by + Math.sin(x * 0.01 + t * (0.5 + b * 0.25) + b * 1.4) * 20;
              if (x === 0) ctx.moveTo(x, y);
              else ctx.lineTo(x, y);
            }
            ctx.stroke();
          }
        }
        const mx = w * 0.84, my = h * 0.16 + zCel;
        ctx.fillStyle = "rgba(255,244,212,0.12)";
        ctx.beginPath(); ctx.arc(mx, my, 42, 0, Math.PI * 2); ctx.fill();
        ctx.fillStyle = "rgba(255,247,224,0.82)";
        ctx.beginPath(); ctx.arc(mx, my, 16, 0, Math.PI * 2); ctx.fill();
      } else {
        const sx = w * 0.82, sy = h * 0.16 + zCel;
        ctx.fillStyle = biome === "az_desert" ? "rgba(245,158,11,0.18)" : "rgba(255,232,163,0.22)";
        ctx.beginPath(); ctx.arc(sx, sy, 58, 0, Math.PI * 2); ctx.fill();
        ctx.fillStyle = biome === "az_desert" ? "rgba(245,158,11,0.44)" : "rgba(255,232,163,0.52)";
        ctx.beginPath(); ctx.arc(sx, sy, 26, 0, Math.PI * 2); ctx.fill();
        ctx.fillStyle = "rgba(255,255,255,0.34)";
        for (let i = 0; i < 4; i++) {
          const cx = ((t * (6 + i * 2) + i * 260) % (w + 220)) - 110;
          const cy = h * (0.12 + i * 0.055) + zCel * 0.6;
          ctx.beginPath(); ctx.roundRect(cx, cy, 98, 22, 11); ctx.fill();
          ctx.beginPath(); ctx.ellipse(cx + 36, cy - 3, 24, 15, 0, 0, Math.PI * 2); ctx.fill();
        }
      }

      // 3. Far Horizon Layer (Z = 0.14)
      const zFar = -this.clamp(scrollY * 0.14, -90, 90);
      const farDrift = (t * 7) % w;
      const baseH = h * 0.62 + zFar;
      if (biome === "az_desert") {
        ctx.fillStyle = night ? "rgba(53,34,54,0.85)" : "rgba(201,136,107,0.42)";
        for (const tile of [-1, 0, 1]) {
          const ox = tile * w - farDrift;
          ctx.beginPath();
          ctx.moveTo(ox, h); ctx.lineTo(ox, baseH + 10);
          ctx.lineTo(ox + w * 0.16, baseH - 48); ctx.lineTo(ox + w * 0.35, baseH - 48);
          ctx.lineTo(ox + w * 0.44, baseH + 4); ctx.lineTo(ox + w * 0.62, baseH - 64);
          ctx.lineTo(ox + w * 0.80, baseH - 64); ctx.lineTo(ox + w * 0.90, baseH + 6);
          ctx.lineTo(ox + w, baseH + 10); ctx.lineTo(ox + w, h); ctx.closePath();
          ctx.fill();
        }
      } else if (biome === "nc_coast_ocean" || biome === "mn_north_shore") {
        ctx.fillStyle = night
          ? (biome === "nc_coast_ocean" ? "rgba(12,53,71,0.85)" : "rgba(19,47,82,0.85)")
          : (biome === "nc_coast_ocean" ? "rgba(47,140,163,0.32)" : "rgba(47,102,158,0.34)");
        ctx.fillRect(0, baseH - 10, w, h - baseH + 30);
        ctx.strokeStyle = night ? "rgba(255,255,255,0.14)" : "rgba(255,255,255,0.34)";
        ctx.lineWidth = 1.6;
        for (let row = 0; row < 4; row++) {
          const wy = baseH + row * 24;
          ctx.beginPath();
          for (let x = 0; x <= w; x += 24) {
            const y = wy + Math.sin(x * 0.025 + t * 1.4 + row) * 3.5;
            if (x === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
          }
          ctx.stroke();
        }
      } else {
        ctx.fillStyle = night ? "rgba(26,67,59,0.55)" : (biome === "nc_blue_ridge" ? "rgba(95,132,162,0.30)" : "rgba(26,67,59,0.20)");
        for (const tile of [-1, 0, 1]) {
          const ox = tile * w - farDrift;
          ctx.beginPath();
          ctx.moveTo(ox, h); ctx.lineTo(ox, baseH);
          ctx.quadraticCurveTo(ox + w * 0.18, baseH - 78, ox + w * 0.36, baseH - 22);
          ctx.quadraticCurveTo(ox + w * 0.55, baseH - 68, ox + w * 0.74, baseH - 12);
          ctx.quadraticCurveTo(ox + w * 0.88, baseH - 44, ox + w, baseH);
          ctx.lineTo(ox + w, h); ctx.closePath();
          ctx.fill();
        }
      }

      // 4. Midground Biome Layer (Trees / Cypress / Saguaro / Dunes — Z = 0.28)
      const zMid = -this.clamp(scrollY * 0.28, -110, 110);
      const midDrift = (t * 16) % w;
      const groundY = h * 0.76 + zMid;
      if (biome === "az_desert") {
        ctx.fillStyle = night ? "rgba(38,27,48,0.9)" : "rgba(217,169,126,0.40)";
        ctx.fillRect(0, groundY, w, h - groundY + 60);
        const cc = night ? "rgba(30,51,43,0.92)" : "rgba(78,122,86,0.52)";
        for (const tile of [-1, 0, 1]) {
          const ox = tile * w - midDrift;
          for (const [f, ch] of [[0.10, 74], [0.28, 56], [0.50, 82], [0.72, 62], [0.90, 70]]) {
            this.drawSaguaro(ctx, ox + w * f, groundY + 8, ch, cc);
          }
        }
      } else if (biome === "nc_coast_ocean") {
        ctx.fillStyle = night ? "rgba(22,44,56,0.9)" : "rgba(223,207,175,0.68)";
        for (const tile of [-1, 0, 1]) {
          const ox = tile * w - midDrift;
          ctx.beginPath();
          ctx.moveTo(ox, h); ctx.lineTo(ox, groundY);
          ctx.quadraticCurveTo(ox + w * 0.25, groundY - 38, ox + w * 0.5, groundY - 8);
          ctx.quadraticCurveTo(ox + w * 0.75, groundY - 30, ox + w, groundY);
          ctx.lineTo(ox + w, h); ctx.closePath(); ctx.fill();
        }
      } else if (biome === "swamp_wetlands") {
        ctx.fillStyle = night ? "rgba(17,28,19,0.92)" : "rgba(122,140,110,0.34)";
        ctx.fillRect(0, groundY, w, h - groundY + 60);
        const tc = night ? "rgba(27,43,27,0.92)" : "rgba(65,92,60,0.44)";
        for (const tile of [-1, 0, 1]) {
          const ox = tile * w - midDrift;
          for (let i = 0; i < 6; i++) {
            this.drawCypress(ctx, ox + w * (0.06 + i * 0.175), groundY + 12, 76 + ((i * 23) % 36), t, tc);
          }
        }
      } else {
        const treeCol = night
          ? "rgba(11,29,26,0.88)"
          : season === "autumn"
          ? "rgba(184,93,50,0.30)"
          : season === "winter"
          ? "rgba(76,107,117,0.32)"
          : "rgba(26,67,59,0.28)";
        const count = Math.max(10, Math.round(w / 100));
        for (const tile of [-1, 0, 1]) {
          const ox = tile * w - midDrift;
          for (let i = 0; i < count; i++) {
            const tx = ox + (i / count) * w + 20;
            this.drawPine(ctx, tx, groundY + 26, 28 + ((i * 13) % 18), 64 + ((i * 23) % 48), treeCol);
          }
        }
        ctx.fillStyle = treeCol;
        ctx.fillRect(0, groundY + 22, w, h - groundY + 60);
      }

      // 5. Biome-Specific Animated Birds!
      const zBird = -this.clamp(scrollY * 0.20, -80, 80);
      const span = w + 140;
      for (const b of this.birdsForBiome(biome, night)) {
        const rawX = (t * b.speed + b.phase * 120) % span;
        const x = b.right ? rawX - 70 : w + 70 - rawX;
        const bob = Math.sin(t * 2.0 + b.phase) * (b.style === "songbird" ? 11 : 5);
        const y = h * b.yFrac + bob + zBird;
        const flap = Math.sin(t * b.flapHz * Math.PI * 2 + b.phase);
        const dir = b.right ? 1 : -1;
        const s = b.scale;

        ctx.strokeStyle = b.color;
        ctx.fillStyle = b.color;
        ctx.lineCap = "round";
        ctx.beginPath();
        if (b.style === "hawk") {
          const ty = flap * 4.5 * s;
          ctx.lineWidth = 2.8 * s;
          ctx.moveTo(x - 18 * s, y + ty);
          ctx.quadraticCurveTo(x - 9 * s, y - 7 * s, x, y - 3 * s);
          ctx.quadraticCurveTo(x + 9 * s, y - 7 * s, x + 18 * s, y + ty);
          ctx.stroke();
        } else if (b.style === "heron") {
          const ty = flap * 9 * s;
          ctx.lineWidth = 2.4 * s;
          ctx.moveTo(x - 16 * s, y + ty);
          ctx.quadraticCurveTo(x - 7 * s, y - 8 * s, x, y - 2 * s);
          ctx.quadraticCurveTo(x + 7 * s, y - 8 * s, x + 16 * s, y + ty);
          ctx.stroke();
          ctx.lineWidth = 1.8 * s;
          ctx.beginPath();
          ctx.moveTo(x - dir * 14 * s, y + 2 * s);
          ctx.lineTo(x + dir * 11 * s, y - 1 * s);
          ctx.stroke();
        } else if (b.style === "loon") {
          const ty = flap * 7.5 * s;
          ctx.lineWidth = 2.2 * s;
          ctx.moveTo(x - 11 * s, y + ty);
          ctx.lineTo(x, y - 1 * s);
          ctx.lineTo(x + 11 * s, y + ty);
          ctx.stroke();
          ctx.beginPath(); ctx.ellipse(x, y, 6 * s, 1.8 * s, 0, 0, Math.PI * 2); ctx.fill();
        } else if (b.style === "pelican") {
          const ty = flap * 6.5 * s;
          ctx.lineWidth = 2.4 * s;
          ctx.moveTo(x - 15 * s, y + ty);
          ctx.quadraticCurveTo(x - 7 * s, y - 7 * s, x, y);
          ctx.quadraticCurveTo(x + 7 * s, y - 7 * s, x + 15 * s, y + ty);
          ctx.stroke();
        } else {
          const ty = flap * 7 * s;
          ctx.lineWidth = 2.2 * s;
          ctx.moveTo(x - 9 * s, y + ty);
          ctx.quadraticCurveTo(x - 4 * s, y - 5 * s, x, y);
          ctx.quadraticCurveTo(x + 4 * s, y - 5 * s, x + 9 * s, y + ty);
          ctx.stroke();
          ctx.beginPath(); ctx.ellipse(x, y, 3.2 * s, 1.6 * s, 0, 0, Math.PI * 2); ctx.fill();
        }
      }

      // 6. Seasonal Particles (Snow / Leaves / Petals / Summer Night Fireflies)
      for (let i = 0; i < 18; i++) {
        const seed = i * 41.7;
        if (season === "winter") {
          const x = Math.abs((seed * 23 + Math.sin(t * 0.9 + seed) * 20) % (w + 20));
          const y = (t * (20 + (i % 4) * 5) + seed * 13) % h;
          ctx.fillStyle = night ? "rgba(255,255,255,0.55)" : "rgba(255,255,255,0.75)";
          ctx.beginPath(); ctx.arc(x, y, i % 3 === 0 ? 2.4 : 1.5, 0, Math.PI * 2); ctx.fill();
        } else if (season === "autumn") {
          const x = Math.abs((seed * 29 + t * 14 + Math.sin(t * 1.4 + seed) * 24) % w);
          const y = (t * (16 + (i % 4) * 4) + seed * 17) % h;
          ctx.fillStyle = i % 2 === 0 ? "rgba(217,107,39,0.55)" : "rgba(234,179,8,0.55)";
          ctx.beginPath(); ctx.ellipse(x, y, 3.5, 2, 0.4, 0, Math.PI * 2); ctx.fill();
        } else if (season === "spring") {
          const x = Math.abs((seed * 31 + t * 15 + Math.cos(t * 1.2 + seed) * 18) % w);
          const y = (t * (14 + (i % 3) * 4) + seed * 15) % h;
          ctx.fillStyle = "rgba(249,168,212,0.58)";
          ctx.beginPath(); ctx.ellipse(x, y, 3, 1.8, 0.3, 0, Math.PI * 2); ctx.fill();
        } else if (season === "summer" && night) {
          const fx = (((i * 73 + 21) % 96) / 100) * w + Math.sin(t * 0.7 + seed) * 16;
          const fy = h * (0.48 + ((i * 31) % 44) / 100) + Math.cos(t * 0.8 + seed) * 12;
          const pulse = Math.max(0, Math.sin(t * 1.8 + seed));
          ctx.fillStyle = `rgba(253,224,71,${(pulse * 0.58).toFixed(2)})`;
          ctx.beginPath(); ctx.arc(fx, fy, 3, 0, Math.PI * 2); ctx.fill();
        }
      }
    }
  }

  window.AvianBiomeBackdrop = new BiomeBackdropEngine();
})();
