import Foundation
import TaskLockKit
import UserNotifications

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

    func hasPendingReminder() async -> Bool {
        await center.pendingNotificationRequests().contains { $0.identifier == TrialReminder.id }
    }

    func cancelReminder() async {
        center.removePendingNotificationRequests(withIdentifiers: [TrialReminder.id])
    }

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

    func requestAuthorization() async -> TrialReminder.Permission? {
        guard let granted = try? await center.requestAuthorization(options: [.alert, .sound]) else { return nil }
        return granted ? .granted : .denied
    }
}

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

final class AppNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AppNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.badge, .sound, .banner, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if response.notification.request.trigger is UNPushNotificationTrigger,
           response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            Task { @MainActor in
                Telemetry.shared.track(.pushOpened)
                FeedbackPresenter.shared.notificationTapped()
            }
        }
        if response.notification.request.identifier == TaskLockShared.shieldNoticeId,
           response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            Task { @MainActor in ShellModel.shared.openToday() }
        }
        completionHandler()
    }
}
