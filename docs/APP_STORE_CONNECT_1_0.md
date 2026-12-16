# App Store Connect — 1.0 Distribution Submission Kit (AvianLens S3)

Ready-to-paste copy and checklists for **App Store Connect → My Apps → AvianLens → Distribution → iOS App 1.0 Prepare for Submission**.

---

## 1. App Information & Version Metadata

- **Name**: `AvianLens S3`
- **Subtitle** *(max 30 chars)*: `Smart Backyard Bird Sanctuary` *(29 chars)*
- **Primary Category**: `Reference` *(or `Lifestyle`)*
- **Secondary Category**: `Education` *(optional)*
- **Copyright**: `© 2026 Nathan Gillespie`
- **Age Rating**: `4+` *(select **None** for all content categories)*

---

## 2. Promotional Text *(max 170 chars — editable anytime without a new build)*

```text
Identify backyard and trail birds by photo or song, launch audio scanning right from Control Center or Apple Watch, and explore our interactive 3D smart feeder.
```

---

## 3. Description *(copy & paste into Description)*

```text
Turn your backyard and favorite trails into an interactive bird sanctuary with AvianLens S3.

CAPTURE & IDENTIFY BIRDS ANYWHERE
• Phone Camera & Photo ID: Snap a photo or pick one from your library to identify birds and log them directly to your personal Life List.
• On-the-Go Bird Song Catcher: Record wild bird songs offline with a live 32-band acoustic spectrogram, frequency readout, and North American songbird acoustic field guide.
• Instant Control Center & Siri Shortcut: Add "Catch Bird Song" to iOS Control Center or your Lock Screen to jump straight into live audio scanning with one tap.

APPLE WATCH COMPANION & COMPLICATIONS
• Record wild bird songs right from your wrist and sync them seamlessly to your iPhone Life List.
• Add Watch Face Complications for one-tap audio scanning and your live species count.

UNIFIED LIFE LIST & BACKYARD SANCTUARY
• Automatic Day & Night theme cycle (Morning Meadow by day, Twilight Canopy at night).
• Track yard milestones, unlock ornithology badges, and view 24-hour peak visiting hours.
• Explore the interactive 3D Birdhouse & Northern Cardinal assembly viewer with exploded parts and annotations.
• Sync your Life List and preferences across iPhone and web using Sign in with Apple, Google, or Email.

OPTIONAL LOCAL WI-FI SMART FEEDER SUPPORT
• Pair an optional solar-powered AvianLens S3 bird feeder over Bluetooth LE to receive instant bird arrival alerts and live battery/Wi-Fi telemetry.
• Strict LAN-only security ensures physical feeder controls only operate on your own local home Wi-Fi network.
```

---

## 4. Keywords *(max 100 chars, comma-separated, no spaces after commas)*

```text
bird,birding,birdsong,bird id,feeder,ornithology,wildlife,cardinal,nature,life list,backyard,watch
```
*(98 characters)*

---

## 5. URLs (Live HTTPS Routes Built into Your Backend)

- **Support URL**: `https://avianlens-prod.onrender.com/support`
- **Privacy Policy URL**: `https://avianlens-prod.onrender.com/privacy`
- **Terms & Disclaimers URL**: `https://avianlens-prod.onrender.com/terms`
- **Marketing URL (SEO / SEM Landing Page)**: `https://avianlens-prod.onrender.com/marketing`

---

## 10. Scaling Past 6 Users & Instagram Showcase Workflow (Zero Server Overload!)

Once you grow past ~6 active users, **do NOT store raw user bird photos on Render's ephemeral local disk or proxy every image through FastAPI**:
1. **Object Storage + Free Edge CDN (Cloudflare R2 or AWS S3 + CloudFront)**:
   - Cloudflare R2 gives **10 GB free storage + zero egress fees**.
   - Compress uploads on-device to `1080px` WebP/JPEG (~120–180 KB) and store only the CDN URL in PostgreSQL `user_life_list.image_url`.
   - Result: Your Render FastAPI server only serves tiny JSON responses and handles **1,000+ users effortlessly** on the same small instance!
