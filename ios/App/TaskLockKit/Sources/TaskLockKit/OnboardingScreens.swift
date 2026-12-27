import SwiftUI

// The first run's screens (roadmap P3-22), in the structure of Opal 3.145's
// onboarding and a look of this app's own: the category's standard skeleton
// (a near-black ground, a bright centrepiece, short centered titles, one
// light pill button at the bottom of every screen and a plain-text line above
// it) in the atmosphere of a dark cinema (a beam from the top, the tagline
// that types itself, the orange padlock that takes light as the run goes on).
// Ali chose that mixture on 2026-12-20; the direction brief is under
// `.impeccable/surfaces/`.
//
// Every screen names `Palette`'s tokens and holds no literal of its own.
// Each animation goes through `Motion` and its Reduce Motion gate. The App
// target shows the cover in the dark style (`NativeOnboardingPresenter`).

// MARK: - Copy

/// The first run's sentences, in English here and in the String Catalog in Turkish, German, Spanish and French (`scripts/sync-native-strings.mjs` writes it). The app's name is never spelled: it arrives as `appName`.
public enum OnboardingText {
    static let continueLabel = String(localized: "onboarding.continue", defaultValue: "Continue")
    static let skip = String(localized: "onboarding.skip", defaultValue: "Skip")
    static let notNow = String(localized: "onboarding.not_now", defaultValue: "Not now")
    static let back = String(localized: "onboarding.back", defaultValue: "Back")

    enum Welcome {
        /// Two lines, a sentence each, as the reference's tagline breaks: the second types on after the first.
        static var title: String { [firstLine, secondLine].joined(separator: "\n") }
        private static let firstLine = String(localized: "onboarding.welcome.title.first", defaultValue: "Finish first.")
        private static let secondLine = String(localized: "onboarding.welcome.title.second", defaultValue: "Scroll later.")
        static func body(_ appName: String) -> String {
            String(localized: "onboarding.welcome.body", defaultValue: "\(appName) keeps your distracting apps locked until the things you planned are done.")
        }
        static let start = String(localized: "onboarding.welcome.start", defaultValue: "Get started")
    }

    enum Restore {
        static let action = String(localized: "onboarding.restore.action", defaultValue: "Already subscribed? Restore purchases")
        static let restored = String(localized: "onboarding.restore.restored", defaultValue: "Your subscription is active again.")
        static let nothing = String(localized: "onboarding.restore.nothing", defaultValue: "No purchase was found for this Apple ID.")
        static let failed = String(localized: "onboarding.restore.failed", defaultValue: "The App Store couldn't be reached. Try again in a moment.")
    }

    enum Goal {
        static let title = String(localized: "onboarding.goal.title", defaultValue: "What would you like to get done?")
        static let body = String(localized: "onboarding.goal.body", defaultValue: "Pick one or more.")

        static func label(_ goal: OnboardingGoal) -> String {
            switch goal {
            case .study: return String(localized: "onboarding.goal.study", defaultValue: "Study or exam prep")
            case .work: return String(localized: "onboarding.goal.work", defaultValue: "A work project")
            case .workout: return String(localized: "onboarding.goal.workout", defaultValue: "A workout")
            case .sleep: return String(localized: "onboarding.goal.sleep", defaultValue: "A sleep routine")
            case .chores: return String(localized: "onboarding.goal.chores", defaultValue: "Chores at home")
            case .lessScrolling: return String(localized: "onboarding.goal.less_scrolling", defaultValue: "Less scrolling")
            case .reading: return String(localized: "onboarding.goal.reading", defaultValue: "Reading")
            case .other: return String(localized: "onboarding.goal.other", defaultValue: "Something else")
            }
        }

        static func symbol(_ goal: OnboardingGoal) -> String {
            switch goal {
            case .study: return "book.closed"
            case .work: return "briefcase"
            case .workout: return "figure.run"
            case .sleep: return "bed.double"
            case .chores: return "checklist"
            case .lessScrolling: return "iphone"
            case .reading: return "book"
            case .other: return "ellipsis"
            }
        }
    }

    enum Questions {
        static let unfinished = String(localized: "onboarding.questions.unfinished", defaultValue: "How many tasks do you leave unfinished in a week?")

        static func label(_ answer: OnboardingUnfinished) -> String {
            switch answer {
            case .noneOrOne: return String(localized: "onboarding.questions.none_or_one", defaultValue: "None or one")
            case .twoToFive: return String(localized: "onboarding.questions.two_to_five", defaultValue: "2 to 5")
            case .sixToTen: return String(localized: "onboarding.questions.six_to_ten", defaultValue: "6 to 10")
            case .moreThanTen: return String(localized: "onboarding.questions.more_than_ten", defaultValue: "More than 10")
            }
        }

        static let age = String(localized: "onboarding.questions.age", defaultValue: "How old are you?")

        static func label(_ band: OnboardingAge) -> String {
            switch band {
            case .under18: return String(localized: "onboarding.age.under_18", defaultValue: "Under 18")
            case .from18: return String(localized: "onboarding.age.18_24", defaultValue: "18 to 24")
            case .from25: return String(localized: "onboarding.age.25_34", defaultValue: "25 to 34")
            case .from35: return String(localized: "onboarding.age.35_44", defaultValue: "35 to 44")
            case .from45: return String(localized: "onboarding.age.45_54", defaultValue: "45 to 54")
            case .from55: return String(localized: "onboarding.age.55_64", defaultValue: "55 to 64")
            case .over64: return String(localized: "onboarding.age.65_plus", defaultValue: "65 or older")
            }
        }

        static let occupation = String(localized: "onboarding.questions.describes", defaultValue: "Which of these sounds most like you?")

        static func label(_ answer: OnboardingOccupation) -> String {
            switch answer {
            case .tech: return String(localized: "onboarding.occupation.tech", defaultValue: "Tech")
            case .business: return String(localized: "onboarding.occupation.business", defaultValue: "My own business")
            case .remote: return String(localized: "onboarding.occupation.remote", defaultValue: "Remote work")
            case .finance: return String(localized: "onboarding.occupation.finance", defaultValue: "Finance")
            case .creative: return String(localized: "onboarding.occupation.creative", defaultValue: "Creative work")
            case .student: return String(localized: "onboarding.occupation.student", defaultValue: "Studying")
            case .caregiver: return String(localized: "onboarding.occupation.caregiver", defaultValue: "Caring for others")
            case .retired: return String(localized: "onboarding.occupation.retired", defaultValue: "Retired")
            case .other: return String(localized: "onboarding.occupation.other", defaultValue: "Something else")
            case .unsaid: return String(localized: "onboarding.occupation.unsaid", defaultValue: "Prefer not to say")
            }
        }

        static func symbol(_ answer: OnboardingOccupation) -> String {
            switch answer {
            case .tech: return "laptopcomputer"
            case .business: return "lightbulb.fill"
            case .remote: return "house.fill"
            case .finance: return "chart.bar.fill"
            case .creative: return "paintbrush.pointed.fill"
            case .student: return "graduationcap.fill"
            case .caregiver: return "heart.fill"
            case .retired: return "sun.max.fill"
            case .other: return "eyes"
            case .unsaid: return "eye.slash"
            }
        }
    }

    enum Estimate {
        static let title = String(localized: "onboarding.estimate.question", defaultValue: "How long are you on your phone each day? A rough guess is fine.")
        static let unknown = String(localized: "onboarding.estimate.unknown", defaultValue: "I'm not sure")

        static func label(_ range: OnboardingScreenTime) -> String {
            switch range {
            case .underOne: return String(localized: "onboarding.estimate.under_one", defaultValue: "Under an hour")
            case .oneToThree: return String(localized: "onboarding.estimate.one_to_three", defaultValue: "1 to 3 hours")
            case .threeToFour: return String(localized: "onboarding.estimate.three_to_four", defaultValue: "3 to 4 hours")
            case .fourToFive: return String(localized: "onboarding.estimate.four_to_five", defaultValue: "4 to 5 hours")
            case .fiveToSeven: return String(localized: "onboarding.estimate.five_to_seven", defaultValue: "5 to 7 hours")
            case .overSeven: return String(localized: "onboarding.estimate.over_seven", defaultValue: "Over 7 hours")
            }
        }
    }

