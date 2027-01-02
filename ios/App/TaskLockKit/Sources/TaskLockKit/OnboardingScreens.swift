import SwiftUI

public enum OnboardingText {
    static let continueLabel = String(localized: "onboarding.continue", defaultValue: "Continue")
    static let skip = String(localized: "onboarding.skip", defaultValue: "Skip")
    static let notNow = String(localized: "onboarding.not_now", defaultValue: "Not now")
    static let back = String(localized: "onboarding.back", defaultValue: "Back")

    enum Welcome {
        static var title: String { [firstLine, secondLine].joined(separator: "\n") }
        private static let firstLine = String(localized: "onboarding.welcome.title.first", defaultValue: "Finish first.")
        private static let secondLine = String(localized: "onboarding.welcome.title.second", defaultValue: "Scroll later.")
        static let body = String(localized: "onboarding.welcome.body", defaultValue: "Your apps stay locked until your tasks are done.")
        static let start = String(localized: "onboarding.welcome.start", defaultValue: "Get started")
    }

    enum Restore {
        static let action = String(localized: "onboarding.restore.action", defaultValue: "Already have Premium? Restore purchases")
        static let restored = String(localized: "onboarding.restore.restored", defaultValue: "Premium is active again.")
        static let nothing = String(localized: "onboarding.restore.nothing", defaultValue: "No active Premium was found for this Apple Account.")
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
        static let body = String(localized: "onboarding.permission.body", defaultValue: "Apple's Screen Time does the locking, so Apple asks you first.")
        static let allow = String(localized: "onboarding.permission.allow", defaultValue: "Allow access")
        static let withoutBlocking = String(localized: "onboarding.permission.without_blocking", defaultValue: "Continue without blocking")
        static let opening = String(localized: "onboarding.permission.opening", defaultValue: "Opening Screen Time…")
        static let slow = String(localized: "onboarding.permission.slow", defaultValue: "iOS is getting Apple's window ready. It can take up to half a minute.")
        static let long = String(localized: "onboarding.permission.long", defaultValue: "Still working. Apple's window opens by itself, so keep the app open.")
        static let waiting = String(localized: "onboarding.permission.waiting", defaultValue: "Waiting for Screen Time…")
        static let answered = String(localized: "onboarding.permission.answered", defaultValue: "Apple's reply can take a moment. Keep the app open.")
        static let retry = String(localized: "onboarding.setup.retry", defaultValue: "Try again")
        static let unanswered = String(localized: "onboarding.permission.unanswered", defaultValue: "Screen Time hasn't answered yet. Try again, or go on without blocking and allow it later on the Blocks tab.")
    }

    enum Privacy {
        static let title = String(localized: "onboarding.privacy.title", defaultValue: "Your privacy comes first")
        static let device = String(localized: "onboarding.privacy.device", defaultValue: "Apple keeps your Screen Time data on your device. It never reaches us.")
        static let unseen = String(localized: "onboarding.privacy.unseen", defaultValue: "We can't see which apps you open or what you do in them.")
        static let revoke = String(localized: "onboarding.privacy.revoke", defaultValue: "You can turn access off any time in Settings.")
        static func needed(_ appName: String) -> String {
            String(localized: "onboarding.privacy.needed", defaultValue: "You can go on without it, but \(appName) can't block apps until you allow it.")
        }
    }

    enum HowItWorks {
        static let title = String(localized: "onboarding.practice.title", defaultValue: "Try it once")
        static let hint = String(localized: "onboarding.practice.hint", defaultValue: "Swipe the task right, or tap it.")
        static let finished = String(localized: "onboarding.practice.finished", defaultValue: "That's how your apps open.")
        static let lockTitle = String(localized: "onboarding.how_it_works.lock_title", defaultValue: "A locking task keeps your apps closed")
        static let lockBody = String(localized: "onboarding.how_it_works.lock_body", defaultValue: "Check it off, and they open again. No timer to wait out.")
        static let strictTitle = String(localized: "onboarding.how_it_works.strict_title", defaultValue: "Strict Mode and an Emergency Pass")
        static let strictBody = String(localized: "onboarding.how_it_works.strict_body", defaultValue: "Strict Mode stops a lock being switched off. An Emergency Pass opens your apps for fifteen minutes, once a day.")
    }

