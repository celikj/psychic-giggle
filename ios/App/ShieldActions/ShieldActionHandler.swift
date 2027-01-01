import Foundation
import ManagedSettings
import UserNotifications

class ShieldActionHandler: ShieldActionDelegate {

    override func handle(action: ShieldAction, for application: ApplicationToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        answer(action, completionHandler)
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        answer(action, completionHandler)
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        answer(action, completionHandler)
    }

    private func answer(_ action: ShieldAction, _ respond: @escaping (ShieldActionResponse) -> Void) {
        let offered = TaskLockShared.loadShieldOffer().flatMap(ShieldOffer.init(rawValue:))
        switch ShieldOffer.step(primary: action == .primaryButtonPressed, offered: offered) {
        case .openApp:
            if #available(iOS 26.5, *) {
                TaskLockShared.requestOpen()
                respond(.openParentalControlsApp)
            } else {
                respond(.close)
            }
        case .notify:
            notify { respond(.close) }
        case .close:
            respond(.close)
        }
    }

    private func notify(then done: @escaping () -> Void) {
        let notice = ShieldContent.notice()
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        let request = UNNotificationRequest(identifier: TaskLockShared.shieldNoticeId, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { _ in done() }
    }
}