    enum Projection {
        static let pace = String(localized: "onboarding.projection.pace", defaultValue: "At this pace, your phone takes")
        static func ofLife(_ years: Int) -> String {
            years == 1
                ? String(localized: "onboarding.projection.of_life_one", defaultValue: "year of your life")
                : String(localized: "onboarding.projection.of_life", defaultValue: "years of your life")
        }
        static func back(_ appName: String) -> String {
            String(localized: "onboarding.projection.back", defaultValue: "\(appName) can win you back")
        }
        static func years(_ count: Int) -> String {
            count == 1
                ? String(localized: "onboarding.projection.year_count_one", defaultValue: "1 year")
                : String(localized: "onboarding.projection.year_count", defaultValue: "\(count) years")
        }
        static let note = String(localized: "onboarding.projection.note", defaultValue: "From your answers, over 16 waking hours a day.")
        static let unknown = String(localized: "onboarding.projection.unknown", defaultValue: "You can make a plan without a screen time estimate.")
    }

    enum Attribution {
        static func title(_ appName: String) -> String {
            String(localized: "onboarding.attribution.title", defaultValue: "Where did you hear about \(appName)?")
        }
        static func label(_ choice: OnboardingAttribution) -> String {
            switch choice {
            case .appStore: return String(localized: "onboarding.attribution.app_store", defaultValue: "Browsing the App Store")
            case .social: return String(localized: "onboarding.attribution.social", defaultValue: "Instagram, TikTok or another social app")
            case .video: return String(localized: "onboarding.attribution.video", defaultValue: "YouTube")
            case .friend: return String(localized: "onboarding.attribution.friend", defaultValue: "A friend or family member")
            case .search: return String(localized: "onboarding.attribution.search", defaultValue: "A web search")
            case .article: return String(localized: "onboarding.attribution.article", defaultValue: "An article, podcast or newsletter")
            case .other: return String(localized: "onboarding.attribution.other", defaultValue: "Somewhere else")
            }
        }
    }

    enum Permission {
        static let title = String(localized: "onboarding.permission.title", defaultValue: "Allow Screen Time access")
        static func body(_ appName: String) -> String {
            String(localized: "onboarding.permission.body", defaultValue: "\(appName) locks apps through Apple's Screen Time. We never see which apps you use or what you do in them.")
        }
        static let allow = String(localized: "onboarding.permission.allow", defaultValue: "Allow access")
        static let withoutBlocking = String(localized: "onboarding.permission.without_blocking", defaultValue: "Continue without blocking")
        static let opening = String(localized: "onboarding.permission.opening", defaultValue: "Opening Screen Time…")
        static let slow = String(localized: "onboarding.permission.slow", defaultValue: "iOS is getting the request ready. This can take a few seconds.")
        static let retry = String(localized: "onboarding.setup.retry", defaultValue: "Try again")
    }

    /// Shown when Screen Time access was refused on a run that needs it (P3-24): why it is safe, and that the run needs it.
    enum Privacy {
        static let title = String(localized: "onboarding.privacy.title", defaultValue: "Your privacy comes first")
        static let device = String(localized: "onboarding.privacy.device", defaultValue: "Apple keeps your Screen Time data on your device. It never reaches us.")
        static let unseen = String(localized: "onboarding.privacy.unseen", defaultValue: "We can't see which apps you open or what you do in them.")
        static let revoke = String(localized: "onboarding.privacy.revoke", defaultValue: "You can turn access off any time in Settings.")
        static func needed(_ appName: String) -> String {
            String(localized: "onboarding.privacy.needed", defaultValue: "\(appName) can't lock anything without it, so it's needed to go on.")
        }
    }

    enum HowItWorks {
        static func title(_ appName: String) -> String {
            String(localized: "onboarding.how_it_works.title", defaultValue: "How \(appName) works")
        }
        static let lockTitle = String(localized: "onboarding.how_it_works.lock_title", defaultValue: "A locking task keeps your apps closed")
        static let lockBody = String(localized: "onboarding.how_it_works.lock_body", defaultValue: "Check it off, and they open again. No timer to wait out.")
        static let strictTitle = String(localized: "onboarding.how_it_works.strict_title", defaultValue: "Strict Mode and an Emergency Pass")
        static let strictBody = String(localized: "onboarding.how_it_works.strict_body", defaultValue: "Strict Mode stops a lock being switched off. An Emergency Pass opens your apps for fifteen minutes, once a day.")
    }

    enum Demo {
        static let task = String(localized: "onboarding.demo.task", defaultValue: "Finish the report")
        static let locked = String(localized: "onboarding.demo.locked", defaultValue: "Locked")
        static let open = String(localized: "onboarding.demo.open", defaultValue: "Open")
    }

    enum Setup {
        static let title = String(localized: "onboarding.setup.picker_title", defaultValue: "Choose apps to lock")
        static let body = String(localized: "onboarding.setup.picker_body", defaultValue: "Pick the apps that pull you away most. You can change them anytime on the Blocks tab.")
        static let pickerAction = String(localized: "onboarding.setup.picker_action", defaultValue: "Choose apps")
        static let changeApps = String(localized: "onboarding.setup.change_apps", defaultValue: "Change apps")
        /// The first task's button while no app is chosen on a run that needs them (P3-24).
        static let chooseToGoOn = String(localized: "onboarding.setup.choose_to_go_on", defaultValue: "Choose apps to lock")
        static let needed = String(localized: "onboarding.setup.needed", defaultValue: "Pick at least one app to lock to finish setting up.")
        static func selected(_ count: Int) -> String {
            String(localized: "onboarding.setup.selected", defaultValue: "Selected apps and categories: \(count)")
        }
    }

    enum FirstItem {
        static let title = String(localized: "onboarding.first_item.title", defaultValue: "What will you finish first?")
        static let body = String(localized: "onboarding.first_item.body", defaultValue: "Your chosen apps stay locked until this is done when blocking is set up.")
        static let placeholder = String(localized: "onboarding.first_item.placeholder", defaultValue: "Something you want done")
        static let when = String(localized: "onboarding.first_item.when", defaultValue: "When")
        static let today = String(localized: "onboarding.first_item.today", defaultValue: "Today")
        static let daily = String(localized: "onboarding.first_item.daily", defaultValue: "Every day")
        static let startsAt = String(localized: "onboarding.first_item.starts_at", defaultValue: "Locks from")
        static let save = String(localized: "onboarding.first_item.save", defaultValue: "Lock until it’s done")
        static let addAnyway = String(localized: "onboarding.first_item.add_anyway", defaultValue: "Add it anyway")
        static let failed = String(localized: "onboarding.first_item.failed", defaultValue: "That couldn't be saved. Please try again.")

        /// A suggested task's title.
        static func idea(_ idea: FirstTaskIdea) -> String {
            switch idea.id {
            case "putting_off": return String(localized: "onboarding.first_item.putting_off", defaultValue: "Finish one task I've been putting off")
            case "study": return String(localized: "onboarding.first_item.exam", defaultValue: "Study for my exam")
            case "work": return String(localized: "onboarding.first_item.project", defaultValue: "Work on my project for an hour")
            case "workout": return String(localized: "onboarding.first_item.workout", defaultValue: "Finish my workout")
            case "sleep": return String(localized: "onboarding.first_item.wind_down", defaultValue: "Get ready for bed")
            case "chores": return String(localized: "onboarding.first_item.chores", defaultValue: "Finish my chores")
            case "read": return String(localized: "onboarding.first_item.read", defaultValue: "Read for 20 minutes")
            case "routine": return String(localized: "onboarding.first_item.routine", defaultValue: "Morning routine")
            default: return String(localized: "onboarding.first_item.call", defaultValue: "Call someone I care about")
            }
        }
    }

    enum LockCheck {
        static let title = String(localized: "onboarding.lock_check.title", defaultValue: "Try opening a blocked app now")
        static let body = String(localized: "onboarding.lock_check.body", defaultValue: "Come back here when you have.")
        static let button = String(localized: "onboarding.lock_check.button", defaultValue: "I tried it")
        static func returnedTitle(_ appName: String) -> String {
            String(localized: "onboarding.lock_check.returned_title", defaultValue: "Still locked? That's \(appName).")
        }
        static let returnedBody = String(localized: "onboarding.lock_check.returned_body", defaultValue: "Check the task off, and your apps open.")
    }

