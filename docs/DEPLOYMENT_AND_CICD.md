# Deployment, Prod/Dev Segregation & CI/CD Guide

## 1. Branching & Release Workflow

```text
  feat/*  or  proto/v0-christmas-demo
               │
               ▼  (Pull Request -> CI runs pytest + JS check + ESP32 firmware build)
             [dev]  ────► Auto-deploys to DEV / STAGING (Live A/B Switcher visible)
               │
               ▼  (Verify on dev URL -> Open PR dev -> main)
            [main]  ────► Auto-deploys to PRODUCTION (Clean friend-facing HTTPS site)
```

- **Local Side-by-Side Testing:**
  - **Prod (`:8000`, `backend/data/prod`):** `./scripts/run_prod.sh`
  - **Dev (`:8001`, `backend/data/dev`, auto-reload + A/B Switcher bar):** `./scripts/run_dev.sh`

---

## 2. Option A (Recommended): Free Public HTTPS via GitHub + Render.com (Always Online)

1. **Create a GitHub repo** (e.g., `avianlens-s3`) and push both branches:
   ```bash
   cd /Users/nathanGillespie/projects/birdhouse
   git remote add origin https://github.com/<your-username>/avianlens-s3.git
   git push -u origin main
   git push -u origin dev
   ```
2. **Protect `main` on GitHub:** Repo Settings → Branches → Add Branch Protection Rule for `main` → check **Require a pull request before merging** and **Require status checks (`backend-ci`, `frontend-ci`, `firmware-ci`)**.
3. **1-Click Deploy Both Environments on Render:**
   - Sign in at https://render.com with GitHub → **New → Blueprint** → select `avianlens-s3`.
   - Render reads [`render.yaml`](../render.yaml) and automatically provisions:
     - **Production:** `https://avianlens-prod.onrender.com` *(tracks `main`, `APP_ENV=prod` — share this link with your friend!)*
     - **Staging / Dev:** `https://avianlens-dev.onrender.com` *(tracks `dev`, `APP_ENV=dev` — includes the live A/B Switcher bar for your QA!)*
4. *(Optional)* In GitHub Repo Settings → Secrets → Actions, add `RENDER_DEV_DEPLOY_HOOK` and `RENDER_PROD_DEPLOY_HOOK` (copied from each Render service's Settings) and turn off Render's direct auto-deploy so deployments ONLY fire after GitHub Actions CI passes!

---

## 3. Option B: Instant 10-Second Friend Link Right From Your Mac (Zero Accounts!)

Want your friend to test your **local Prod server (`:8000`)** right this second before setting up GitHub/Render? Install Cloudflare Tunnel (~30 MB, no account needed):

```bash
brew install cloudflared
cloudflared tunnel --url http://localhost:8000
```
Cloudflare immediately prints a public HTTPS URL like `https://silver-meadow-bird.trycloudflare.com` that forwards straight to your local **Prod (`:8000`)** server (leaving your **Dev (`:8001`)** server completely private!).

---

## 4. Option C: Local Home-Wi-Fi Household Hub (`http://avianlens.local:8000`)

Give any friend or family member their own 100% private local bird database — whenever you join their Wi-Fi and open `http://avianlens.local:8000`, you automatically see **their** backyard birds:

```bash
# On a Raspberry Pi (Zero 2 W / Pi 4 / Pi 5) on that home's Wi-Fi:
git clone https://github.com/speedmonster45/birdhouse.git ~/avianlens
cd ~/avianlens && sudo ./scripts/install_local_hub.sh
```

This sets the local mDNS hostname to `avianlens.local`, installs the lightweight LiteRT backend (`~150 MB`), and enables an auto-starting `systemd` service on port `8000`.

---

## 5. A/B Testing Workflow
- **Active Experiments** are configured in [`backend/app/experiments.py`](../backend/app/experiments.py):
  - `confidence_display`: Variant `A` (`94% match`) vs Variant `B` (`Verified High · 94%`)
  - `feed_layout`: Variant `A` (3-col editorial grid) vs Variant `B` (wide photo showcase)
- **Live Preview in Dev:** Open your Dev URL (`http://localhost:8001` or `avianlens-dev.onrender.com`) and use the purple **DEV / STAGING** bar at the top to toggle `Badge: A/B` and `Layout: A/B` live.
- **Measure Results:** Visit `/api/v1/experiments/summary` to compare per-variant exposures and clicks before promoting a winning variant to `main`!
