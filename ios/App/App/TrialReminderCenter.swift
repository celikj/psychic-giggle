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

// The task reminders (roadmap P3-06): the same center behind the scheduler's
// protocol (`TaskReminderCenter`). A request keeps the identifier the web
// layer's scheme gives it, so one scheduled by the last build is replaced and
// never doubled; what is cancelled is the scheduler's rule, never this file's.
extension NotificationReminderCenter: TaskReminderCenter {
    func pendingIdentifiers() async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier)
    }

    func cancelReminders(withIdentifiers identifiers: [String]) async {
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    @discardableResult
    func addReminder(identifier: String, content: ReminderContent, trigger: ReminderTrigger) async -> Bool {
        let text = UNMutableNotificationContent()
        text.title = content.title
        text.body = content.body
        text.sound = .default
        let notificationTrigger: UNNotificationTrigger
        switch trigger {
        case let .weekly(weekday, hour, minute):
            notificationTrigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: hour, minute: minute, weekday: weekday), repeats: true)
        case let .at(date):
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            notificationTrigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        }
        do {
            try await center.add(UNNotificationRequest(identifier: identifier, content: text, trigger: notificationTrigger))
            return true
        } catch {
            return false
        }
    }
}

/// The app's notification delegate (P3-06; the web layer's plugin set one): a
/// reminder is shown while the app is frontmost too, as a banner with its
/// sound, and stays in Notification Center. Without a delegate iOS shows
/// nothing while the app is frontmost.
final class AppNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    /// The center keeps its delegate weakly, so the app keeps this one.
    static let shared = AppNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.badge, .sound, .banner, .list])
    }
}