    enum Rating {
        static func enjoying(_ appName: String) -> String {
            String(localized: "onboarding.rating.enjoying", defaultValue: "Are you enjoying \(appName) so far?")
        }
        static let yes = String(localized: "onboarding.rating.yes", defaultValue: "Yes")
        static let notReally = String(localized: "onboarding.rating.not_really", defaultValue: "Not really")
        static let rateTitle = String(localized: "onboarding.rating.rate_title", defaultValue: "Got 10 seconds to rate us on the App Store?")
        static func rateBody(_ appName: String) -> String {
            String(localized: "onboarding.rating.rate_body", defaultValue: "It helps other people find \(appName).")
        }
        static let rate = String(localized: "onboarding.rating.rate", defaultValue: "Rate on the App Store")
        static let feedbackTitle = String(localized: "onboarding.rating.feedback_title", defaultValue: "What could be better?")
        static let feedbackDetail = String(localized: "onboarding.rating.feedback_detail", defaultValue: "Tell us what got in your way. Your note goes straight to the developer.")
        static let feedbackPlaceholder = String(localized: "onboarding.rating.feedback_placeholder", defaultValue: "Write your thoughts here")
        static let feedbackSend = String(localized: "onboarding.rating.feedback_send", defaultValue: "Send")
        static func mailSubject(_ appName: String) -> String {
            String(localized: "onboarding.rating.mail.subject", defaultValue: "Feedback on \(appName)")
        }
    }

    /// The sleep lock's step (P3-24).
    enum Sleep {
        static let title = String(localized: "onboarding.sleep.title", defaultValue: "Lock them at night too?")
        static let body = String(localized: "onboarding.sleep.body", defaultValue: "The same apps stay locked from bedtime until you wake up, every night. Change it anytime on the Sleep tab.")
        static let bedtime = String(localized: "onboarding.sleep.bedtime", defaultValue: "Bedtime")
        static let wake = String(localized: "onboarding.sleep.wake", defaultValue: "Wake-up")
        static func night(_ hours: String) -> String {
            String(localized: "onboarding.sleep.night", defaultValue: "\(hours) of rest without your phone")
        }
        static let turnOn = String(localized: "onboarding.sleep.turn_on", defaultValue: "Turn on the sleep lock")
    }

    /// "Prevent uninstall while blocking", as a step (P3-24).
    enum Uninstall {
        static let title = String(localized: "onboarding.uninstall.title", defaultValue: "Make the lock hard to undo")
        static func body(_ appName: String) -> String {
            String(localized: "onboarding.uninstall.body", defaultValue: "While apps are locked, no app can be deleted, \(appName) included. It only applies during a lock, and you can turn it off in Profile once apps are unlocked.")
        }
        static let turnOn = String(localized: "onboarding.uninstall.turn_on", defaultValue: "Prevent uninstalling")
    }

    static let settingFailed = String(localized: "onboarding.setting_failed", defaultValue: "That couldn't be saved. Try again, or skip it for now.")

    enum Notifications {
        static let title = String(localized: "onboarding.notifications.title", defaultValue: "Get a heads up before a lock")
        static let body = String(localized: "onboarding.notifications.body", defaultValue: "A reminder when a timed routine starts, so a lock never catches you off guard.")
        static let turnOn = String(localized: "onboarding.notifications.turn_on", defaultValue: "Turn on reminders")
    }

    enum Widget {
        static let title = String(localized: "onboarding.widget.title", defaultValue: "See what's locked from your Home Screen")
        static func body(_ appName: String) -> String {
            String(localized: "onboarding.widget.body", defaultValue: "The \(appName) widget shows what's still locked today.")
        }
        static let step1 = String(localized: "onboarding.widget.step1", defaultValue: "Press and hold the Home Screen")
        static let step2 = String(localized: "onboarding.widget.step2", defaultValue: "Tap Edit, then Add Widget")
        static func step3(_ appName: String) -> String {
            String(localized: "onboarding.widget.step3", defaultValue: "Choose \(appName)")
        }
        static let done = String(localized: "onboarding.widget.done", defaultValue: "Done")
    }

    /// The Screen Time authorization messages, localized: the keys and English of `ScreenTimeAuthClassifier`, which the Blocks tab shows through `Auth.message` too (P2-07). The app's name arrives as `appName`.
    public enum Auth {
        static func denied(_ appName: String) -> String {
            String(localized: "screen.time.access.wasn.t.allowed.so", defaultValue: "Screen Time access wasn't allowed, so \(appName) can't block apps yet. Tap “Try again” to allow it. If no prompt appears, check Settings › Screen Time.")
        }

        static func failure(_ code: String?, appName: String) -> String {
            switch code {
            case "noPasscode":
                return String(localized: "apple.requires.a.device.passcode.before.granting", defaultValue: "Apple requires a device passcode before granting Screen Time access. Set one in Settings › Face ID & Passcode, then try again.")
            case "unauthorized":
                return String(localized: "screen.time.hasn.t.authorized.on.this", defaultValue: "Screen Time hasn't authorized \(appName) on this device. Tap “Try again”, or check Settings › Screen Time.")
            case "restricted":
                return String(localized: "screen.time.access.is.restricted.on.this", defaultValue: "Screen Time access is restricted on this device, for example by a parent or a device management profile.")
            case "conflict":
                return String(localized: "screen.time.is.already.being.managed.by", defaultValue: "Screen Time is already being managed by another app or by Family Sharing on this device.")
            case "invalidAccountType":
                return String(localized: "screen.time.access.needs.you.to.be", defaultValue: "Screen Time access needs you to be signed in to iCloud. Check Settings › [your name], then try again.")
            case "network":
                return String(localized: "couldn.t.reach.apple.to.confirm.screen", defaultValue: "Couldn't reach Apple to confirm Screen Time access. Check your connection and try again.")
            case "unavailable":
                return String(localized: "screen.time.isn.t.available.on.this", defaultValue: "Screen Time isn't available on this device right now. Please try again later.")
            default:
                return String(localized: "something.went.wrong.while.asking.for.screen", defaultValue: "Something went wrong while asking for Screen Time access. Please try again.")
            }
        }

        /// The text for a classified result; nil for a grant.
        public static func message(_ result: ScreenTimeAuthResult, appName: String) -> String? {
            switch result.outcome {
            case .granted: return nil
            case .denied: return denied(appName)
            case .unavailable: return failure("unavailable", appName: appName)
            case .failed: return failure(result.code, appName: appName)
            }
        }
    }

    /// "1 hr 45 min", locale-aware.
    static func duration(minutes: Int) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = minutes >= 60 ? [.hour, .minute] : [.minute]
        formatter.unitsStyle = .short
        return formatter.string(from: TimeInterval(minutes * 60)) ?? "\(minutes) min"
    }
}

// MARK: - The parts every screen shares

/// The ground: the house, and the beam that falls from the top edge, widening as it comes down and taking strength as the run goes on. `flood` is the room taking light when the demo's task is done.
private struct HouseGround: View {
    let light: Double
    var flood = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Palette.house
                beam(width: proxy.size.width, height: proxy.size.height, topHalf: 0.04, footHalf: 0.62, strength: 0.3)
                beam(width: proxy.size.width, height: proxy.size.height, topHalf: 0.015, footHalf: 0.2, strength: 0.2)
            }
        }
        .ignoresSafeArea()
        .animation(Motion.adjusted(.easeInOut(duration: Motion.fillSeconds), reduceMotion: reduceMotion), value: light)
        .animation(Motion.adjusted(.easeInOut(duration: Motion.fillSeconds), reduceMotion: reduceMotion), value: flood)
    }

    /// A shaft of light: it leaves `topHalf` of the edge on each side of the centre and has widened to `footHalf` where it reaches the foot of the room.
    private func beam(width: CGFloat, height: CGFloat, topHalf: CGFloat, footHalf: CGFloat, strength: Double) -> some View {
        Path { path in
            path.move(to: CGPoint(x: width * (0.5 - topHalf), y: -24))
            path.addLine(to: CGPoint(x: width * (0.5 + topHalf), y: -24))
            path.addLine(to: CGPoint(x: width * (0.5 + footHalf), y: height * 0.82))
            path.addLine(to: CGPoint(x: width * (0.5 - footHalf), y: height * 0.82))
            path.closeSubpath()
        }
        .fill(LinearGradient(
            colors: [Palette.glow.opacity(strength * (0.5 + 0.5 * light + flood)), Palette.glow.opacity(strength * 0.3), .clear],
            startPoint: .top,
            endPoint: .bottom
        ))
        .blur(radius: 18)
    }
}

/// The padlock: the first run's centrepiece and its face, orange with a glow, as the app icon and the launch screen show it. Its keyhole holds the light the run lets in (`lit`, 0 to 1); open, its shackle has swung aside.
public struct HouseLock: View {
    let size: CGFloat
    var lit = 0.0
    var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(size: CGFloat, lit: Double = 0, open: Bool = false) {
        self.size = size
        self.lit = lit
        self.open = open
    }

