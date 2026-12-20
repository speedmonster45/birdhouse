# AvianLens S3 — App Store & ESP32 Launch Ticket Board

> **Auto-generated** by `python3 scripts/ticket_board.py`. Do not hand-edit this file in parallel lanes; edit your individual `tickets/T-XXX.md` file instead.

**Summary:** 24 total tickets — `done`: 20, `in_progress`: 1, `todo`: 3

See [CONCURRENCY_PROTOCOL.md](CONCURRENCY_PROTOCOL.md) for git worktree & file-isolation rules.

## Wave 0 (Sequential Foundation)

| ID | Pri | Status | Lane | Title | Depends On |
|---|---|---|---|---|---|
| [T-001](T-001.md) | **P0** | `done` | Sequential (Coordinator) | Git Baseline Checkpoint & .gitignore Hygiene | none |
| [T-002](T-002.md) | **P0** | `done` | Sequential (Coordinator) | Freeze Shared Protocol Contract (iOS <-> ESP32 <-> Backend) | T-001 |

## Wave 1 (Parallel Execution)

| ID | Pri | Status | Lane | Title | Depends On |
|---|---|---|---|---|---|
| [T-003](T-003.md) | **P0** | `done` | Lane A (Backend) | Backend P0 Fixes (Account Deletion 500, Life-List IDOR, /setup Key Leak, Push Spam) | T-002 |
| [T-004](T-004.md) | **P1** | `done` | Lane A (Backend) | Backend Auth/OAuth Hardening, LAN Guard, dotenv Order, Postgres GROUP BY & Experiments | T-003 |
| [T-005](T-005.md) | **P1** | `done` | Lane A (Backend) | Backend Isolated Pytest Suite & Endpoint Verification | T-004 |
| [T-006](T-006.md) | **P0** | `done` | Lane B (Firmware) | ESP32 HTTPS/TLS Client (WiFiClientSecure) & Safe OTA Updates | T-002 |
| [T-007](T-007.md) | **P0** | `done` | Lane B (Firmware) | ESP32 BLE & SoftAP Provisioning Race, Mutex & Validation Fixes | T-006 |
| [T-008](T-008.md) | **P1** | `done` | Lane B (Firmware) | ESP32 Power, Sensor, Cooldown, Watchdog & Build Portability Fixes | T-007 |
| [T-009](T-009.md) | **P0** | `done` | Lane C (iOS Compliance) | Add Apple Privacy Manifest (PrivacyInfo.xcprivacy) & Fix Watch Widgets containerBackground | T-002 |
| [T-010](T-010.md) | **P0** | `done` | Lane C (iOS Compliance) | Fix Feature-Flag Sandbox/Prod Split, Hide Dev UI from App Review & Defer Cold-Launch Prompts | T-009 |
| [T-011](T-011.md) | **P1** | `done` | Lane D (iOS Features & BLE) | Fix iOS Cloud Sync CRUD, Account Deletion Stale State, Google SSO Visibility & UI Bugs | T-002 |
| [T-012](T-012.md) | **P1** | `done` | Lane D (iOS Features & BLE) | Fix Watch Audio Real Analysis & Persistence, Notification Tap Delegate & iOS BLE Race | T-011 |
| [T-013](T-013.md) | **P2** | `done` | Lane E (Docs & Errata) | Reconcile Hardware/Protocol Docs, VBAT High-Side MOSFET Errata & App Review Notes | T-002 |
| [T-020](T-020.md) | **P0** | `done` | Lane B (Firmware) | Route ESP32-S3 USB Traffic Through XIAO Header Pins (D6/GPIO43 TX, D7/GPIO44 RX) | T-002 |

## Wave 2 (Sequential Integration)

| ID | Pri | Status | Lane | Title | Depends On |
|---|---|---|---|---|---|
| [T-014](T-014.md) | **P0** | `done` | Sequential (Integrator) | Merge Wave 1 Lanes, Update project.yml (PrivacyInfo + XCTest Target), Regen Xcode Project & Build | T-005, T-008, T-010, T-012, T-013 |
| [T-015](T-015.md) | **P0** | `done` | Sequential (Integrator) | End-to-End Automated Verification Suite & Live Render Deployment Smoke Test | T-014 |
| [T-021](T-021.md) | **P1** | `done` | Sequential (Integrator) | In-App Live LAN Camera Preview, Official Render Cloud Feeder Hub Support & BLE 2.4 GHz Wi-Fi Autofill | T-015 |

## Wave 3 (Hardware & App Store Release)

| ID | Pri | Status | Lane | Title | Depends On |
|---|---|---|---|---|---|
| [T-016](T-016.md) | **P0** | `in_progress` | Hardware Bench (User + Agent) | Physical ESP32-S3 Bench Verification (BLE/SoftAP + HTTPS Ingest + Heartbeat + Deep Sleep) | T-015 |
| [T-017](T-017.md) | **P0** | `todo` | App Store Release (User + Agent) | Physical iPhone Walkthrough, App Review Screen Recording, TestFlight Archive & App Store Submission | T-015 |

## Backlog (Post-Launch)

| ID | Pri | Status | Lane | Title | Depends On |
|---|---|---|---|---|---|
| [T-018](T-018.md) | **P2** | `todo` | Post-Launch (Android) | Fix Android API Contract, Auth & Network Security Config | T-002 |
| [T-019](T-019.md) | **P3** | `todo` | Post-Launch (Infra) | Stabilize or Archive rust-ingest Prototype & Multi-Shard DB Wiring | T-015 |

## Unassigned

| ID | Pri | Status | Lane | Title | Depends On |
|---|---|---|---|---|---|
| [T-022](T-022.md) | **P1** | `done` | B + D (ESP32 Firmware + iOS App) | 1-Tap Wi-Fi Auto-Discovery (mDNS), Passive BLE Detection & Live Feeder Feed | [T-021] |
| [T-023](T-023.md) | **P1** | `done` | D (iOS App — Release 1.6.0) | v1.6.0 Home Screen Inline Live Feed, Favorite Camera Priority & Camera Icon Hone-In | [T-022] |
| [T-024](T-024.md) | **P0** | `done` | A + D (Backend ML + iOS v1.6.0) | Clean HTTP Readouts, Cellular Anywhere Sync, Clickable Species Details, 3-Tier Classifier & Dev/Prod Split | [T-023] |