    enum Demo {
        static let locked = String(localized: "onboarding.demo.locked", defaultValue: "Locked")
        static let open = String(localized: "onboarding.demo.open", defaultValue: "Open")
    }

    enum Setup {
        static let title = String(localized: "onboarding.setup.picker_title", defaultValue: "Choose apps to lock")
        static let body = String(localized: "onboarding.setup.picker_body", defaultValue: "Pick the apps that pull you away most. You can change them anytime on the Blocks tab.")
        static let pickerAction = String(localized: "onboarding.setup.picker_action", defaultValue: "Choose apps")
        static let changeApps = String(localized: "onboarding.setup.change_apps", defaultValue: "Change apps")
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
        static let checkingTitle = String(localized: "onboarding.lock_check.checking_title", defaultValue: "Checking the lock")
        static let checkingBody = String(localized: "onboarding.lock_check.checking_body", defaultValue: "This takes a few seconds.")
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

    enum Sleep {
        static let title = String(localized: "onboarding.sleep.title", defaultValue: "Lock them at night too?")
        static let body = String(localized: "onboarding.sleep.body", defaultValue: "The same apps stay locked from bedtime until you wake up, every night. Change it anytime on the Blocks tab.")
        static let bedtime = String(localized: "onboarding.sleep.bedtime", defaultValue: "Bedtime")
        static let wake = String(localized: "onboarding.sleep.wake", defaultValue: "Wake-up")
        static func night(_ hours: String) -> String {
            String(localized: "onboarding.sleep.night", defaultValue: "\(hours) of rest without your phone")
        }
        static let turnOn = String(localized: "onboarding.sleep.turn_on", defaultValue: "Turn on the sleep lock")
    }

    enum CalendarStep {
        static let classTitle = String(localized: "onboarding.calendar.class_title", defaultValue: "Lock them in class too?")
        static let workTitle = String(localized: "onboarding.calendar.work_title", defaultValue: "Lock them in meetings too?")
        static let body = String(localized: "onboarding.calendar.body", defaultValue: "While an event in Apple Calendar runs, the same apps stay locked. Your events are read on this device only and never leave it.")
        static let connect = String(localized: "onboarding.calendar.connect", defaultValue: "Connect my calendar")
        static let connectedTitle = String(localized: "onboarding.calendar.connected_title", defaultValue: "Your calendar is connected")
        static let connectedBody = String(localized: "onboarding.calendar.connected_body", defaultValue: "These are your next locks. You can leave an event out anytime on the Blocks tab.")
        static let emptyBody = String(localized: "onboarding.calendar.empty_body", defaultValue: "Nothing is planned for the next seven days. Events you add later lock your apps too.")
        static let sampleClass = [
            String(localized: "onboarding.calendar.sample_lecture", defaultValue: "Lecture"),
            String(localized: "onboarding.calendar.sample_lab", defaultValue: "Lab"),
        ]
        static let sampleWork = [
            String(localized: "onboarding.calendar.sample_meeting", defaultValue: "Team meeting"),
            String(localized: "onboarding.calendar.sample_call", defaultValue: "Client call"),
        ]
    }

    enum Uninstall {
        static let title = String(localized: "onboarding.uninstall.title", defaultValue: "Make the lock hard to undo")
        static func body(_ appName: String) -> String {
            String(localized: "onboarding.uninstall.body", defaultValue: "While apps are locked, no app can be deleted, \(appName) included. It only applies during a lock, and you can turn it off in Profile once apps are unlocked.")
        }
        static let turnOn = String(localized: "onboarding.uninstall.turn_on", defaultValue: "Prevent uninstalling")
    }

    static let settingFailed = String(localized: "onboarding.setting_failed", defaultValue: "That couldn't be saved. Try again, or skip it for now.")

    enum Notifications {
        static let title = String(localized: "onboarding.notifications.title", defaultValue: "Get a heads up before a timed lock")
        static let body = String(localized: "onboarding.notifications.body", defaultValue: "A reminder shortly before a timed routine locks your apps, and one in the evening if a locking item is still open.")
        static let turnOn = String(localized: "onboarding.notifications.turn_on", defaultValue: "Turn on reminders")
    }