    private var stroke: CGFloat { size * 0.105 }

    public var body: some View {
        ZStack {
            Circle()
                .fill(Palette.accent)
                .frame(width: size * 1.3, height: size * 1.3)
                .blur(radius: size * 0.2)
                .opacity(0.3 + 0.4 * lit)
            VStack(spacing: -size * 0.54 - stroke * 0.6) {
                shackle
                    .frame(width: size * 0.56, height: size * 0.9)
                RoundedRectangle(cornerRadius: size * 0.19, style: .continuous)
                    .fill(Palette.accent)
                    .frame(width: size, height: size * 0.68)
                    .overlay(alignment: .top) {
                        keyhole.padding(.top, size * 0.18)
                    }
            }
        }
        .frame(width: size * 1.3, height: size * 1.4)
        .animation(Motion.adjusted(Motion.press, reduceMotion: reduceMotion), value: lit)
        .animation(Motion.adjusted(Motion.press, reduceMotion: reduceMotion), value: open)
        .accessibilityHidden(true)
    }

    /// The top of a capsule: an arch on two short legs, whose ends sit behind the body.
    private var shackle: some View {
        Capsule()
            .stroke(Palette.accent, lineWidth: stroke)
            .padding(stroke / 2)
            .mask(alignment: .top) {
                Rectangle().frame(height: size * 0.36)
            }
            .rotationEffect(.degrees(open ? -28 : 0), anchor: .bottomLeading)
            .offset(x: open ? size * 0.03 : 0, y: open ? -size * 0.05 : 0)
    }

    private var keyholeShape: some View {
        VStack(spacing: -size * 0.02) {
            Circle().frame(width: size * 0.2, height: size * 0.2)
            Capsule().frame(width: size * 0.1, height: size * 0.22)
        }
    }

    private var keyhole: some View {
        keyholeShape
            .foregroundStyle(Palette.house)
            .overlay {
                keyholeShape
                    .foregroundStyle(Palette.glow)
                    .shadow(color: Palette.glow, radius: size * 0.08)
                    .opacity(lit)
            }
    }
}

/// The one button of a screen: a pill of the screen's off-white with near-black text, the full width.
private struct HouseButton: View {
    let title: String
    var disabled = false
    /// Waiting on something outside the app (Screen Time's own prompt): a spinner before the title, and the button reads as working rather than off.
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if busy {
                    ProgressView()
                        .tint(Palette.house)
                }
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundStyle(Palette.house)
                .background(Palette.houseScreen, in: Capsule())
                .opacity(disabled && !busy ? 0.28 : 1)
                .animation(.easeOut(duration: 0.2), value: busy)
        }
        .buttonStyle(.plain)
        .buttonHaptic()
        .disabled(disabled || busy)
    }
}

/// Shown under the Screen Time button once Apple's prompt has kept the user waiting a few seconds, so the wait reads as iOS at work and not as a frozen screen.
private struct ScreenTimeWaitNote: View {
    let waiting: Bool
    @State private var slow = false

    var body: some View {
        Text(OnboardingText.Permission.slow)
            .font(.footnote)
            .foregroundStyle(Palette.houseScreen.opacity(0.7))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .opacity(slow ? 1 : 0)
            .frame(height: slow ? nil : 0)
            .animation(.easeOut(duration: 0.3), value: slow)
            .task(id: waiting) {
                slow = false
                guard waiting else { return }
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { slow = true }
            }
    }
}

/// The quiet way out: plain text, centered, above the button.
private struct HouseTextButton: View {
    let title: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.medium))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(Palette.houseScreen)
                .opacity(disabled ? 0.4 : 1)
        }
        .buttonStyle(.plain)
        .buttonHaptic()
        .disabled(disabled)
    }
}

/// A row to choose. Chosen, it turns to the screen's off-white and carries a check on the accent.
private struct HouseRow: View {
    let title: String
    var systemImage: String? = nil
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let systemImage {
                    AppIcon.image(systemImage)
                        .font(.body.weight(.semibold))
                        .frame(width: 24)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                ZStack {
                    Circle().fill(chosen ? Palette.accent : Palette.houseScreen.opacity(0.07))
                    if !chosen {
                        Circle().strokeBorder(Palette.houseScreen.opacity(0.5), lineWidth: 1.5)
                    } else {
                        AppIcon.image("checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Palette.house)
                    }
                }
                .frame(width: 24, height: 24)
            }
            .foregroundStyle(chosen ? Palette.house : Palette.houseScreen)
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .background(chosen ? Palette.houseScreen : Palette.houseRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .buttonHaptic()
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A screen's title and, under it, its one line of detail.
private struct HouseTitle: View {
    let title: String
    var detail: String? = nil
    var centered = true

    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: 8) {
            Text(title)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Palette.houseScreen)
                .multilineTextAlignment(centered ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Palette.houseScreen.opacity(0.68))
                    .multilineTextAlignment(centered ? .center : .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
    }
}

/// Back, the lock and Skip on one line, and the line of progress under it: how far the run has let light into the lock.
private struct HouseHeader: View {
    let model: OnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                Button {
                    model.back()
                } label: {
                    AppIcon.image("chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Palette.houseScreen)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .buttonHaptic()
                .accessibilityLabel(OnboardingText.back)
                .opacity(model.canGoBack ? 1 : 0)
                .accessibilityHidden(!model.canGoBack)
                .disabled(!model.canGoBack)
                Spacer(minLength: 0)
                HouseLock(size: 30, lit: model.light)
                    .modifier(LightPulse(trigger: model.light))
                Spacer(minLength: 0)
                Button {
                    model.skip()
                } label: {
                    Text(OnboardingText.skip)
                        .font(.body)
                        .foregroundStyle(Palette.houseScreen.opacity(0.6))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .buttonHaptic()
                .opacity(model.canSkip ? 1 : 0)
                .accessibilityHidden(!model.canSkip)
                .disabled(!model.canSkip)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.houseScreen.opacity(0.14))
                    Capsule().fill(Palette.accent).frame(width: max(10, proxy.size.width * model.light))
                }
            }
            .frame(height: 3)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .animation(Motion.adjusted(.easeInOut(duration: Motion.fillSeconds), reduceMotion: reduceMotion), value: model.light)
    }
}

/// A short swell each time `trigger` changes: the lock answering a tap. Nothing moves with Reduce Motion.
private struct LightPulse: ViewModifier {
    let trigger: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(up && !reduceMotion ? 1.22 : 1)
            .animation(Motion.adjusted(Motion.press, reduceMotion: reduceMotion), value: up)
            .onChange(of: trigger) { _, _ in
                up = true
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(240))
                    up = false
                }
            }
    }
}

/// Every screen's frame: the header, what the screen says, and its button at the bottom. `reveals` is the id of a field that just took the keyboard: the words scroll until it can be seen.
private struct HouseScreen<Content: View, Footer: View>: View {
    let model: OnboardingModel
    var showsHeader = true
    /// Whether the screen's words fill the height, as a statement's do, instead of sitting under the header.
    var fills = false
    var reveals: Int?
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            if showsHeader {
                HouseHeader(model: model)
            }
            GeometryReader { proxy in
                ScrollViewReader { scroll in
                    ScrollView {
                        content()
                            .padding(.horizontal, 20)
                            .padding(.top, 8)
                            .padding(.bottom, 16)
                            .frame(maxWidth: .infinity, minHeight: fills ? proxy.size.height : nil, alignment: .top)
                            .padColumn()
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: reveals) { _, field in
                        guard let field else { return }
                        withAnimation(Motion.adjusted(Motion.scroll, reduceMotion: reduceMotion)) {
                            scroll.scrollTo(field, anchor: .bottom)
                        }
                    }
                }
            }
            footer()
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 8)
                .padColumn()
        }
    }
}

/// A title that types itself out. Its place is the whole line's, so nothing under it moves; with Reduce Motion it is there at once.
private struct TypedTitle: View {
    let text: String
    let onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var typed = 0
    @State private var finished = false

    private var shown: String { reduceMotion ? text : String(text.prefix(typed)) }

    var body: some View {
        ZStack {
            Text(text).hidden()
            (Text(verbatim: shown) + Text(verbatim: finished || reduceMotion ? "" : "|").foregroundStyle(Palette.accent))
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Palette.houseScreen)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .task {
            guard !reduceMotion else {
                onDone()
                return
            }
            for count in 1...max(text.count, 1) {
                try? await Task.sleep(for: .milliseconds(48))
                guard !Task.isCancelled else { return }
                typed = count
            }
            finished = true
            onDone()
        }
    }
}

