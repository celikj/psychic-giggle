import Foundation
import TaskLockKit

enum PaywallText {
    static var appName: String { AppBrand.displayName }
    static var premiumName: String { appName + " Premium" }

    static let templates: [String: String] = [
        "paywall.close": "Close",
        "paywall.header.stopped_week.one": "This week your shield stopped you about {count} time.",
        "paywall.header.stopped_week.other": "This week your shield stopped you about {count} times.",
        "paywall.header.just_unlocked": "Your apps just opened because you got something done.",
        "paywall.reminders.title": "One reminder, on day {dayNumber}",
        "paywall.reminders.body": "{appName} will send a single reminder before your trial ends.",
        "paywall.reminders.allow": "Allow",
        "paywall.reminders.not_now": "Not now",
        "paywall.lead.title": "Your apps open when your task is done",
        "paywall.lead.body": "The free plan locks with one open task per day and one daily. Premium has no limit.",
        "paywall.lead.body.limit": "On the free plan this one stays open. Premium locks every task and daily.",
        "paywall.lead.cta": "Unlock Premium",
        "paywall.lead.check": "Cancel anytime",
        "paywall.lead.trial.one": "Try it with every task for {count} day, free.",
        "paywall.lead.trial.other": "Try it with every task for {count} days, free.",
        "paywall.required.setup": "Your setup is saved. Premium turns your locks on.",
        "paywall.required.setup.trial.one": "Your setup is saved. Start {count} day free and your locks turn on.",
        "paywall.required.setup.trial.other": "Your setup is saved. Start {count} days free and your locks turn on.",
        "paywall.required.open": "Your tasks are saved and your apps are open. Premium turns the locks back on.",
        "paywall.required.open.trial.one": "Your tasks are saved and your apps are open. Start {count} day free to turn the locks on.",
        "paywall.required.open.trial.other": "Your tasks are saved and your apps are open. Start {count} days free to turn the locks on.",
        "paywall.required.continue": "Continue for now",
        "paywall.required.continue.detail": "The App Store hasn't confirmed anything yet. You can use the app for a day, then we'll ask again.",
        "paywall.required.data": "My tasks and data",
        "paywall.required.back": "Back",
        "paywall.lead.today": "Today: every task can lock",
        "paywall.lead.reminder.one": "{count} day before it ends",
        "paywall.lead.reminder.other": "{count} days before it ends",
        "paywall.lead.reminder.detail": "A reminder, if you want one",
        "paywall.lead.after.one": "After {count} day: {price} {cadence}",
        "paywall.lead.after.other": "After {count} days: {price} {cadence}",
        "paywall.lead.after.detail": "Unless you cancel before then",
        "paywall.lead.see_all": "See all of Premium",
        "paywall.page.plan.title": "Every task locks, not just one",
        "paywall.page.plan.locked": "Task open · apps locked",
        "paywall.page.plan.open": "Task done · apps open",
        "paywall.page.tasks.title": "As many locks as you need,",
        "paywall.page.tasks.line2": "and no deleting apps to get out",
        "paywall.page.week.title": "See your week",
        "paywall.page.week.line2": "day by day, and every month",
        "paywall.page.passes.title": "{passes} passes a day,",
        "paywall.page.passes.line2": "{freezes} freezes a month",
        "paywall.page.shield.title": "Your block screen,",
        "paywall.page.shield.line2": "in your words and colors",
        "paywall.card.per_day": "{perDay}/day · cancel anytime",
        "paywall.card.save": "Save {percent}%",
        "paywall.card.trial.one": "Free for {count} day",
        "paywall.card.trial.other": "Free for {count} days",
        "paywall.card.trial.detail": "No payment due today",
        "paywall.other_plans": "Other plans",
        "paywall.fine.trial.one": "{count} day free, then {price} {cadence} · Cancel anytime.",
        "paywall.fine.trial.other": "{count} days free, then {price} {cadence} · Cancel anytime.",
        "paywall.fine.renews": "Renews automatically until cancelled · Cancel anytime.",
        "paywall.fine.lifetime": "One-time payment · Nothing renews.",
        "paywall.link.terms": "Terms",
        "paywall.link.privacy": "Privacy",
        "paywall.link.restore": "Restore",
        "paywall.sheet.row": "{plan} · {price}",
        "paywall.sheet.renews": "Renews {cadence}",
        "paywall.sheet.lifetime": "One-time payment",
        "paywall.sheet.trial.one": "{count}-day free trial",
        "paywall.sheet.trial.other": "{count}-day free trial",
        "paywall.sheet.per_day": "{perDay}/day",
        "paywall.sheet.badge.one": "{count} DAY FREE",
        "paywall.sheet.badge.other": "{count} DAYS FREE",
        "paywall.reminder_step.title": "Which day should we remind you before your trial ends?",
        "paywall.reminder_step.before.one": "{count} day before",
        "paywall.reminder_step.before.other": "{count} days before",
        "paywall.reminder_step.continue": "Continue",
        "paywall.reminder_step.ask": "Allow notifications to get this one reminder",
        "paywall.reminder_step.granted": "You'll get this reminder on the day you pick.",
        "paywall.reminder_step.now": "now",
        "paywall.cta.trial": "Start free trial",
        "paywall.cta.trial_price": "Then {price} {cadence}",
        "paywall.cta.subscribe": "Subscribe",
        "paywall.cta.subscribe_price": "{price} {cadence}",
        "paywall.cta.lifetime": "Get lifetime access",
        "paywall.cta.lifetime_price": "{price} once",
        "paywall.cta.waiting": "Waiting for the App Store…",
        "paywall.plans.loading": "Loading plans…",
        "paywall.plans.unavailable": "Packages are not available at this moment. Please check your App Store connection.",
        "paywall.plans.try_again": "Try again",
        "paywall.restore": "Restore Purchases",
        "paywall.restoring": "Restoring…",
        "paywall.terms.plan": "{plan}: {terms}",
        "paywall.terms.generic": "Subscriptions renew automatically until cancelled. Manage or cancel anytime in your App Store account settings.",
        "paywall.privacy": "Privacy Policy",
        "paywall.terms_of_use": "Terms of Use",
        "paywall.done.title": "{premiumName} is unlocked",
        "paywall.done.trial_until": "Free until {date}.",
        "paywall.done.reminder_set": "We'll remind you on {date}.",
        "paywall.done.reminder_action": "Remind me on {date}",
        "paywall.done.cancel_by": "To avoid the charge, cancel before {cancelDate}, {cancelTime}.",
        "paywall.done.reminder_off": "Cancel before {cancelDate}, {cancelTime} if you change your mind.",
        "paywall.done.restored": "Premium restored.",
        "paywall.done.continue": "Done",
    ]

