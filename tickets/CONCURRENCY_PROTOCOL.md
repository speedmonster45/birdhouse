# Multi-Agent Concurrency & File-Isolation Protocol

When multiple AI agents work on `birdhouse` in parallel under a 4-day App Store + ESP32 deadline, **never let two agents edit the same working directory or the same file at the same time.**

---

## 1. The 5 Golden Rules

1. **Git Worktrees Only (Zero Shared Working Tree):**
   Every parallel agent MUST operate in its own `git worktree` on its own branch (`lane/<lane-name>` or `ticket/T-XXX`), created from the clean Wave-0 baseline commit on `dev`:
   ```bash
   git worktree add ../birdhouse-lane-a -b lane/a-backend dev
   git worktree add ../birdhouse-lane-b -b lane/b-firmware dev
   git worktree add ../birdhouse-lane-c -b lane/c-ios-compliance dev
   git worktree add ../birdhouse-lane-d -b lane/d-ios-features dev
   git worktree add ../birdhouse-lane-e -b lane/e-docs dev
   ```
   Each agent receives its worktree path as its workspace root. Agents **cannot** overwrite each other's uncommitted edits.

2. **Exclusive File-Ownership Lanes:**
   Every ticket declares an explicit `file_scope` in its YAML frontmatter (`tickets/T-XXX.md`).
   - An agent may **ONLY** modify files inside its ticket's `file_scope` (plus its own `tickets/T-XXX.md` status file).
   - If an agent discovers a bug outside its `file_scope`, it MUST NOT edit that file — instead, log a note in its ticket's `Cross-Lane Notes` section or create a new ticket for the owning lane.

3. **Never Edit Generated or Monolith-Shared Files in Parallel:**
   - `ios/AvianLens.xcodeproj/project.pbxproj` — **FORBIDDEN** in Wave 1 parallel lanes. Only the Wave 2 Integrator updates `ios/project.yml` and runs `xcodegen generate`.
   - `tickets/BOARD.md` — **DO NOT** hand-edit in parallel lanes. Each agent updates ONLY its own `tickets/T-XXX.md` file; `python3 scripts/ticket_board.py` regenerates `tickets/BOARD.md` deterministically on merge.
   - `backend/app/main.py` (2,441 lines) — Owned exclusively by **Lane A**.
   - `firmware/src/main.cpp` (831 lines) — Owned exclusively by **Lane B**.
   - `ios/AvianLens/Services/AvianLensStore.swift` — Owned exclusively by **Lane D**.

4. **Frozen Shared Contract (Wave 0 First):**
   Before Wave 1 starts, Wave 0 (`T-001`, `T-002`) MUST complete sequentially on `dev`:
   - `T-001`: Clean git baseline commit + `.gitignore` hygiene.
   - `T-002`: Freeze `docs/PROTOCOL_CONTRACT.md` (BLE UUIDs, JSON schemas, HTTP endpoints, auth headers). Parallel agents code against this contract without waiting on each other.

5. **Atomic Ticket Claiming & Merge Order:**
   - Before starting a ticket, update its frontmatter `status: in_progress` and `owner: <agent-id>` in `tickets/T-XXX.md`.
   - When done, run the ticket's `Verification` commands, set `status: done`, commit on the lane branch, and stop.
   - In Wave 2, the single Integrator merges branches in strict order:
     1. `lane/a-backend`
     2. `lane/b-firmware`
     3. `lane/c-ios-compliance`
     4. `lane/d-ios-features`
     5. `lane/e-docs`
     Then runs `xcodegen`, `scripts/ticket_board.py`, and the full cross-stack verification suite.

---

## 2. File Ownership Matrix (Wave 1 Parallel Lanes)

| Lane | Worktree / Branch | Exclusive File Ownership | Forbidden Files |
|---|---|---|---|
| **Lane A (Backend)** | `../birdhouse-lane-a` (`lane/a-backend`) | `backend/**`, `render.yaml` | `ios/**`, `firmware/**`, `docs/**` |
| **Lane B (Firmware)** | `../birdhouse-lane-b` (`lane/b-firmware`) | `firmware/**` | `ios/**`, `backend/**`, `docs/**` |
| **Lane C (iOS Compliance)** | `../birdhouse-lane-c` (`lane/c-ios-compliance`) | `ios/AvianLens/PrivacyInfo.xcprivacy`, `ios/AvianLens/Services/FeatureFlags.swift`, `ios/AvianLens/Services/LocalNetworkGuard.swift`, `ios/AvianLens/AvianLensApp.swift`, `ios/AvianLens/Views/TopBarView.swift`, `ios/AvianLens/Views/FeederSettingsView.swift`, `ios/AvianLensWatchWidgets/**` | `ios/project.yml`, `ios/AvianLens.xcodeproj/**`, `AvianLensStore.swift`, `AuthManager.swift`, `AccountSheet.swift` |
| **Lane D (iOS Features & BLE)** | `../birdhouse-lane-d` (`lane/d-ios-features`) | `ios/AvianLens/Services/AvianLensStore.swift`, `ios/AvianLens/Services/AuthManager.swift`, `ios/AvianLens/Services/BLEProvisioningManager.swift`, `ios/AvianLens/Services/BirdAudioRecorderService.swift`, `ios/AvianLens/Services/PushNotificationManager.swift`, `ios/AvianLens/Views/AccountSheet.swift`, `ios/AvianLens/Views/SightingDetailSheet.swift`, `ios/AvianLens/Views/PhoneCameraCaptureView.swift`, `ios/AvianLensWatch/WatchSessionManager.swift` | `ios/project.yml`, `ios/AvianLens.xcodeproj/**`, `FeatureFlags.swift`, `LocalNetworkGuard.swift`, `AvianLensApp.swift`, `TopBarView.swift`, `FeederSettingsView.swift` |
| **Lane E (Docs & Errata)** | `../birdhouse-lane-e` (`lane/e-docs`) | `README.md`, `hardware/WIRING_AND_PINOUT.md`, `docs/**` (excluding `docs/PROTOCOL_CONTRACT.md`) | `ios/**`, `backend/**`, `firmware/**` |

---

## 3. Cleaning Up Worktrees After Wave 2 Merge

```bash
git worktree remove ../birdhouse-lane-a
git worktree remove ../birdhouse-lane-b
git worktree remove ../birdhouse-lane-c
git worktree remove ../birdhouse-lane-d
git worktree remove ../birdhouse-lane-e
git branch -d lane/a-backend lane/b-firmware lane/c-ios-compliance lane/d-ios-features lane/e-docs
```