/// A figure counted up from nothing when it appears (at once with Reduce Motion), with one light tap as it lands.
private struct CountingFigure: View {
    let value: Double
    var font: Font = .system(.largeTitle, design: .rounded).weight(.bold)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0
    @State private var landed = 0

    var body: some View {
        Text(verbatim: shown.formatted(.number.precision(.fractionLength(0))))
            .font(font)
            .monospacedDigit()
            .contentTransition(.numericText(value: shown))
            .padding(.top, 8)
            .accessibilityLabel(Text(verbatim: value.formatted(.number.precision(.fractionLength(0)))))
            .task {
                guard !reduceMotion else {
                    shown = value
                    return
                }
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 1.1)) { shown = value }
                try? await Task.sleep(for: .milliseconds(1150))
                guard !Task.isCancelled else { return }
                landed += 1
            }
            .onChange(of: landed) { _, _ in Haptic.light() }
    }
}

/// A drawn stand-in for Apple's prompt, so the real one is no surprise: our own shapes, no Apple text.
private struct PromptPreview: View {
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                AppIcon.image("hourglass")
                    .font(.title)
                    .foregroundStyle(Palette.accent)
                RoundedRectangle(cornerRadius: 3).fill(Palette.houseScreen.opacity(0.35)).frame(width: 150, height: 10)
                RoundedRectangle(cornerRadius: 3).fill(Palette.houseScreen.opacity(0.2)).frame(width: 190, height: 8)
                RoundedRectangle(cornerRadius: 3).fill(Palette.houseScreen.opacity(0.2)).frame(width: 120, height: 8)
            }
            .padding(.vertical, 20)
            Rectangle().fill(Palette.houseScreen.opacity(0.12)).frame(height: 1)
            HStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 3).fill(Palette.houseScreen.opacity(0.25)).frame(width: 60, height: 10)
                    .frame(maxWidth: .infinity)
                Rectangle().fill(Palette.houseScreen.opacity(0.12)).frame(width: 1, height: 44)
                RoundedRectangle(cornerRadius: 3).fill(Palette.accent).frame(width: 60, height: 10)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .bottom) {
                        AppIcon.image("arrow.up")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Palette.accent)
                            .offset(y: 34)
                    }
            }
        }
        .frame(width: 270)
        .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .frame(maxWidth: .infinity)
        .padding(.bottom, 20)
        .accessibilityHidden(true)
    }
}

// MARK: - The questions

/// The welcome: the shut lock in the beam, the promise typed out, and the way in.
private struct WelcomeScreen: View {
    let model: OnboardingModel
    @State private var typed = false

    var body: some View {
        HouseScreen(model: model, showsHeader: false, fills: true) {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button {
                        model.skip()
                    } label: {
                        Text(OnboardingText.skip)
                            .font(.body)
                            .foregroundStyle(Palette.houseScreen.opacity(0.6))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .buttonHaptic()
                }
                .padding(.trailing, 4)
                Spacer(minLength: 24)
                HouseLock(size: 150, lit: typed ? 0.4 : 0.12)
                    .padding(.bottom, 32)
                TypedTitle(text: OnboardingText.Welcome.title) { typed = true }
                Text(OnboardingText.Welcome.body(model.appName))
                    .font(.body)
                    .foregroundStyle(Palette.houseScreen.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                    .padding(.top, 16)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(typed ? 1 : 0)
                Spacer(minLength: 24)
            }
            .frame(maxWidth: .infinity)
        } footer: {
            VStack(spacing: 8) {
                if !model.replay {
                    HouseTextButton(title: OnboardingText.Restore.action, disabled: model.restoring) {
                        Task { await model.restorePurchases() }
                    }
                    if let note = model.restoreNote {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(Palette.houseScreen.opacity(0.6))
                            .multilineTextAlignment(.center)
                    }
                }
                HouseButton(title: OnboardingText.Welcome.start) { model.next() }
            }
        }
    }
}

/// What the user would like to get done.
private struct GoalScreen: View {
    let model: OnboardingModel

    var body: some View {
        HouseScreen(model: model) {
            VStack(alignment: .leading, spacing: 12) {
                HouseTitle(title: OnboardingText.Goal.title, detail: OnboardingText.Goal.body)
                    .padding(.bottom, 16)
                ForEach(OnboardingGoal.allCases, id: \.self) { goal in
                    HouseRow(title: OnboardingText.Goal.label(goal), systemImage: OnboardingText.Goal.symbol(goal), chosen: model.goals.contains(goal)) {
                        model.toggleGoal(goal)
                    }
                }
            }
        } footer: {
            HouseButton(title: OnboardingText.continueLabel, disabled: model.goals.isEmpty) { model.next() }
        }
    }
}

/// The questions step (P3-24): three pages, one question each, in the reference's style: the question on the left, under it one tall pill per answer. A tap picks the answer and, a moment later, moves on; Back goes to the page before. The tasks left unfinished, the screen time as a range, what describes the user.
private struct QuestionsScreen: View {
    let model: OnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HouseScreen(model: model) {
            page(model.questionPage)
                .id(model.questionPage)
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))
        } footer: {
            EmptyView()
        }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.questionPage)
    }

    @ViewBuilder private func page(_ page: OnboardingModel.QuestionPage) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            switch page {
            case .unfinished:
                HouseTitle(title: OnboardingText.Questions.unfinished, centered: false)
                options {
                    ForEach(OnboardingUnfinished.allCases, id: \.self) { answer in
                        HouseOption(title: OnboardingText.Questions.label(answer), chosen: model.unfinished == answer) {
                            pick(page) { model.chooseUnfinished(answer) }
                        }
                    }
                }
            case .screenTime:
                HouseTitle(title: OnboardingText.Estimate.title, centered: false)
                options {
                    ForEach(OnboardingScreenTime.allCases, id: \.self) { range in
                        HouseOption(title: OnboardingText.Estimate.label(range), chosen: model.screenTimeRange == range) {
                            pick(page) { model.chooseScreenTime(range) }
                        }
                    }
                    HouseOption(title: OnboardingText.Estimate.unknown, chosen: model.estimateAnswered && model.estimateUnknown) {
                        pick(page) { model.chooseScreenTime(nil) }
                    }
                }
            case .age:
                HouseTitle(title: OnboardingText.Questions.age, centered: false)
                options {
                    ForEach(OnboardingAge.allCases, id: \.self) { band in
                        HouseOption(title: OnboardingText.Questions.label(band), chosen: model.age == band) {
                            pick(page) { model.chooseAge(band) }
                        }
                    }
                }
            case .occupation:
                HouseTitle(title: OnboardingText.Questions.occupation, centered: false)
                options {
                    ForEach(OnboardingOccupation.allCases, id: \.self) { answer in
                        HouseOption(title: OnboardingText.Questions.label(answer), systemImage: OnboardingText.Questions.symbol(answer), chosen: model.occupationAnswer == answer) {
                            pick(page) { model.chooseOccupation(answer) }
                        }
                    }
                }
            }
        }
    }

    private func options<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(spacing: 12) { rows() }
    }

    /// The answer is kept at once; the page turns a moment later, so the pick is seen.
    private func pick(_ page: OnboardingModel.QuestionPage, _ choose: () -> Void) {
        choose()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 120 : 320))
            guard model.questionPage == page, model.state.phase == .plan(.questions) else { return }
            model.nextQuestion()
        }
    }
}

