import Foundation
import TaskLockKit
import UserNotifications

/// `UNUserNotificationCenter` behind the reminder scheduler's protocol
/// (roadmap P2-05b). The one request it touches is the day-5 trial reminder,
/// by its fixed identifier (`TrialReminder.id`), so it never meets the web
/// layer's task reminders, and they never remove it: their resync cancels
/// only ids below 2,100,000,000.
@MainActor
final class NotificationReminderCenter: ReminderCenter {
    private let center = UNUserNotificationCenter.current()

    func authorizationStatus() async -> TrialReminder.Permission {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return .granted
        case .denied: return .denied
        case .notDetermined: return .prompt
        @unknown default: return .denied
        }
    }

    func cancelReminder() async {
        center.removePendingNotificationRequests(withIdentifiers: [TrialReminder.id])
    }

    /// A non-repeating calendar trigger with the full date and time, the default sound and no badge (plan section 4.3, "The request").
    @discardableResult
    func scheduleReminder(_ content: TrialReminderContent, at remindAt: Double) async -> Bool {
        let text = UNMutableNotificationContent()
        text.title = content.title
        text.body = content.body
        text.sound = .default
        let date = Date(timeIntervalSince1970: remindAt / 1000)
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: TrialReminder.id, content: text, trigger: trigger))
            return true
        } catch {
            return false
        }
    }

    /// iOS's own dialog, which it shows once per app. Nil when the center failed.
    func requestAuthorization() async -> TrialReminder.Permission? {
        guard let granted = try? await center.requestAuthorization(options: [.alert, .sound]) else { return nil }
        return granted ? .granted : .denied
    }
}
