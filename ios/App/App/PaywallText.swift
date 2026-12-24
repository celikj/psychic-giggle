import Foundation
import TaskLockKit

/// The native paywall's copy: the English source of plan section 3
/// (docs/research/native-paywall-plan.md) by catalog key, for P2-07's String
/// Catalog, and the resolvers the kit's composed sentences go through.
///
/// Every template here is that plan's text for its key, exactly. A `{name}` is
/// filled at run time; `{appName}` and `{premiumName}` always come from
/// `AppBrand`, so no template spells the app's name. The purchase-flow notices
/// (plan 3.7) are not here: they are `PurchaseRules`' messages, resolved
/// through `PaywallCopy.english` and `message`, and say the same sentences.
///
/// The App catalog holds every key of this table and of `PaywallCopy.english`
/// in five languages: `scripts/sync-native-strings.mjs` writes it from
/// `scripts/native-strings/paywall-copy.json`, and
/// `scripts/paywall-copy.test.mjs` holds it to these two tables. So
/// `NSLocalizedString` finds each key; its `value` is the English source,
/// which is also what a run in the development language shows.
enum PaywallText {
    static var appName: String { AppBrand.displayName }
    static var premiumName: String { appName + " Premium" }

    /// Plan sections 3.1 to 3.6 and 3.8.
    static let templates: [String: String] = [
        // 3.1 Chrome and header
        "paywall.close": "Close",
        "paywall.header.stopped_week.one": "This week your shield stopped you about {count} time.",
        "paywall.header.stopped_week.other": "This week your shield stopped you about {count} times.",
        "paywall.header.just_unlocked": "Your apps just opened because you got something done.",
        // 3.2 Trial timeline
        // 3.3 The reminder's permission
        "paywall.reminders.title": "One reminder, on day {dayNumber}",
        "paywall.reminders.body": "{appName} will send a single reminder before your trial ends. Nothing else, unless you turn on other reminders.",
        "paywall.reminders.allow": "Allow",
        "paywall.reminders.not_now": "Not now",
        // 3.4 What Premium changes
        // 3.5 Plans, purchase button
        // P3-23: the lead page, the dotted pages, the plan card, the fine print and the links, the "Other plans" sheet, the reminder step
        "paywall.lead.title": "Your apps open when your task is done",
        "paywall.lead.body": "The free plan locks with one task a day and one daily. Premium has no limit.",
        "paywall.lead.body.limit": "On the free plan this one stays open. Premium locks every task and daily.",
        "paywall.lead.cta": "Unlock Premium",
        "paywall.lead.check": "Cancel anytime",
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
        // 3.6 Restore and terms
        "paywall.restore": "Restore Purchases",
        "paywall.restoring": "Restoring…",
        "paywall.terms.plan": "{plan}: {terms}",
        "paywall.terms.generic": "Subscriptions renew automatically until cancelled. Manage or cancel anytime in your App Store account settings.",
        "paywall.privacy": "Privacy Policy",
        "paywall.terms_of_use": "Terms of Use",
        // 3.8 Confirmed
        "paywall.done.title": "{premiumName} is unlocked",
        "paywall.done.trial_until": "Free until {date}.",
        "paywall.done.reminder_set": "We'll remind you on {date}.",
        "paywall.done.reminder_action": "Remind me on {date}",
        "paywall.done.reminder_off": "Cancel before {cancelDate}, {cancelTime} if you change your mind.",
        "paywall.done.restored": "Premium restored.",
        "paywall.done.continue": "Done",
    ]

    /// The English source of a key: this table's template, or the kit's sentence a composed message names.
    static func english(_ key: String) -> String {
        templates[key] ?? PaywallCopy.english[key] ?? key
    }

    /// The catalog's text for a key, with every `{name}` filled: the values given, and always `{appName}` and `{premiumName}`. The English source is the lookup's `value`, so English never shows a raw key; the catalog's `%N$@` specifiers are named again before the filling (`PaywallCopy.named`).
    static func text(_ key: String, _ values: [String: String] = [:]) -> String {
        var filled = values
        filled["appName"] = appName
        filled["premiumName"] = premiumName
        let english = Self.english(key)
        return PaywallCopy.fill(PaywallCopy.named(NSLocalizedString(key, bundle: .main, value: english, comment: ""), english: english), filled)
    }

    /// A plural: `key.one` for one and `key.other` otherwise, with `{count}` filled.
    static func count(_ key: String, _ count: Int, _ values: [String: String] = [:]) -> String {
        text(key + (count == 1 ? ".one" : ".other"), values.merging(["count": String(count)]) { ours, _ in ours })
    }

    /// A sentence the kit composed from parts, in the screen's language.
    static func message(_ message: PaywallMessage) -> String {
        text(message.key, message.values)
    }

    /// The plan row, its note, the price and the cadence of one package.
    static func offer(_ package: PaywallPackage, _ eligibility: IntroOfferEligibility?) -> SubscriptionCopy.OfferCopy {
        SubscriptionCopy.offerCopy(package.product, eligibility, resolve: PaywallText.message)
    }
}

/// The links every subscription screen needs (App Review guideline 3.1.2): the URLs of `src/lib/links.ts`.
enum PaywallLinks {
    static let privacyPolicy = URL(string: "https://celikj.github.io/tasklock-legal/privacy-policy.html")!
    static let termsOfUse = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}