/// One answer of the questions step: a tall pill on the house, an optional symbol in the accent, the answer in large type. Picked, it takes the screen's off-white.
private struct HouseOption: View {
    let title: String
    var systemImage: String? = nil
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                if let systemImage {
                    AppIcon.image(systemImage)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(chosen ? Palette.house : Palette.accent)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.title3)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
            }
            .foregroundStyle(chosen ? Palette.house : Palette.houseScreen)
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(chosen ? Palette.houseScreen : Palette.houseRaised, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.houseScreen.opacity(chosen ? 0 : 0.08), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .buttonHaptic()
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// The time the user could win back this year, counted up.
private struct ProjectionScreen: View {
    let model: OnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The good news comes a moment after the figure has landed.
    @State private var showsBack = false

    var body: some View {
        HouseScreen(model: model, fills: true) {
            VStack(spacing: 0) {
                Spacer(minLength: 40)
                if let life = model.lifeProjection {
                    VStack(spacing: 6) {
                        Text(OnboardingText.Projection.pace)
                            .font(.title3)
                            .foregroundStyle(Palette.houseScreen.opacity(0.7))
                        CountingFigure(value: Double(life.yearsOfLife), font: .system(size: 88, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.houseScreen)
                        Text(OnboardingText.Projection.ofLife(life.yearsOfLife))
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Palette.houseScreen)
                    }
                    .accessibilityElement(children: .combine)
                    if showsBack {
                        VStack(spacing: 6) {
                            Text(OnboardingText.Projection.back(model.appName))
                                .font(.title3)
                                .foregroundStyle(Palette.houseScreen.opacity(0.7))
                            Text(OnboardingText.Projection.years(life.yearsBack))
                                .font(.system(size: 44, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.accent)
                        }
                        .padding(.top, 40)
                        .accessibilityElement(children: .combine)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    Spacer(minLength: 32)
                    Text(OnboardingText.Projection.note)
                        .font(.caption)
                        .foregroundStyle(Palette.houseScreen.opacity(0.45))
                } else {
                    Text(OnboardingText.Projection.unknown)
                        .font(.body)
                        .foregroundStyle(Palette.houseScreen.opacity(0.72))
                    Spacer(minLength: 40)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
        } footer: {
            HouseButton(title: OnboardingText.continueLabel) { model.next() }
        }
        .task {
            guard model.lifeProjection != nil, !showsBack else { return }
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(1900)) }
            guard !Task.isCancelled else { return }
            withAnimation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion)) { showsBack = true }
            Haptic.success()
        }
    }
}

/// Where the user heard of the app: the one answer that leaves the device.
private struct AttributionScreen: View {
    let model: OnboardingModel

    var body: some View {
        HouseScreen(model: model) {
            VStack(alignment: .leading, spacing: 12) {
                HouseTitle(title: OnboardingText.Attribution.title(model.appName), detail: nil)
                    .padding(.bottom, 16)
                ForEach(OnboardingAttribution.allCases, id: \.self) { choice in
                    HouseRow(title: OnboardingText.Attribution.label(choice), chosen: model.attribution == choice) {
                        model.attribution = choice
                        model.answerChanged()
                    }
                }
            }
        } footer: {
            HouseButton(title: OnboardingText.continueLabel) { model.next() }
        }
    }
}

/// Screen Time access: what it is for, a picture of Apple's prompt, and the button. A refusal shows why and can be passed; access is asked again with the apps.
private struct PermissionScreen: View {
    let model: OnboardingModel

    private var refusal: String? {
        model.earlyAuthResult.flatMap { OnboardingText.Auth.message($0, appName: model.appName) }
    }

    var body: some View {
        HouseScreen(model: model, fills: true) {
            VStack(alignment: .leading, spacing: 0) {
                HouseTitle(title: OnboardingText.Permission.title, detail: OnboardingText.Permission.body(model.appName), centered: false)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                PromptPreview()
                if model.isMac {
                    MacNoticeCard { model.macNoticeAppeared() }
                } else if let refusal {
                    Text(refusal)
                        .font(.footnote)
                        .foregroundStyle(Palette.alert)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.explainsPrivacy {
                        PrivacyCard(appName: model.appName)
                            .padding(.top, 16)
                    }
                }
                Spacer(minLength: 24)
            }
        } footer: {
            VStack(spacing: 8) {
                // Without access the run goes on only where it is not required (a device where asking again cannot help).
                if refusal != nil, !model.accessRequired {
                    HouseTextButton(title: OnboardingText.Permission.withoutBlocking) { model.next() }
                }
                if model.isMac || model.authorization == .approved {
                    HouseButton(title: OnboardingText.continueLabel) { model.next() }
                } else {
                    ScreenTimeWaitNote(waiting: model.requesting)
                    HouseButton(title: model.requesting ? OnboardingText.Permission.opening : (refusal == nil ? OnboardingText.Permission.allow : OnboardingText.Permission.retry), busy: model.requesting) {
                        Task { await model.requestAccess() }
                    }
                }
            }
        }
    }
}

// MARK: - What the lock does

/// The paywall's place in the flow: its cover goes up as the screen appears, and the flow goes on when it is gone.
private struct PaywallWait: View {
    let model: OnboardingModel

    var body: some View {
        HouseScreen(model: model, showsHeader: false, fills: true) {
            ProgressView()
                .tint(Palette.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } footer: {
            EmptyView()
        }
        .task { await model.showPaywallIfNeeded() }
    }
}

/// How locking works, in two cards; the first shows it.
private struct HowItWorksScreen: View {
    let model: OnboardingModel

    var body: some View {
        HouseScreen(model: model) {
            VStack(alignment: .leading, spacing: 16) {
                HouseTitle(title: OnboardingText.HowItWorks.title(model.appName), centered: false)
                    .padding(.bottom, 8)
                HouseCard(title: OnboardingText.HowItWorks.lockTitle, text: OnboardingText.HowItWorks.lockBody) {
                    LockDemo(model: model)
                        .padding(.bottom, 16)
                }
                HouseCard(title: OnboardingText.HowItWorks.strictTitle, text: OnboardingText.HowItWorks.strictBody) {
                    EmptyView()
                }
            }
        } footer: {
            HouseButton(title: OnboardingText.continueLabel) { model.next() }
        }
    }
}

private struct HouseCard<Top: View>: View {
    let title: String
    let text: String
    @ViewBuilder let top: () -> Top

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            top()
            Text(title)
                .font(.headline)
                .foregroundStyle(Palette.houseScreen)
                .fixedSize(horizontal: false, vertical: true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Palette.houseScreen.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// The demo: a task is checked off, the lock opens, and the room takes light; then it starts over. With Reduce Motion the end stays on show.
private struct LockDemo: View {
    let model: OnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var checked = false
    @State private var open = false

    var body: some View {
        ZStack {
            Rectangle().fill(Palette.house)
            RadialGradient(colors: [Palette.glow.opacity(0.5), .clear], center: .center, startRadius: 8, endRadius: 170)
                .opacity(open ? 1 : 0)
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        AppIcon.image(checked ? "checkmark.circle.fill" : "circle")
                            .font(.body)
                            .foregroundStyle(checked ? AnyShapeStyle(Palette.done) : AnyShapeStyle(Palette.houseScreen.opacity(0.5)))
                            .contentTransition(.symbolEffect(.replace))
                        Text(OnboardingText.Demo.task)
                            .font(.subheadline.weight(.semibold))
                            .strikethrough(checked)
                            .foregroundStyle(Palette.houseScreen)
                    }
                    HStack(spacing: 8) {
                        ForEach(0..<3, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Palette.houseScreen.opacity(open ? 0.6 : 0.16))
                                .frame(width: 22, height: 22)
                        }
                        Text(open ? OnboardingText.Demo.open : OnboardingText.Demo.locked)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(open ? Palette.done : Palette.houseScreen.opacity(0.6))
                    }
                }
                Spacer(minLength: 8)
                HouseLock(size: 58, lit: open ? 1 : 0.55, open: open)
            }
            .padding(16)
        }
        .frame(height: 108)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: checked)
        .animation(Motion.adjusted(Motion.press, reduceMotion: reduceMotion), value: open)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(OnboardingText.HowItWorks.lockTitle)
        .task {
            if reduceMotion {
                checked = true
                open = true
                model.lightTheRoom(true)
                return
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.6))
                guard !Task.isCancelled else { return }
                checked = true
                try? await Task.sleep(for: .milliseconds(900))
                guard !Task.isCancelled else { return }
                // The room takes light with the lock: the beam behind every screen brightens.
                open = true
                model.lightTheRoom(true)
                try? await Task.sleep(for: .seconds(3.4))
                guard !Task.isCancelled else { return }
                checked = false
                open = false
                model.lightTheRoom(false)
            }
        }
        .onDisappear { model.lightTheRoom(false) }
    }
}

/// The first locking task, with the app picker. A replay shows the apps only.
private struct FirstItemScreen: View {
    @Bindable var model: OnboardingModel

    private var refusal: String? {
        model.authResult.flatMap { OnboardingText.Auth.message($0, appName: model.appName) }
    }

    /// Access is missing and must be asked for before anything can lock.
    private var needsAccess: Bool {
        !model.isMac && model.authorization != .approved
    }

    private var title: Binding<String> {
        Binding(
            get: { model.itemTitle },
            set: {
                model.itemTitle = String($0.prefix(OnboardingModel.titleLimit))
                model.titleEdited()
            }
        )
    }