    enum Widget {
        static let title = String(localized: "onboarding.widget.title", defaultValue: "See what's locked from your Home Screen")
        static let lockedTitle = String(localized: "onboarding.closing.locked.title", defaultValue: "Your apps are locked")
        static func lockedBody(_ title: String) -> String {
            String(localized: "onboarding.closing.locked.body", defaultValue: "Check off \"\(title)\" and they open.")
        }
        static let readyTitle = String(localized: "onboarding.closing.ready.title", defaultValue: "You're all set")
        static func listedBody(_ title: String) -> String {
            String(localized: "onboarding.closing.listed.body", defaultValue: "\"\(title)\" is on your list.")
        }
        static let noItemBody = String(localized: "onboarding.closing.no_item.body", defaultValue: "Add a task that locks, and your apps wait until it's done.")
        static let step1 = String(localized: "onboarding.widget.step1", defaultValue: "Press and hold the Home Screen")
        static let step2 = String(localized: "onboarding.widget.step2", defaultValue: "Tap Edit, then Add Widget")
        static func step3(_ appName: String) -> String {
            String(localized: "onboarding.widget.step3", defaultValue: "Choose \(appName)")
        }
        static let done = String(localized: "onboarding.widget.done", defaultValue: "Done")
    }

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

        public static func message(_ result: ScreenTimeAuthResult, appName: String) -> String? {
            switch result.outcome {
            case .granted: return nil
            case .denied: return denied(appName)
            case .unavailable: return failure("unavailable", appName: appName)
            case .failed: return failure(result.code, appName: appName)
            }
        }
    }

    static func duration(minutes: Int) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = minutes >= 60 ? [.hour, .minute] : [.minute]
        formatter.unitsStyle = .short
        return formatter.string(from: TimeInterval(minutes * 60)) ?? "\(minutes) min"
    }
}

private struct StepPresence: Equatable {
    var text = 1.0
    var button = 1.0
    var side = 0.0
}

private struct StepPresenceKey: EnvironmentKey {
    static let defaultValue = StepPresence()
}

private extension EnvironmentValues {
    var stepPresence: StepPresence {
        get { self[StepPresenceKey.self] }
        set { self[StepPresenceKey.self] = newValue }
    }
}

private struct StepContent: ViewModifier {
    @Environment(\.stepPresence) private var presence

    func body(content: Content) -> some View {
        content
            .opacity(presence.text)
            .offset(x: presence.side * (1 - presence.text) * Motion.stepShift)
    }
}

private struct StepSwitch<Step: Equatable, Screen: View>: View {
    let step: Step
    let back: Bool
    let hasButton: (Step) -> Bool
    let screen: (Step) -> Screen
    @State private var shown: Step
    @State private var turn = 0
    @State private var presence = StepPresence()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(step: Step, back: Bool, hasButton: @escaping (Step) -> Bool, @ViewBuilder screen: @escaping (Step) -> Screen) {
        self.step = step
        self.back = back
        self.hasButton = hasButton
        self.screen = screen
        _shown = State(initialValue: step)
    }

    var body: some View {
        screen(shown)
            .environment(\.stepPresence, presence)
            .id(turn)
            .allowsHitTesting(shown == step)
            .task(id: Change(step: step)) { await follow() }
    }

    private struct Change: Equatable {
        let step: Step
    }

    private func follow() async {
        guard shown != step else {
            withAnimation(Motion.stepIn) { presence = StepPresence() }
            return
        }
        guard !reduceMotion else {
            shown = step
            turn += 1
            presence = StepPresence()
            return
        }
        let kept = hasButton(shown) && hasButton(step) ? 1.0 : 0.0
        withAnimation(Motion.stepOut) { presence = StepPresence(text: 0, button: kept) }
        try? await Task.sleep(for: .seconds(Motion.stepOutSeconds))
        guard !Task.isCancelled else { return }
        presence = StepPresence(text: 0, button: kept, side: back ? -1 : 1)
        shown = step
        turn += 1
        try? await Task.sleep(for: .seconds(Motion.frameSeconds))
        guard !Task.isCancelled else { return }
        withAnimation(Motion.stepIn) {
            presence.text = 1
            presence.button = 1
        }
    }
}

struct HousePress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

