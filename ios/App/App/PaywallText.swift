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
        "paywall.title": "{premiumName}",
        "paywall.tagline": "Keep your apps locked behind every task that matters, not just one a day.",
        "paywall.header.stopped_week.one": "This week your shield stopped you about {count} time.",
        "paywall.header.stopped_week.other": "This week your shield stopped you about {count} times.",
        "paywall.header.just_unlocked": "Your apps just opened because you got something done.",
        "paywall.limits.title": "Free tier is limited to:",
        "paywall.limits.tasks.one": "{count} open locking to-do per day",
        "paywall.limits.tasks.other": "{count} open locking to-dos per day",
        "paywall.limits.tasks.note": "finished ones don't count",
        "paywall.limits.dailies.one": "{count} locking daily in total",
        "paywall.limits.dailies.other": "{count} locking dailies in total",
        // 3.2 Trial timeline
        "paywall.timeline.title": "How your free trial works",
        "paywall.timeline.day": "Day {number}",
        "paywall.timeline.today": "Today",
        "paywall.timeline.first_day": "Full access, free.",
        "paywall.timeline.reminder_day.promised": "{date}: we'll remind you before anything is charged.",
        "paywall.timeline.reminder_day.opt_in": "{date}: get a reminder before anything is charged.",
        "paywall.timeline.reminder_day.off": "{date}: a good day to decide.",
        "paywall.timeline.cancel_before": "Cancel before {date}, {time} to avoid the charge.",
        "paywall.timeline.then": "Then {price} {cadence} from {date}.",
        // 3.3 The reminder's permission
        "paywall.reminders.action": "Turn on reminders",
        "paywall.reminders.title": "One reminder, on day {dayNumber}",
        "paywall.reminders.body": "{appName} will send a single reminder before your trial ends. Nothing else, unless you turn on other reminders.",
        "paywall.reminders.allow": "Allow",
        "paywall.reminders.not_now": "Not now",
        // 3.4 What Premium changes
        "paywall.feature.locking_todos": "Unlimited locking to-dos",
        "paywall.feature.locking_todos.detail": "Free: {count} open per day",
        "paywall.feature.locking_routines": "Unlimited locking routines",
        "paywall.feature.locking_routines.detail": "Free: {count}",
        "paywall.feature.stats": "Full stats history",
        "paywall.feature.stats.detail": "Browse every past month",
        "paywall.feature.freezes.one": "{count} streak freeze a month",
        "paywall.feature.freezes.other": "{count} streak freezes a month",
        "paywall.feature.freezes.detail": "Free: {count}",
        "paywall.feature.support": "Support indie development",
        "paywall.limits.loss": "Without Premium, this one won't lock your apps. They stay open while it waits.",
        // 3.5 Plans, purchase button
        "paywall.plan.best_value": "Best Value",
        "paywall.plan.save_percent": "Save {percent}%",
        "paywall.cta.trial": "Start free trial",
        "paywall.cta.trial_price": "Then {price} {cadence}",
        "paywall.cta.subscribe": "Subscribe",
        "paywall.cta.subscribe_price": "{price} {cadence}",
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