    var body: some View {
        HouseScreen(model: model) {
            VStack(alignment: .leading, spacing: 16) {
                if model.replay {
                    HouseTitle(title: OnboardingText.Setup.title, detail: OnboardingText.Setup.body, centered: false)
                } else {
                    HouseTitle(title: OnboardingText.FirstItem.title, detail: OnboardingText.FirstItem.body, centered: false)
                    TextField(OnboardingText.FirstItem.placeholder, text: title)
                        .font(.body)
                        .foregroundStyle(Palette.houseScreen)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 52)
                        .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityLabel(OnboardingText.FirstItem.title)
                    ForEach(model.firstTaskIdeas) { idea in
                        HouseRow(title: OnboardingText.FirstItem.idea(idea), chosen: model.itemFromSuggestion && model.itemTitle == OnboardingText.FirstItem.idea(idea)) {
                            model.use(idea)
                        }
                    }
                    Picker(OnboardingText.FirstItem.when, selection: $model.itemDaily) {
                        Text(OnboardingText.FirstItem.today).tag(false)
                        Text(OnboardingText.FirstItem.daily).tag(true)
                    }
                    .pickerStyle(.segmented)
                    if model.itemDaily {
                        DatePicker(OnboardingText.FirstItem.startsAt, selection: $model.itemTime, displayedComponents: .hourAndMinute)
                            .foregroundStyle(Palette.houseScreen)
                    }
                }
                apps
                if let refusal {
                    Text(refusal)
                        .font(.footnote)
                        .foregroundStyle(Palette.alert)
                        .fixedSize(horizontal: false, vertical: true)
                    if needsAccess, model.explainsPrivacy {
                        PrivacyCard(appName: model.appName)
                    }
                } else if model.accessRequired, !needsAccess, model.selectionCount == 0 {
                    Text(OnboardingText.Setup.needed)
                        .font(.footnote)
                        .foregroundStyle(Palette.houseScreen.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if model.saveFailed {
                    Text(OnboardingText.FirstItem.failed)
                        .font(.footnote)
                        .foregroundStyle(Palette.alert)
                }
            }
        } footer: {
            VStack(spacing: 8) {
                // A run that needs access and apps has no way around them (P3-24).
                if !model.accessRequired {
                    if !model.replay, needsAccess, refusal != nil, model.itemReady {
                        HouseTextButton(title: OnboardingText.FirstItem.addAnyway) { model.saveItem() }
                    }
                    HouseTextButton(title: OnboardingText.notNow, disabled: model.saving) { model.skipItem() }
                }
                if needsAccess {
                    ScreenTimeWaitNote(waiting: model.requesting)
                }
                HouseButton(title: primaryTitle, disabled: primaryDisabled, busy: needsAccess && model.requesting, action: primaryAction)
            }
        }
    }

    /// The apps: the picker on a device that can block, the notice on a Mac.
    @ViewBuilder private var apps: some View {
        if model.isMac {
            MacNoticeCard { model.macNoticeAppeared() }
        } else if model.authorization == .approved {
            AppsRow(
                title: model.selectionCount > 0 ? OnboardingText.Setup.changeApps : OnboardingText.Setup.pickerAction,
                detail: model.selectionCount > 0 ? OnboardingText.Setup.selected(model.selectionCount) : nil
            ) {
                Task { await model.chooseApps() }
            }
        }
    }

    private var primaryTitle: String {
        if model.isMac { return model.replay ? OnboardingText.continueLabel : OnboardingText.FirstItem.addAnyway }
        if needsAccess {
            if model.requesting { return OnboardingText.Permission.opening }
            return refusal == nil ? OnboardingText.Permission.allow : OnboardingText.Permission.retry
        }
        if model.replay { return OnboardingText.continueLabel }
        if model.accessRequired, model.selectionCount == 0 { return OnboardingText.Setup.chooseToGoOn }
        return model.canLock ? OnboardingText.FirstItem.save : OnboardingText.FirstItem.addAnyway
    }

    private var primaryDisabled: Bool {
        if model.isMac { return model.replay ? false : !model.itemReady }
        if needsAccess { return model.requesting }
        if model.accessRequired, model.selectionCount == 0 { return false }
        return model.replay ? model.selectionCount == 0 : !model.itemReady
    }

    private var primaryAction: () -> Void {
        if model.isMac {
            return { if model.replay { model.skipItem() } else { model.saveItem() } }
        }
        if needsAccess { return { Task { await model.requestAccess() } } }
        if model.replay { return { model.finishSetup() } }
        if model.accessRequired, model.selectionCount == 0 { return { Task { await model.chooseApps() } } }
        return { model.saveItem() }
    }
}

/// Why Screen Time access is safe to give, shown after a refusal on a run that needs it (P3-24).
private struct PrivacyCard: View {
    let appName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                AppIcon.image("lock.shield.fill")
                    .font(.title3)
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
                Text(OnboardingText.Privacy.title)
                    .font(.headline)
                    .foregroundStyle(Palette.houseScreen)
            }
            point("iphone", OnboardingText.Privacy.device)
            point("eye.slash", OnboardingText.Privacy.unseen)
            point("gearshape", OnboardingText.Privacy.revoke)
            Text(OnboardingText.Privacy.needed(appName))
                .font(.footnote)
                .foregroundStyle(Palette.houseScreen.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            AppIcon.image(symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Palette.houseScreen)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The way to the app picker, with what is chosen so far.
private struct AppsRow: View {
    let title: String
    let detail: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                AppIcon.image("square.grid.2x2")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Palette.houseScreen)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body)
                        .foregroundStyle(Palette.houseScreen)
                    if let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(Palette.houseScreen.opacity(0.6))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                AppIcon.image("chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.houseScreen.opacity(0.5))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .buttonHaptic()
    }
}

/// The lock is up: the user goes to try it and comes back to find it shut.
private struct LockCheckScreen: View {
    let model: OnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HouseScreen(model: model, showsHeader: false, fills: true) {
            VStack(spacing: 0) {
                Spacer(minLength: 40)
                HouseLock(size: 130, lit: 1)
                    .padding(.bottom, 32)
                if model.returnedFromTry {
                    HouseTitle(title: OnboardingText.LockCheck.returnedTitle(model.appName), detail: OnboardingText.LockCheck.returnedBody)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                } else {
                    HouseTitle(title: OnboardingText.LockCheck.title, detail: OnboardingText.LockCheck.body)
                }
                Spacer(minLength: 40)
            }
            .padding(.horizontal, 8)
            .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.returnedFromTry)
        } footer: {
            HouseButton(title: model.returnedFromTry ? OnboardingText.continueLabel : OnboardingText.LockCheck.button) { model.finishTry() }
        }
        .task { await model.verifyLock() }
    }
}

/// The rating ask, a sheet over the lock's screen: one question, then the App Store or a note to the developer.
private struct OnboardingRatingSheet: View {
    @Bindable var model: OnboardingRatingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var writing: Bool

    var body: some View {
        ZStack {
            Palette.house.ignoresSafeArea()
            VStack(spacing: 0) {
                Capsule()
                    .fill(Palette.houseScreen.opacity(0.3))
                    .frame(width: 36, height: 5)
                    .padding(.top, 8)
                    .accessibilityHidden(true)
                ScrollView {
                    VStack(spacing: 16) {
                        switch model.step {
                        case .enjoying:
                            HouseLock(size: 64, lit: 1)
                                .padding(.top, 4)
                            HouseTitle(title: OnboardingText.Rating.enjoying(model.appName))
                            HouseButton(title: OnboardingText.Rating.yes) { model.answer(.yes) }
                            HouseTextButton(title: OnboardingText.Rating.notReally) { model.answer(.notReally) }
                        case .appStore:
                            HouseTitle(title: OnboardingText.Rating.rateTitle, detail: OnboardingText.Rating.rateBody(model.appName))
                                .padding(.top, 8)
                            HouseButton(title: OnboardingText.Rating.rate) { model.rate() }
                            HouseTextButton(title: OnboardingText.notNow) { model.skip() }
                        case .feedback:
                            HouseTitle(title: OnboardingText.Rating.feedbackTitle, detail: OnboardingText.Rating.feedbackDetail)
                                .padding(.top, 8)
                            ZStack(alignment: .topLeading) {
                                if model.feedback.isEmpty {
                                    Text(OnboardingText.Rating.feedbackPlaceholder)
                                        .foregroundStyle(Palette.houseScreen.opacity(0.55))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 8)
                                }
                                TextEditor(text: $model.feedback)
                                    .foregroundStyle(Palette.houseScreen)
                                    .scrollContentBackground(.hidden)
                                    .focused($writing)
                            }
                            .frame(minHeight: 96, maxHeight: 150)
                            .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .onAppear { writing = true }
                            HouseButton(title: OnboardingText.Rating.feedbackSend, disabled: !model.canSend) {
                                writing = false
                                model.sendFeedback()
                            }
                            HouseTextButton(title: OnboardingText.notNow) { model.skip() }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                    .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.step)
                }
            }
        }
        .tint(Palette.accent)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onDisappear { model.skip() }
    }
}