struct HouseButton: View {
    let title: String
    var disabled = false
    var red = false
    let action: () -> Void
    @Environment(\.stepPresence) private var presence

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundStyle(red ? Palette.houseScreen : Palette.house)
                .background(red ? Palette.lock : Palette.houseScreen, in: Capsule())
                .opacity(disabled ? 0.28 : 1)
                .animation(.easeOut(duration: Motion.quickSeconds), value: disabled)
        }
        .buttonStyle(HousePress())
        .buttonHaptic()
        .disabled(disabled)
        .opacity(presence.button)
    }
}

private struct AccessWaitStatus: View {
    @State private var stage = AccessWait.Stage.opening
    @State private var covered = false

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                ProgressView()
                    .tint(Palette.houseScreen)
                Text(stage == .answered ? OnboardingText.Permission.waiting : OnboardingText.Permission.opening)
                    .font(.headline)
                    .foregroundStyle(Palette.houseScreen)
            }
            Text(note)
                .font(.footnote)
                .foregroundStyle(Palette.houseScreen.opacity(0.7))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(stage == .opening ? 0 : 1)
                .contentTransition(.opacity)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .top)
        .animation(.easeOut(duration: 0.3), value: stage)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stage == .opening ? OnboardingText.Permission.opening : note)
        .task {
            await reach(AccessWait.preparingAfter, from: 0)
            await reach(AccessWait.longAfter, from: AccessWait.preparingAfter)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            covered = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            if covered { show(.answered) }
        }
    }

    private var note: String {
        switch stage {
        case .opening, .preparing: return OnboardingText.Permission.slow
        case .long: return OnboardingText.Permission.long
        case .answered: return OnboardingText.Permission.answered
        }
    }

    private func reach(_ seconds: TimeInterval, from earlier: TimeInterval) async {
        try? await Task.sleep(for: .seconds(seconds - earlier))
        guard !Task.isCancelled else { return }
        show(AccessWait.stage(after: seconds, returned: stage == .answered))
    }

    private func show(_ next: AccessWait.Stage) {
        guard next != stage else { return }
        stage = next
        guard !covered || next == .answered else { return }
        AccessibilityNotification.Announcement(note).post()
    }
}

struct HouseTextButton: View {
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
        .buttonStyle(HousePress())
        .buttonHaptic()
        .disabled(disabled)
        .modifier(StepContent())
    }
}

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
        .buttonStyle(HousePress())
        .buttonHaptic()
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct HouseTitle: View {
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

private struct HouseHeader: View {
    static let height: CGFloat = 59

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
                .buttonStyle(HousePress())
                .buttonHaptic()
                .accessibilityLabel(OnboardingText.back)
                .opacity(model.canGoBack ? 1 : 0)
                .accessibilityHidden(!model.canGoBack)
                .disabled(!model.canGoBack)
                Spacer(minLength: 0)
                HouseLock(size: 30, lit: model.light)
                    .modifier(LightPulse(trigger: model.light))
                Spacer(minLength: 0)
                HouseLeave(model: model)
                    .opacity(model.canLeave ? 1 : 0)
                    .accessibilityHidden(!model.canLeave)
                    .disabled(!model.canLeave)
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
        .frame(height: Self.height, alignment: .top)
        .animation(Motion.adjusted(.easeInOut(duration: Motion.fillSeconds), reduceMotion: reduceMotion), value: model.light)
    }
}

private struct HouseLeave: View {
    let model: OnboardingModel