2. **Opt-In Community Showcase & Auto-Instagram Pipeline (GDPR-Compliant)**:
   - Add an explicit **"Share to AvianLens Showcase / Instagram"** opt-in toggle on individual sightings (required under GDPR — never auto-post private backyard photos without consent!).
   - When opted in + high confidence (`≥ 92%`), push the CDN image URL + species caption to a lightweight queue/webhook (Make.com / n8n / Cloudflare Worker → **Meta Instagram Graph API**) capped at **1–3 posts/day** so Instagram never rate-limits you and your Render server does zero image rendering!
   - `/marketing` reads `/api/v1/showcase/gallery` with `Cache-Control: public, max-age=300`, so Cloudflare/browser caching absorbs 99% of marketing traffic!

---

## 6. App Privacy ("Privacy Nutrition Label")

In **App Store Connect → App Privacy → Get Started**:
1. **Do you or your third-party partners collect data from this app?** → **Yes**
2. Select these data types:
   - **Contact Info → Email Address & Name**
     - Purpose: *App Functionality* (Account sign-in & Life List sync)
     - Linked to user's identity: **Yes**
     - Used for tracking: **No**
   - **User Content → Photos or Videos & Audio Data**
     - Purpose: *App Functionality* (Bird species identification & Life List)
     - Linked to user's identity: **Yes**
     - Used for tracking: **No**
   - **Location → Coarse Location**
     - Purpose: *App Functionality* (Optional regional location label & biome detection)
     - Linked to user's identity: **No**
     - Used for tracking: **No**
   - **Identifiers → User ID & Device ID**
     - Purpose: *App Functionality* (Account sync & APNs push notification delivery)
     - Linked to user's identity: **Yes**
     - Used for tracking: **No**

---

## 7. App Review Information (Critical for First-Try Approval!)

- **Sign-in required?** → **Uncheck** *(the app can be fully explored immediately without signing in, and also supports Sign in with Apple, Google, and Email sign-up)*.
- **Notes for App Review** *(paste verbatim)*:

```text
AvianLens S3 works completely standalone with NO external hardware required for review:
1. Tap "Listen" (or use the "Catch Bird Song" Control Center widget) to test live microphone recording and offline bird song matching.
2. Tap the Camera button in the top bar to test Phone Camera or Photo Library bird identification.
3. Tap the orange Bird icon in the top-left corner to open the interactive 3D Birdhouse & Northern Cardinal SceneKit viewer.
4. Browse the preloaded Sample Showcase cards and Guided Tour immediately without creating an account.
5. Sign in with Apple, Google SSO, and Email sign-up are optional for syncing the Life List across devices.

Optional Hardware Note: Bluetooth LE and Local Network permissions are only used if a user chooses to pair their own local ESP32-S3 smart bird feeder in Feeder & Settings. No feeder hardware is needed to review any core app features.
```

---

## 8. Export Compliance & Content Rights
- **Export Compliance**: Does your app use encryption? → **No** (`ITSAppUsesNonExemptEncryption = false` is set on all 4 targets).
- **Content Rights**: Does your app contain third-party content? → **No** (all bird models, sample showcase assets, and code are original/permissively licensed).
- **Advertising Identifier (IDFA)**: **No**.

---

## 9. Screenshots Needed
Take 3–5 clean screenshots directly on your **iPhone 14** (`1170 × 2532` — accepted for the **6.5" / 6.7" iPhone Display** slot in App Store Connect):
1. **Feed Tab** (showing sightings cards + Bento stats)
2. **Catch Song Tab** (showing live 32-band spectrogram)
3. **Interactive 3D Birdhouse & Cardinal Model** (exploded view!)
4. **Life List Tab** (milestones & badges)
5. *(Optional)* **Apple Watch** screenshot (`AvianLensWatch` Field Compass screen)