    static func english(_ key: String) -> String {
        templates[key] ?? PaywallCopy.english[key] ?? key
    }

    static func text(_ key: String, _ values: [String: String] = [:]) -> String {
        var filled = values
        filled["appName"] = appName
        filled["premiumName"] = premiumName
        let english = Self.english(key)
        return PaywallCopy.fill(PaywallCopy.named(NSLocalizedString(key, bundle: .main, value: english, comment: ""), english: english), filled)
    }

    static func count(_ key: String, _ count: Int, _ values: [String: String] = [:]) -> String {
        text(key + (count == 1 ? ".one" : ".other"), values.merging(["count": String(count)]) { ours, _ in ours })
    }

    static func message(_ message: PaywallMessage) -> String {
        text(message.key, message.values)
    }

    static func offer(_ package: PaywallPackage, _ eligibility: IntroOfferEligibility?) -> SubscriptionCopy.OfferCopy {
        SubscriptionCopy.offerCopy(package.product, eligibility, resolve: PaywallText.message)
    }
}

enum PaywallLinks {
    static let manageSubscriptions = URL(string: "https://apps.apple.com/account/subscriptions")!
    static let privacyPolicy = URL(string: "https://celikj.github.io/tasklock-legal/privacy-policy.html")!
    static let termsOfUse = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}