/// The sleep lock (P3-24): the night's two times and the hours they give, then on or later.
private struct SleepStepScreen: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        HouseScreen(model: model, fills: true) {
            VStack(spacing: 0) {
                Spacer(minLength: 32)
                ZStack {
                    Circle().fill(Palette.houseRaised).frame(width: 136, height: 136)
                    AppIcon.image("moon.stars.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(Palette.houseScreen)
                        .symbolEffect(.pulse, options: .nonRepeating)
                }
                .padding(.bottom, 32)
                .accessibilityHidden(true)
                HouseTitle(title: OnboardingText.Sleep.title, detail: OnboardingText.Sleep.body)
                HStack(spacing: 12) {
                    HouseTimeField(label: OnboardingText.Sleep.bedtime, time: $model.sleepBedtime)
                    HouseTimeField(label: OnboardingText.Sleep.wake, time: $model.sleepWake)
                }
                .padding(.top, 24)
                Text(OnboardingText.Sleep.night(OnboardingText.duration(minutes: SleepRules.minutes(bedtime: model.sleepBedtime, wake: model.sleepWake))))
                    .font(.footnote)
                    .foregroundStyle(Palette.houseScreen.opacity(0.6))
                    .padding(.top, 12)
                    .opacity(model.sleepNightValid ? 1 : 0)
                if model.settingFailed {
                    Text(OnboardingText.settingFailed)
                        .font(.footnote)
                        .foregroundStyle(Palette.alert)
                        .padding(.top, 8)
                }
                Spacer(minLength: 32)
            }
            .padding(.horizontal, 8)
        } footer: {
            VStack(spacing: 8) {
                HouseTextButton(title: OnboardingText.notNow) { model.sleepLater() }
                HouseButton(title: OnboardingText.Sleep.turnOn, disabled: !model.sleepNightValid) {
                    model.turnOnSleepLock(label: EngagementText.sleepLabel)
                    if !model.settingFailed { Haptic.success() }
                }
            }
        }
    }
}

/// A time of the night, `HH:MM`, on the house.
private struct HouseTimeField: View {
    let label: String
    @Binding var time: String

    private var date: Binding<Date> {
        Binding(
            get: {
                let parts = time.split(separator: ":").compactMap { Int($0) }
                return Calendar.current.date(bySettingHour: parts.first ?? 23, minute: parts.count > 1 ? parts[1] : 0, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.houseScreen.opacity(0.6))
            DatePicker("", selection: date, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .environment(\.colorScheme, .dark)
                .accessibilityLabel(label)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// "Prevent uninstall while blocking" (P3-24), on or later.
private struct UninstallStepScreen: View {
    let model: OnboardingModel

    var body: some View {
        HouseScreen(model: model, fills: true) {
            VStack(spacing: 0) {
                Spacer(minLength: 40)
                ZStack {
                    Circle().fill(Palette.houseRaised).frame(width: 136, height: 136)
                    AppIcon.image("trash.slash.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(Palette.houseScreen)
                        .symbolEffect(.bounce, options: .nonRepeating)
                }
                .padding(.bottom, 32)
                .accessibilityHidden(true)
                HouseTitle(title: OnboardingText.Uninstall.title, detail: OnboardingText.Uninstall.body(model.appName))
                if model.settingFailed {
                    Text(OnboardingText.settingFailed)
                        .font(.footnote)
                        .foregroundStyle(Palette.alert)
                        .padding(.top, 12)
                }
                Spacer(minLength: 40)
            }
            .padding(.horizontal, 8)
        } footer: {
            VStack(spacing: 8) {
                HouseTextButton(title: OnboardingText.notNow) { model.uninstallLockLater() }
                HouseButton(title: OnboardingText.Uninstall.turnOn) {
                    model.turnOnUninstallLock()
                    if !model.settingFailed { Haptic.success() }
                }
            }
        }
    }
}

/// The reminders.
private struct NotificationsScreen: View {
    let model: OnboardingModel

    var body: some View {
        HouseScreen(model: model, fills: true) {
            VStack(spacing: 0) {
                Spacer(minLength: 40)
                ZStack {
                    Circle().fill(Palette.houseRaised).frame(width: 136, height: 136)
                    AppIcon.image("bell.badge.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(Palette.houseScreen)
                }
                .padding(.bottom, 32)
                .accessibilityHidden(true)
                HouseTitle(title: OnboardingText.Notifications.title, detail: OnboardingText.Notifications.body)
                Spacer(minLength: 40)
            }
            .padding(.horizontal, 8)
        } footer: {
            VStack(spacing: 8) {
                HouseTextButton(title: OnboardingText.notNow, disabled: model.askingReminders) { model.remindersLater() }
                HouseButton(title: OnboardingText.Notifications.turnOn, disabled: model.askingReminders) {
                    Task { await model.turnOnReminders() }
                }
            }
        }
    }
}

/// The widget, in three steps.
private struct WidgetScreen: View {
    let model: OnboardingModel

    private var steps: [(symbol: String, text: String)] {
        [
            ("hand.tap", OnboardingText.Widget.step1),
            ("square.and.pencil", OnboardingText.Widget.step2),
            ("rectangle.on.rectangle", OnboardingText.Widget.step3(model.appName)),
        ]
    }

    var body: some View {
        HouseScreen(model: model) {
            VStack(alignment: .leading, spacing: 16) {
                HouseTitle(title: OnboardingText.Widget.title, detail: OnboardingText.Widget.body(model.appName), centered: false)
                ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                    HStack(alignment: .top, spacing: 16) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Palette.houseRaised)
                                .frame(width: 54, height: 54)
                            AppIcon.image(step.symbol)
                                .font(.title3)
                                .foregroundStyle(Palette.houseScreen)
                        }
                        .accessibilityHidden(true)
                        Text(step.text)
                            .font(.body)
                            .foregroundStyle(Palette.houseScreen)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 16)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        } footer: {
            HouseButton(title: OnboardingText.Widget.done) { model.next() }
        }
    }
}

// MARK: - The cover

/// The first run, screen by screen, over the house. The App target shows it full screen (`NativeOnboardingPresenter`), in the dark style.
public struct OnboardingScreen: View {
    @Bindable var model: OnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    public init(model: OnboardingModel) {
        self.model = model
    }

    public var body: some View {
        ZStack {
            HouseGround(light: model.light, flood: model.roomLit ? 1 : 0)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Palette.house)
        .tint(Palette.accent)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onAppear { model.appear() }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.state)
        .onChange(of: scenePhase) { _, phase in
            // The lock is to be tried: leaving the app is the try, and coming back is the answer.
            switch phase {
            case .background: model.leftToTryTheLock()
            case .active: model.returnedFromTheTry()
            default: break
            }
        }
        .sheet(isPresented: Binding(get: { model.rating != nil }, set: { if !$0 { model.rating?.skip() } })) {
            if let rating = model.rating {
                OnboardingRatingSheet(model: rating)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.state.phase {
        case .plan(.welcome): WelcomeScreen(model: model)
        case .plan(.getDone): GoalScreen(model: model)
        case .plan(.questions): QuestionsScreen(model: model)
        case .plan(.projection): ProjectionScreen(model: model)
        case .plan(.attribution): AttributionScreen(model: model)
        case .plan(.screenTimePermission): PermissionScreen(model: model)
        case .plan: EmptyView()
        case .paywall: PaywallWait(model: model)
        case .howItWorks: HowItWorksScreen(model: model)
        case .firstItem: FirstItemScreen(model: model)
        case .firstLockCheck: LockCheckScreen(model: model)
        case .sleep: SleepStepScreen(model: model)
        case .uninstallLock: UninstallStepScreen(model: model)
        case .notifications: NotificationsScreen(model: model)
        case .widget: WidgetScreen(model: model)
        case .done:
            ProgressView()
                .tint(Palette.accent)
        }
    }
}