    var body: some View {
        Button {
            if model.replay { model.leaveReplay() } else { model.skip() }
        } label: {
            Group {
                if model.replay {
                    AppIcon.image("xmark").font(.body.weight(.semibold))
                } else {
                    Text(OnboardingText.skip).font(.body)
                }
            }
            .foregroundStyle(Palette.houseScreen.opacity(0.6))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(HousePress())
        .buttonHaptic()
        .accessibilityLabel(model.replay ? DeviceText.dismiss : OnboardingText.skip)
    }
}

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

private struct HouseScreen<Content: View, Footer: View>: View {
    let model: OnboardingModel
    var showsHeader = true
    var fills = false
    var reveals: Int?
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            if showsHeader {
                Color.clear.frame(height: HouseHeader.height)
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
                            .modifier(StepContent())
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

private struct PromptPreview: View {
    var waiting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var began: Date?

    private var moving: Bool { waiting && !reduceMotion }

    var body: some View {
        TimelineView(.animation(paused: !moving)) { context in
            drawing(at: moving ? began.map { context.date.timeIntervalSince($0) } ?? 0 : 0)
        }
        .onChange(of: waiting, initial: true) { _, now in began = now ? .now : nil }
        .accessibilityHidden(true)
    }

    private func drawing(at seconds: TimeInterval) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                AppIcon.image("hourglass")
                    .font(.title)
                    .foregroundStyle(Palette.accent)
                    .rotationEffect(.degrees(AccessWait.turn(at: seconds)))
                line(1, width: 150, height: 10, rest: 0.35, at: seconds)
                line(2, width: 190, height: 8, rest: 0.2, at: seconds)
                line(3, width: 120, height: 8, rest: 0.2, at: seconds)
            }
            .padding(.vertical, 20)
            Rectangle().fill(Palette.houseScreen.opacity(0.12)).frame(height: 1)
            HStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 3).fill(Palette.accent).frame(width: 60, height: 10)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .bottom) {
                        AppIcon.image("arrow.up")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Palette.accent)
                            .offset(y: 50 - 6 * AccessWait.glow(at: seconds, part: 4))
                    }
                Rectangle().fill(Palette.houseScreen.opacity(0.12)).frame(width: 1, height: 44)
                RoundedRectangle(cornerRadius: 3).fill(Palette.houseScreen.opacity(0.25)).frame(width: 60, height: 10)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(width: 270)
        .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .frame(maxWidth: .infinity)
        .padding(.bottom, 52)
    }

    private func line(_ part: Int, width: CGFloat, height: CGFloat, rest: Double, at seconds: TimeInterval) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(Palette.houseScreen.opacity(rest + 0.4 * AccessWait.glow(at: seconds, part: part)))
            .frame(width: width, height: height)
    }
}

private struct WelcomeScreen: View {
    let model: OnboardingModel
    @State private var typed = false

