import Foundation
import UserNotifications

/// Manages optional per-species local notifications fired at exactly 3% into each bird's
/// Wake (dawn/active) and Sleep (dusk/roost) windows. Automatically mirrors to Apple Watch!
@MainActor
final class BirdScheduleNotificationManager: ObservableObject {
    static let shared = BirdScheduleNotificationManager()

    private static let wakeKey = "avianlens_schedule_wake_ids_v1"
    private static let sleepKey = "avianlens_schedule_sleep_ids_v1"

    @Published private(set) var wakeEnabledIds: Set<String>
    @Published private(set) var sleepEnabledIds: Set<String>
    @Published var statusNote: String?

    private init() {
        let w = UserDefaults.standard.stringArray(forKey: Self.wakeKey) ?? []
        let s = UserDefaults.standard.stringArray(forKey: Self.sleepKey) ?? []
        self.wakeEnabledIds = Set(w)
        self.sleepEnabledIds = Set(s)
    }

    func isWakeEnabled(for profile: BirdScheduleProfile) -> Bool {
        wakeEnabledIds.contains(profile.id)
    }

    func isSleepEnabled(for profile: BirdScheduleProfile) -> Bool {
        sleepEnabledIds.contains(profile.id)
    }

    var totalScheduledCount: Int {
        wakeEnabledIds.count + sleepEnabledIds.count
    }

    func toggleWakeAlert(for profile: BirdScheduleProfile) async {
        if wakeEnabledIds.contains(profile.id) {
            wakeEnabledIds.remove(profile.id)
            UserDefaults.standard.set(Array(wakeEnabledIds), forKey: Self.wakeKey)
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [wakeIdentifier(profile.id)])
            statusNote = "Removed Wake alert for \(profile.species)"
        } else {
            guard await ensureNotificationPermission() else { return }
            wakeEnabledIds.insert(profile.id)
            UserDefaults.standard.set(Array(wakeEnabledIds), forKey: Self.wakeKey)
            await scheduleAlert(profile: profile, isWake: true)
            statusNote = "🌅 \(profile.species) Wake alert set for \(profile.wakeWindow.formattedThreePercentTime) (3% into window)"
        }
    }

    func toggleSleepAlert(for profile: BirdScheduleProfile) async {
        if sleepEnabledIds.contains(profile.id) {
            sleepEnabledIds.remove(profile.id)
            UserDefaults.standard.set(Array(sleepEnabledIds), forKey: Self.sleepKey)
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [sleepIdentifier(profile.id)])
            statusNote = "Removed Sleep/Roost alert for \(profile.species)"
        } else {
            guard await ensureNotificationPermission() else { return }
            sleepEnabledIds.insert(profile.id)
            UserDefaults.standard.set(Array(sleepEnabledIds), forKey: Self.sleepKey)
            await scheduleAlert(profile: profile, isWake: false)
            statusNote = "🌙 \(profile.species) Roost alert set for \(profile.sleepWindow.formattedThreePercentTime) (3% into window)"
        }
    }

    func sendPreviewAlert(for profile: BirdScheduleProfile, isWake: Bool) async {
        guard await ensureNotificationPermission() else { return }
        let content = makeNotificationContent(profile: profile, isWake: isWake)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let req = UNNotificationRequest(
            identifier: "avianlens.schedule.preview.\(UUID().uuidString.prefix(6))",
            content: content,
            trigger: trigger
        )
        try? await UNUserNotificationCenter.current().add(req)
        statusNote = "Preview 3% alert for \(profile.species) fires in 5 seconds!"
    }

    private func ensureNotificationPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional {
            return true
        }
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            if !granted {
                statusNote = "Enable Notifications in iPhone Settings to receive 3% bird alerts."
            }
            return granted
        } catch {
            return false
        }
    }

    private func scheduleAlert(profile: BirdScheduleProfile, isWake: Bool) async {
        let win = isWake ? profile.wakeWindow : profile.sleepWindow
        var comps = DateComponents()
        comps.hour = win.threePercentHour
        comps.minute = win.threePercentMinute

        let content = makeNotificationContent(profile: profile, isWake: isWake)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        let req = UNNotificationRequest(
            identifier: isWake ? wakeIdentifier(profile.id) : sleepIdentifier(profile.id),
            content: content,
            trigger: trigger
        )
        try? await UNUserNotificationCenter.current().add(req)
    }

    private func makeNotificationContent(profile: BirdScheduleProfile, isWake: Bool) -> UNMutableNotificationContent {
        let win = isWake ? profile.wakeWindow : profile.sleepWindow
        let content = UNMutableNotificationContent()
        if isWake {
            content.title = "🌅 \(profile.species) — Wake Window (3% In)"
            content.subtitle = "Prime Window: \(win.formattedRange) · Alert @ \(win.formattedThreePercentTime)"
            content.body = "\(profile.peakListeningTip) Spot near: \(profile.bestSightingSpot)."
        } else {
            content.title = "🌙 \(profile.species) — Sleep/Roost Window (3% In)"
            content.subtitle = "Roost Window: \(win.formattedRange) · Alert @ \(win.formattedThreePercentTime)"
            content.body = "Last calls & evening foraging before roosting. \(profile.peakListeningTip)"
        }
        content.sound = .default
        content.userInfo = [
            "action": "open_audio_scanner",
            "species": profile.species
        ]
        return content
    }

    private func wakeIdentifier(_ id: String) -> String { "avianlens.schedule.wake.\(id)" }
    private func sleepIdentifier(_ id: String) -> String { "avianlens.schedule.sleep.\(id)" }
}
