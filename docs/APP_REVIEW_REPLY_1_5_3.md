# App Store Review Reply & Notes — AvianLens S3 (v1.5.3)

Copy-paste the **7-Point Response** below into both:
1. Your **App Store Connect Resolution Center reply**, and
2. **App Review Information → Notes** on your `1.5.3` version page.

---

## Physical-Device Screen Recording Checklist (~60–90 seconds on your iPhone 14)

Before replying, install **1.5.3 (Build 1)** from TestFlight on your iPhone 14 (latest iOS), start iOS Screen Recording, and capture these exact steps in one continuous clip:
1. **Cold Launch:** Tap the **AvianLens S3** app icon on the Home Screen.
2. **Typical User Flow (No Hardware Needed):**
   - Browse the **Feed** tab (Morning Meadow / Twilight Canopy theme, demo sightings, tap a bird card to view species details & field notes).
   - Tap the **Listen** (Audio Scanner) tab → tap **Catch Bird Song** for ~3 seconds → stop to show spectrogram & offline species match.
   - Tap the **Life List** tab (and Bird Activity Schedules / 3D CAD Showcase if desired).
   - *(Optional)* Tap **Snap** (iPhone Camera) to show on-the-go bird photo identification.
3. **Account Registration, Sign-In, Sync & Account Deletion (REQUIRED BY APPLE):**
   - Tap the **Account** icon → switch to **Create an Account** → register a fresh test email (e.g., `review-demo-test@example.com`, 8+ char password) → show signed-in profile card & tap **Sync Preferences & Life List Now**.
   - Tap **Sign Out**, then **Sign In** with the same credentials (or **Continue with Apple**) to demonstrate login.
   - Tap **Delete Account Permanently** → confirm **Delete Permanently** → show the confirmation toast and signed-out state.
4. Stop recording and attach the `.mov`/`.mp4` directly to your App Store Connect reply.

---

## Ready-to-Paste 7-Point App Review Reply & Notes

```text
Hello App Review Team,

Thank you for reviewing AvianLens S3 (v1.5.3). Please find the requested physical-device screen recording attached and all seven items documented below (also added to App Review Notes for future submissions):

1. Physical-Device Screen Recording:
Attached is a continuous screen recording captured on a physical iPhone running the latest iOS. It starts from launching the app on the Home Screen and demonstrates:
- Main Feed, Day/Night + seasonal biome themes, species detail cards, on-the-go Bird Song Audio Scanner, and Life List.
- Complete Account Registration, Sign Out, Sign In, Cloud Sync, and Permanent Account Deletion (Account → Delete Account Permanently) flows.
- Note: There is no public user-generated content (UGC) social feed and no paid/IAP content in the app (all sightings and audio clips are private to the user's own device/account).

2. App Purpose & Target Audience:
AvianLens S3 is a backyard birdwatching and wildlife identification companion app for hobbyist birdwatchers, families, and nature enthusiasts. It solves the problem of identifying visiting backyard birds and wild bird songs on the go without requiring expensive subscriptions or cloud-exposed home cameras. Users can photograph birds with their iPhone, record bird songs via the iPhone or Apple Watch companion (including Control Center shortcut), track their personal Species Life List, view regional bird activity schedules, and optionally pair a DIY local-network ESP32-S3 smart bird feeder.

3. Setup & Accessing Main Features (No Hardware Required):
- No physical bird feeder hardware is required to test the full app. On first launch, AvianLens S3 opens directly into the Feed with sample backyard sightings so all screens can be explored immediately without creating an account.
- Core features accessible immediately:
  * Feed Tab: Browse sightings, toggle Day/Night themes, inspect species details.
  * Listen Tab (Audio Scanner): Record wild bird songs with live 32-band acoustic spectrogram and offline species matching.
  * Camera (Snap): Photograph birds using the iPhone camera or Photo Library for AI identification.
  * Life List Tab: View species tally, heard/seen counts, and regional bird activity schedules.
  * Account & Cloud Sync: Tap the Account button to register with Email, Continue with Apple, or Continue with Google; signed-in users can export data or permanently delete their account directly inside the Account sheet (or Legal & Privacy sheet).
  * Optional Feeder Control: Connects to the official AvianLens HTTPS cloud backend (`https://avianlens-prod.onrender.com`) or private LAN/mDNS devices (`*.local` / RFC-1918) on the user's own Wi-Fi, with strict LAN-only live bench preview (`/snap`) and BLE Wi-Fi pairing.
- Demo Account: Reviewers may freely create and delete a fresh test account in-app, or use Sign in with Apple / Email registration at any time against our live server (https://avianlens-prod.onrender.com).

4. External Services, Tools & Platforms Used:
- AvianLens Cloud Backend (hosted on Render at https://avianlens-prod.onrender.com): User authentication, Life List/preferences sync, and photo species classification (Google AIY Birds V1 LiteRT model; optional Gemini API field notes).
- Sign in with Apple (Apple AuthenticationServices) and Google Sign-In OAuth 2.0: Optional cross-device account sign-in.
- Apple Push Notification service (APNs): Optional sighting and bird-activity schedule notifications.
- Apple Frameworks: SoundAnalysis (on-device audio detection), CoreBluetooth (optional local feeder Wi-Fi setup), CoreLocation (optional regional biome theme), WatchConnectivity (Apple Watch companion sync).
- No third-party ad networks, no cross-app tracking, and no payment processors are used.

5. Regional Differences:
AvianLens S3 functions consistently across all available regions (United States and Canada). Regional biome themes (e.g., Blue Ridge, Coastal, Northwoods, Sonoran Desert) and local bird activity schedules adapt visually and seasonally based on optional user location or manual selection, while all app features remain identical everywhere.

6. Regulated Industry / Protected Third-Party Material:
AvianLens S3 does not operate in a regulated industry (not medical, financial, or gambling) and contains no protected third-party media. All UI artwork, 3D CAD assets, and bundled taxonomy/schedule metadata are original or derived from public-domain / Apache-2.0 open bird catalogs.

7. In-App Purchases:
None. AvianLens S3 is 100% free ($0) with no In-App Purchases, subscriptions, or paid content.
```