    var body: some View {
        HouseScreen(model: model, showsHeader: false, fills: true) {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    HouseLeave(model: model)
                }
                .padding(.trailing, 4)
                Spacer(minLength: 24)
                AppPile(mood: typed ? .started : .locked)
                    .containerRelativeFrame(.vertical) { height, _ in min(320, max(190, height * 0.48)) }
                    .padding(.bottom, 24)
                TypedTitle(text: OnboardingText.Welcome.title) { typed = true }
                Text(OnboardingText.Welcome.body)
                    .font(.body)
                    .foregroundStyle(Palette.houseScreen.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 44)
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

private struct GoalScreen: View {
    let model: OnboardingModel

    var body: some View {
        HouseScreen(model: model) {
            VStack(alignment: .leading, spacing: 12) {
                HouseTitle(title: OnboardingText.Goal.title, detail: OnboardingText.Goal.body, centered: false)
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

private struct QuestionsScreen: View {
    let model: OnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HouseScreen(model: model) {
            StepSwitch(step: model.questionPage, back: model.movesBack, hasButton: { _ in false }) { shown in
                page(shown).modifier(StepContent())
            }
        } footer: {
            EmptyView()
        }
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

    private func pick(_ page: OnboardingModel.QuestionPage, _ choose: () -> Void) {
        choose()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 120 : 320))
            guard model.questionPage == page, model.state.phase == .plan(.questions) else { return }
            model.nextQuestion()
        }
    }
}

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
        .buttonStyle(HousePress())
        .buttonHaptic()
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

private struct ProjectionScreen: View {
    let model: OnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                        .transition(.move(edge: .bottom).combined(with: .opacity).orFadeIn(reduceMotion))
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

private struct AttributionScreen: View {
    let model: OnboardingModel

    var body: some View {
        HouseScreen(model: model) {
            VStack(alignment: .leading, spacing: 12) {
                HouseTitle(title: OnboardingText.Attribution.title(model.appName), centered: false)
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

private struct PermissionScreen: View {
    let model: OnboardingModel

    private var refusal: String? {
        if model.accessUnanswered { return OnboardingText.Permission.unanswered }
        return model.refusedResult.flatMap { OnboardingText.Auth.message($0, appName: model.appName) }
    }

    var body: some View {
        HouseScreen(model: model, fills: true) {
            VStack(alignment: .leading, spacing: 0) {
                HouseTitle(title: OnboardingText.Permission.title, detail: OnboardingText.Permission.body, centered: false)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                PromptPreview(waiting: model.requesting)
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
                } else {
                    PrivacyPoints(waiting: model.requesting)
                        .padding(16)
                        .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 24)
            }
        } footer: {
            VStack(spacing: 8) {
                if refusal != nil, !model.accessRequired {
                    HouseTextButton(title: OnboardingText.Permission.withoutBlocking) { model.next() }
                }
                if model.isMac || model.authorization == .approved {
                    HouseButton(title: OnboardingText.continueLabel) { model.next() }
                } else if model.requesting {
                    AccessWaitStatus()
                } else {
                    HouseButton(title: refusal == nil ? OnboardingText.Permission.allow : OnboardingText.Permission.retry) {
                        Task { await model.requestAccess() }
                    }
                }
            }
        }
    }
}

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

private struct HowItWorksScreen: View {
    let model: OnboardingModel

    private var task: String {
        OnboardingText.FirstItem.idea(model.firstTaskIdeas.first { $0 != .puttingOff } ?? .read)
    }

    var body: some View {
        HouseScreen(model: model) {
            VStack(alignment: .leading, spacing: 16) {
                HouseTitle(title: OnboardingText.HowItWorks.title, detail: OnboardingText.HowItWorks.lockTitle, centered: false)
                HouseCard(title: nil, text: OnboardingText.HowItWorks.lockBody) {
                    LockPractice(
                        task: task,
                        hint: OnboardingText.HowItWorks.hint,
                        finished: OnboardingText.HowItWorks.finished,
                        locked: OnboardingText.Demo.locked,
                        unlocked: OnboardingText.Demo.open
                    )
                    .padding(.bottom, 8)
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
    let title: String?
    let text: String
    @ViewBuilder let top: () -> Top

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            top()
            if let title {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Palette.houseScreen)
                    .fixedSize(horizontal: false, vertical: true)
            }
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

private struct FirstItemScreen: View {
    @Bindable var model: OnboardingModel

    private var refusal: String? {
        if model.accessUnanswered { return OnboardingText.Permission.unanswered }
        return model.refusedResult.flatMap { OnboardingText.Auth.message($0, appName: model.appName) }
    }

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
                if !model.accessRequired {
                    if !model.replay, needsAccess, refusal != nil, model.itemReady {
                        HouseTextButton(title: OnboardingText.FirstItem.addAnyway) { model.saveItem() }
                    }
                    HouseTextButton(title: OnboardingText.notNow, disabled: model.saving) { model.skipItem() }
                }
                if needsAccess, model.requesting {
                    AccessWaitStatus()
                } else {
                    HouseButton(title: primaryTitle, disabled: primaryDisabled, action: primaryAction)
                }
            }
        }
    }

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
            return refusal == nil ? OnboardingText.Permission.allow : OnboardingText.Permission.retry
        }
        if model.replay { return OnboardingText.continueLabel }
        if model.accessRequired, model.selectionCount == 0 { return OnboardingText.Setup.chooseToGoOn }
        return model.canLock ? OnboardingText.FirstItem.save : OnboardingText.FirstItem.addAnyway
    }

    private var primaryDisabled: Bool {
        if model.isMac { return model.replay ? false : !model.itemReady }
        if needsAccess { return false }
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
            PrivacyPoints()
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
}

private struct PrivacyPoints: View {
    var waiting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit: Int?

    private static let points = [
        ("eye.slash", OnboardingText.Privacy.unseen),
        ("iphone", OnboardingText.Privacy.device),
        ("gearshape", OnboardingText.Privacy.revoke),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Self.points.indices, id: \.self) { index in
                point(Self.points[index].0, Self.points[index].1)
                    .opacity(lit == nil || lit == index ? 1 : 0.5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.4), value: lit)
        .task(id: waiting) {
            lit = nil
            guard waiting, !reduceMotion else { return }
            let began = Date.now
            while !Task.isCancelled {
                lit = AccessWait.point(at: Date.now.timeIntervalSince(began), of: Self.points.count)
                try? await Task.sleep(for: .seconds(AccessWait.pointSeconds))
            }
        }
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
        .buttonStyle(HousePress())
        .buttonHaptic()
    }
}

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
                        .transition(.opacity.combined(with: .move(edge: .bottom)).orFadeIn(reduceMotion))
                } else if model.lockVerified {
                    HouseTitle(title: OnboardingText.LockCheck.title, detail: OnboardingText.LockCheck.body)
                } else {
                    HouseTitle(title: OnboardingText.LockCheck.checkingTitle, detail: OnboardingText.LockCheck.checkingBody)
                }
                Spacer(minLength: 40)
            }
            .padding(.horizontal, 8)
            .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.returnedFromTry)
        } footer: {
            HouseButton(title: model.returnedFromTry || !model.lockVerified ? OnboardingText.continueLabel : OnboardingText.LockCheck.button) { model.finishTry() }
        }
        .task { await model.verifyLock() }
    }
}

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
        .onDisappear { model.disappeared() }
    }
}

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

private struct CalendarStepScreen: View {
    let model: OnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let shown = 3

    private var studies: Bool { model.calendarGoal == .study }

    private var detail: String {
        guard model.calendarConnected else { return OnboardingText.CalendarStep.body }
        return model.calendarEvents.isEmpty ? OnboardingText.CalendarStep.emptyBody : OnboardingText.CalendarStep.connectedBody
    }

    private var title: String {
        guard !model.calendarConnected else { return OnboardingText.CalendarStep.connectedTitle }
        return studies ? OnboardingText.CalendarStep.classTitle : OnboardingText.CalendarStep.workTitle
    }

    var body: some View {
        HouseScreen(model: model, fills: true) {
            VStack(spacing: 0) {
                Spacer(minLength: 24)
                Group {
                    if !model.calendarConnected {
                        sample.accessibilityHidden(true)
                    } else if model.calendarEvents.isEmpty {
                        HouseLock(size: 130, lit: 1).accessibilityHidden(true)
                    } else {
                        events
                    }
                }
                .padding(.bottom, 32)
                HouseTitle(title: title, detail: detail)
                Spacer(minLength: 24)
            }
            .padding(.horizontal, 8)
            .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.calendarConnected)
        } footer: {
            VStack(spacing: 8) {
                HouseTextButton(title: OnboardingText.notNow, disabled: model.connectingCalendar) { model.calendarStepDone() }
                    .opacity(model.calendarConnected ? 0 : 1)
                    .accessibilityHidden(model.calendarConnected)
                    .disabled(model.calendarConnected)
                HouseButton(title: model.calendarConnected ? OnboardingText.continueLabel : OnboardingText.CalendarStep.connect, disabled: model.connectingCalendar) {
                    guard !model.calendarConnected else { return model.calendarStepDone() }
                    Task {
                        await model.connectCalendar()
                        if model.calendarConnected { Haptic.success() }
                    }
                }
            }
        }
    }

    private var sample: some View {
        let names = studies ? OnboardingText.CalendarStep.sampleClass : OnboardingText.CalendarStep.sampleWork
        return VStack(spacing: 8) {
            HouseEventRow(title: names[0], detail: Self.hours(9, 11), locked: true)
            HouseEventRow(title: nil, detail: Self.hours(11, 14), locked: false)
            HouseEventRow(title: names[1], detail: Self.hours(14, 15), locked: true)
        }
    }

    private var events: some View {
        let now = Date()
        return VStack(spacing: 8) {
            ForEach(model.calendarEvents.prefix(Self.shown)) { event in
                HouseEventRow(title: EngagementText.name(of: event), detail: EngagementText.when(event, now: now), locked: true)
            }
        }
    }

    private static func hours(_ start: Int, _ end: Int) -> String {
        func clock(_ hour: Int) -> String {
            EngagementText.time(Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date())
        }
        return EngagementText.window(clock(start), clock(end))
    }
}

private struct HouseEventRow: View {
    let title: String?
    let detail: String
    let locked: Bool

    var body: some View {
        HStack(spacing: 12) {
            Capsule()
                .fill(locked ? Palette.accent : Palette.houseScreen.opacity(0.3))
                .frame(width: 4)
                .padding(.vertical, 12)
            VStack(alignment: .leading, spacing: 2) {
                if let title {
                    Text(title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Palette.houseScreen)
                        .lineLimit(1)
                }
                Text(detail)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Palette.houseScreen.opacity(0.68))
            }
            Spacer(minLength: 8)
            Label(locked ? OnboardingText.Demo.locked : OnboardingText.Demo.open, icon: locked ? "lock.fill" : "lock.open.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(locked ? Palette.accent : Palette.done)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: title == nil ? 48 : 64)
        .fixedSize(horizontal: false, vertical: true)
        .background(locked ? Palette.houseRaised : .clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            if !locked { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.houseScreen.opacity(0.14), lineWidth: 1) }
        }
        .accessibilityElement(children: .combine)
    }
}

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

private struct WidgetScreen: View {
    let model: OnboardingModel

    private var steps: [(symbol: String, text: String)] {
        [
            ("hand.tap", OnboardingText.Widget.step1),
            ("square.and.pencil", OnboardingText.Widget.step2),
            ("rectangle.on.rectangle", OnboardingText.Widget.step3(model.appName)),
        ]
    }

    private var closing: (title: String, body: String) {
        switch model.closing {
        case .locked(let title): return (OnboardingText.Widget.lockedTitle, OnboardingText.Widget.lockedBody(title))
        case .listed(let title): return (OnboardingText.Widget.readyTitle, OnboardingText.Widget.listedBody(title))
        case .noItem: return (OnboardingText.Widget.readyTitle, OnboardingText.Widget.noItemBody)
        case .needsSetup(let chooseApps): return (TasksText.nudgeTitle, chooseApps ? TasksText.nudgeChoose : TasksText.nudgeAllow)
        }
    }

    var body: some View {
        HouseScreen(model: model, fills: true) {
            VStack(spacing: 0) {
                Spacer(minLength: 16)
                HouseLock(size: 104, lit: 1)
                    .padding(.bottom, 24)
                HouseTitle(title: closing.title, detail: closing.body)
                Spacer(minLength: 24)
                widgetCard
            }
        } footer: {
            HouseButton(title: OnboardingText.Widget.done) { model.next() }
        }
    }

    private var widgetCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(OnboardingText.Widget.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.houseScreen)
            ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    AppIcon.image(step.symbol)
                        .font(.footnote)
                        .foregroundStyle(Palette.houseScreen.opacity(0.68))
                        .frame(width: 20)
                        .accessibilityHidden(true)
                    Text(step.text)
                        .font(.footnote)
                        .foregroundStyle(Palette.houseScreen.opacity(0.68))
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Palette.houseRaised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

public struct OnboardingScreen: View {
    @Bindable var model: OnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    public init(model: OnboardingModel) {
        self.model = model
    }

    public var body: some View {
        StepSwitch(step: model.shownStep, back: model.movesBack, hasButton: Self.hasButton) { shown in
            content(shown)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) {
            if showsHeader {
                HouseHeader(model: model)
                    .transition(Motion.step(reduceMotion: reduceMotion))
            }
        }
        .allowsHitTesting(model.state.step != nil)
        .background { Palette.house.ignoresSafeArea() }
        .tint(Palette.accent)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onAppear { model.appear() }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.state)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: model.leftToTryTheLock()
            case .active:
                model.becameActive()
                model.returnedFromTheTry()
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

    private var showsHeader: Bool {
        switch model.shownPhase {
        case .plan(.welcome), .paywall, .firstLockCheck, .done: return false
        default: return true
        }
    }

    private static func hasButton(_ step: OnboardingStep?) -> Bool {
        switch step {
        case .questions, .paywall, nil: return false
        default: return true
        }
    }

    @ViewBuilder private func content(_ step: OnboardingStep?) -> some View {
        switch step {
        case .welcome: WelcomeScreen(model: model)
        case .getDone: GoalScreen(model: model)
        case .questions: QuestionsScreen(model: model)
        case .projection: ProjectionScreen(model: model)
        case .attribution: AttributionScreen(model: model)
        case .screenTimePermission: PermissionScreen(model: model)
        case .paywall: PaywallWait(model: model)
        case .howItWorks: HowItWorksScreen(model: model)
        case .appSelection, .firstItem: FirstItemScreen(model: model)
        case .firstLockCheck: LockCheckScreen(model: model)
        case .sleep: SleepStepScreen(model: model)
        case .calendar: CalendarStepScreen(model: model)
        case .uninstallLock: UninstallStepScreen(model: model)
        case .notifications: NotificationsScreen(model: model)
        case .widget: WidgetScreen(model: model)
        case nil:
            ProgressView()
                .tint(Palette.accent)
        }
    }
}
