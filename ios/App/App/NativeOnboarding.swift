import SwiftUI
import UIKit
import TaskLockKit
#if canImport(FamilyControls)
import FamilyControls
#endif

// The native onboarding (roadmap P2-04b3): the screens of
// docs/research/native-onboarding-plan.md, driven by `OnboardingFlow`. The
// opening-structure change (P3-12) made it the category's full flow, in this
// app's own words: see "The full flow" in that plan.
//
// Since P3-08 (Capacitor and React gone) the model carries out its writes
// itself, through the same writers the web layer used, so the keys keep one
// writer and the events keep their props: the first item through
// `OnboardingFlow.planFirstItem` + `TaskRules`/`ItemsBridge`, Try Now through
// `BlockerBridge`, and the end natively as it has been since P3-02b
// (`FirstRunFinish` below, over `FirstRunCompletion` in the kit):
// `onboarding_completed`, `tl_onboarded`, the landing tab or the native
// routine builder (`StarterPresenter`), and the RevenueCat milestones into
// `tl_rc_attributes`. The events the plan's checklist marks "native" are
// sent here, through `Telemetry.shared`, with the props React sent.
//
// `NativeOnboardingPresenter.present` shows it, at launch
// (`FirstRunLaunch`) for a first run and as a replay from settings.

// MARK: - English source copy (keys for P2-07's String Catalog)

enum OnboardingText {
    static var appName: String { AppBrand.displayName }

    static let continueLabel = String(localized: "onboarding.continue", defaultValue: "Continue")
    static let skip = String(localized: "onboarding.skip", defaultValue: "Skip")
    static let notNow = String(localized: "onboarding.not_now", defaultValue: "Not now")
    static let setupLater = String(localized: "onboarding.setup_later", defaultValue: "Set up later")
    static let back = String(localized: "onboarding.back", defaultValue: "Back")
    static func progress(_ step: Int, _ total: Int) -> String {
        String(localized: "onboarding.progress", defaultValue: "Step \(step) of \(total)")
    }
    static let skipQuestion = String(localized: "onboarding.skip_question", defaultValue: "Skip this question")

    enum Welcome {
        static let title = String(localized: "onboarding.welcome.title", defaultValue: "Finish first. Then scroll.")
        static var body: String {
            String(localized: "onboarding.welcome.body", defaultValue: "\(appName) keeps your distracting apps locked until the things you planned are done.")
        }
        static let start = String(localized: "onboarding.welcome.start", defaultValue: "Get started")
    }

    enum Distractions {
        static let title = String(localized: "onboarding.distractions.title", defaultValue: "What tends to distract you?")
        static let body = String(localized: "onboarding.distractions.body", defaultValue: "Pick any that fit. We'll remind you of your choices when you choose apps to block.")
        static func label(_ choice: OnboardingDistraction) -> String {
            switch choice {
            case .social: return String(localized: "onboarding.distractions.social", defaultValue: "Social media")
            case .video: return String(localized: "onboarding.distractions.video", defaultValue: "Videos")
            case .games: return String(localized: "onboarding.distractions.games", defaultValue: "Games")
            case .news: return String(localized: "onboarding.distractions.news", defaultValue: "News")
            case .other: return String(localized: "onboarding.distractions.other", defaultValue: "Something else")
            }
        }
        static let replySocial = String(localized: "onboarding.distractions.reply_social", defaultValue: "Feeds are built to keep you scrolling. A lock that waits for a finished task breaks that loop.")
        static let replyOther = String(localized: "onboarding.distractions.reply_other", defaultValue: "Good to know. You'll pick the exact apps in a moment.")
        static func reply(_ choices: [OnboardingDistraction]) -> String? {
            if choices.isEmpty { return nil }
            return choices.contains(.social) ? replySocial : replyOther
        }
    }

    enum Priority {
        static let title = String(localized: "onboarding.priority.title", defaultValue: "What matters most to you right now?")
        static let body = String(localized: "onboarding.priority.body", defaultValue: "Pick one. It shapes the ideas we suggest.")
        static func label(_ choice: OnboardingPriority) -> String {
            switch choice {
            case .focus: return String(localized: "onboarding.priority.focus", defaultValue: "Getting focused work done")
            case .sleep: return String(localized: "onboarding.priority.sleep", defaultValue: "Sleeping better")
            case .presence: return String(localized: "onboarding.priority.presence", defaultValue: "Being there for people")
            case .calm: return String(localized: "onboarding.priority.calm", defaultValue: "A calmer mind")
            }
        }
        static func reply(_ choice: OnboardingPriority) -> String {
            switch choice {
            case .focus: return String(localized: "onboarding.priority.reply_focus", defaultValue: "Deep work needs a quiet phone. Your locks will guard that time.")
            case .sleep: return String(localized: "onboarding.priority.reply_sleep", defaultValue: "Late scrolling costs sleep. An evening routine that locks your apps can help.")
            case .presence: return String(localized: "onboarding.priority.reply_presence", defaultValue: "The people around you will notice. Fewer taps, more time with them.")
            case .calm: return String(localized: "onboarding.priority.reply_calm", defaultValue: "Less checking, less noise. A calmer day starts with fewer pulls on your attention.")
            }
        }
    }

    enum Restore {
        static let action = String(localized: "onboarding.restore.action", defaultValue: "Already subscribed? Restore purchases")
        static let restored = String(localized: "onboarding.restore.restored", defaultValue: "Your subscription is active again.")
        static let nothing = String(localized: "onboarding.restore.nothing", defaultValue: "No purchase was found for this Apple ID.")
        static let failed = String(localized: "onboarding.restore.failed", defaultValue: "The App Store couldn't be reached. Try again in a moment.")
    }

    enum Attribution {
        static var title: String { String(localized: "onboarding.attribution.title", defaultValue: "Where did you hear about \(appName)?") }
        static let body = String(localized: "onboarding.attribution.body", defaultValue: "It helps us reach more people like you.")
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
        static let reply = String(localized: "onboarding.attribution.reply", defaultValue: "Thanks, that really helps.")
    }

    enum InstallReason {
        static var title: String { String(localized: "onboarding.install_reason.title", defaultValue: "What made you download \(appName)?") }
        static let body = String(localized: "onboarding.install_reason.body", defaultValue: "Pick the one closest to you.")
        static func label(_ choice: OnboardingInstallReason) -> String {
            switch choice {
            case .scrollLess: return String(localized: "onboarding.install_reason.scroll_less", defaultValue: "I scroll more than I'd like")
            case .getThingsDone: return String(localized: "onboarding.install_reason.get_things_done", defaultValue: "I want to get my tasks done")
            case .sleepBetter: return String(localized: "onboarding.install_reason.sleep_better", defaultValue: "I want to sleep better")
            case .beMorePresent: return String(localized: "onboarding.install_reason.be_more_present", defaultValue: "I want to be more present")
            case .other: return String(localized: "onboarding.install_reason.other", defaultValue: "Something else")
            }
        }
        static func reply(_ choice: OnboardingInstallReason) -> String {
            switch choice {
            case .scrollLess: return String(localized: "onboarding.install_reason.reply_scroll_less", defaultValue: "You're not alone, and it's not about willpower. Apps are built to keep you there.")
            case .getThingsDone: return String(localized: "onboarding.install_reason.reply_get_things_done", defaultValue: "Then your tasks become the key: finish one, and your apps open.")
            case .sleepBetter: return String(localized: "onboarding.install_reason.reply_sleep_better", defaultValue: "A phone that locks at bedtime makes that a lot easier. We'll set one up.")
            case .beMorePresent: return String(localized: "onboarding.install_reason.reply_be_more_present", defaultValue: "Fewer taps, more of what's in front of you. A good reason.")
            case .other: return String(localized: "onboarding.install_reason.reply_other", defaultValue: "Whatever brought you here, a few questions will shape your plan.")
            }
        }
    }

    enum GoodNews {
        static let title = String(localized: "onboarding.good_news.title", defaultValue: "The bad news first. Then the good news.")
        static let badLabel = String(localized: "onboarding.good_news.bad_label", defaultValue: "The bad news")
        static func bad(_ duration: String) -> String {
            String(localized: "onboarding.good_news.bad", defaultValue: "At \(duration) a day, your phone takes a large share of every waking day, and it adds up quietly.")
        }
        static let badUnknown = String(localized: "onboarding.good_news.bad_unknown", defaultValue: "Quick checks add up quietly: a few minutes at a time becomes hours every week.")
        static let goodLabel = String(localized: "onboarding.good_news.good_label", defaultValue: "The good news")
        static let good = String(localized: "onboarding.good_news.good", defaultValue: "You don't have to give up your phone. Taking back the first half hour a day is a realistic start, and a lock that opens after a task makes it automatic.")
    }

    enum Facts {
        static let title = String(localized: "onboarding.facts.title", defaultValue: "Your time, in numbers")
        static let body = String(localized: "onboarding.facts.body", defaultValue: "Worked out from your own estimate.")
        static func week(_ hours: String) -> String { String(localized: "onboarding.facts.week", defaultValue: "\(hours) hours a week on your phone") }
        static func year(_ days: String) -> String { String(localized: "onboarding.facts.year", defaultValue: "\(days) full days a year") }
        static func decade(_ months: String) -> String { String(localized: "onboarding.facts.decade", defaultValue: "\(months) months over the next ten years") }
        static let unknown = String(localized: "onboarding.facts.unknown", defaultValue: "Without an estimate there are no numbers to show. You can go back and add one, or carry on.")
        static let lockLine = String(localized: "onboarding.facts.lock_line", defaultValue: "A lock that waits for a finished task turns that time into done things.")
    }

    enum Commitment {
        static let title = String(localized: "onboarding.commitment.title", defaultValue: "How ready are you for a change?")
        static let body = String(localized: "onboarding.commitment.body", defaultValue: "There's no wrong answer.")
        static func label(_ choice: OnboardingCommitment) -> String {
            switch choice {
            case .tryingIt: return String(localized: "onboarding.commitment.trying_it", defaultValue: "Just trying it out")
            case .ready: return String(localized: "onboarding.commitment.ready", defaultValue: "Ready for a change")
            case .allIn: return String(localized: "onboarding.commitment.all_in", defaultValue: "All in")
            }
        }
        static func reply(_ choice: OnboardingCommitment) -> String {
            switch choice {
            case .tryingIt: return String(localized: "onboarding.commitment.reply_trying_it", defaultValue: "Start small: one task, one lock, and see how it feels.")
            case .ready: return String(localized: "onboarding.commitment.reply_ready", defaultValue: "Good. Your first lock is only a few steps away.")
            case .allIn: return String(localized: "onboarding.commitment.reply_all_in", defaultValue: "Love it. Strict Mode in the Blocker tab makes your locks hard to undo.")
            }
        }
    }

    enum HowItWorks {
        static var title: String { String(localized: "onboarding.how_it_works.title", defaultValue: "How \(appName) works") }
        static let taskTitle = String(localized: "onboarding.how_it_works.task_title", defaultValue: "Add what you need to do")
        static let taskBody = String(localized: "onboarding.how_it_works.task_body", defaultValue: "A to-do for today, or a routine that comes back on the days you pick.")
        static let appsTitle = String(localized: "onboarding.how_it_works.apps_title", defaultValue: "Choose the apps that pull you in")
        static let appsBody = String(localized: "onboarding.how_it_works.apps_body", defaultValue: "While a locking task is open, they stay locked.")
        static let doneTitle = String(localized: "onboarding.how_it_works.done_title", defaultValue: "Finish it, and they open")
        static let doneBody = String(localized: "onboarding.how_it_works.done_body", defaultValue: "Tick the task off and your apps unlock by themselves. No timers to argue with.")
        static func page(_ step: Int, _ total: Int) -> String {
            String(localized: "onboarding.how_it_works.page", defaultValue: "\(step) of \(total)")
        }
    }

    enum ScreenTimeIntro {
        static let title = String(localized: "onboarding.screen_time_intro.title", defaultValue: "Next: Screen Time access")
        static var body: String { String(localized: "onboarding.screen_time_intro.body", defaultValue: "\(appName) locks apps through Apple's Screen Time. Here's what that means for you.") }
        static let prompt = String(localized: "onboarding.screen_time_intro.prompt", defaultValue: "Apple asks you to allow it on the next screen.")
        static let privacy = String(localized: "onboarding.screen_time_intro.privacy", defaultValue: "We never see which apps you use or what you do in them.")
        static let control = String(localized: "onboarding.screen_time_intro.control", defaultValue: "You can turn it off at any time in Settings.")
    }

    enum BlockWizard {
        static let title = String(localized: "onboarding.block_wizard.title", defaultValue: "Lock apps on a schedule too")
        static let body = String(localized: "onboarding.block_wizard.body", defaultValue: "A schedule locks your chosen apps at set times, tasks or not. Pick one to start with.")
        static func label(_ preset: NativeOnboardingModel.BlockPreset) -> String {
            switch preset {
            case .morning: return String(localized: "onboarding.block_wizard.morning", defaultValue: "Focused mornings")
            case .workday: return String(localized: "onboarding.block_wizard.workday", defaultValue: "Work or school hours")
            case .evening: return String(localized: "onboarding.block_wizard.evening", defaultValue: "Quiet evenings")
            case .custom: return String(localized: "onboarding.block_wizard.custom", defaultValue: "My own times")
            }
        }
        static let weekdays = String(localized: "onboarding.block_wizard.weekdays", defaultValue: "Weekdays")
        static let everyDay = String(localized: "onboarding.block_wizard.every_day", defaultValue: "Every day")
        static func detail(_ days: String, _ start: String, _ end: String) -> String {
            String(localized: "onboarding.block_wizard.detail", defaultValue: "\(days), \(start) to \(end)")
        }
        static let starts = String(localized: "onboarding.block_wizard.starts", defaultValue: "Starts")
        static let ends = String(localized: "onboarding.block_wizard.ends", defaultValue: "Ends")
        static let save = String(localized: "onboarding.block_wizard.save", defaultValue: "Add this schedule")
        static let failed = String(localized: "onboarding.block_wizard.failed", defaultValue: "The schedule couldn't be saved. You can add one later in the Blocker tab.")
    }

    enum Sleep {
        static let title = String(localized: "onboarding.sleep.title", defaultValue: "Lock apps while you sleep")
        static let body = String(localized: "onboarding.sleep.body", defaultValue: "Pick when you go to bed and when you get up. Your chosen apps stay locked in between.")
        static let bedtime = String(localized: "onboarding.sleep.bedtime", defaultValue: "Bedtime")
        static let wake = String(localized: "onboarding.sleep.wake", defaultValue: "Wake-up")
        static func summary(_ duration: String) -> String {
            String(localized: "onboarding.sleep.summary", defaultValue: "That's \(duration) without your apps every night.")
        }
        static let label = String(localized: "onboarding.sleep.label", defaultValue: "Sleep")
        static let save = String(localized: "onboarding.sleep.save", defaultValue: "Lock apps at night")
    }

    enum Streaks {
        static let title = String(localized: "onboarding.streaks.title", defaultValue: "Build a streak")
        static let body = String(localized: "onboarding.streaks.body", defaultValue: "Finish your routines each day and your streak grows.")
        static let daily = String(localized: "onboarding.streaks.daily", defaultValue: "One day at a time: finish today's routines.")
        static let freeze = String(localized: "onboarding.streaks.freeze", defaultValue: "A freeze keeps your streak on a day off.")
        static let reminder = String(localized: "onboarding.streaks.reminder", defaultValue: "A note in the evening when your streak is at risk.")
    }

    enum Milestone {
        static let title = String(localized: "onboarding.milestone.title", defaultValue: "Your first milestone")
        static let badge = String(localized: "onboarding.milestone.badge", defaultValue: "Day one")
        static var body: String { String(localized: "onboarding.milestone.body", defaultValue: "You've set up \(appName). Every streak starts here.") }
        static let next = String(localized: "onboarding.milestone.next", defaultValue: "Next up: 3 days, 7 days and 30 days.")
        static let reveal = String(localized: "onboarding.milestone.reveal", defaultValue: "Reveal")
    }

    enum Widget {
        static let title = String(localized: "onboarding.widget.title", defaultValue: "Add the widget")
        static let body = String(localized: "onboarding.widget.body", defaultValue: "See what's left before your apps open, right on your Home Screen.")
        static let hold = String(localized: "onboarding.widget.hold", defaultValue: "Touch and hold an empty spot on your Home Screen.")
        static let edit = String(localized: "onboarding.widget.edit", defaultValue: "Tap Edit, then Add Widget.")
        static var add: String { String(localized: "onboarding.widget.add", defaultValue: "Search for \(appName) and tap Add Widget.") }
        static let done = String(localized: "onboarding.widget.done", defaultValue: "Got it")
    }

    enum Age {
        static let title = String(localized: "onboarding.age.title", defaultValue: "How old are you?")
        static let body = String(localized: "onboarding.age.body", defaultValue: "Only used to work out your numbers. It stays on this phone.")
        static func label(_ choice: OnboardingAge) -> String {
            switch choice {
            case .under18: return String(localized: "onboarding.age.under_18", defaultValue: "Under 18")
            case .from18To24: return String(localized: "onboarding.age.18_24", defaultValue: "18 to 24")
            case .from25To34: return String(localized: "onboarding.age.25_34", defaultValue: "25 to 34")
            case .from35To44: return String(localized: "onboarding.age.35_44", defaultValue: "35 to 44")
            case .from45To54: return String(localized: "onboarding.age.45_54", defaultValue: "45 to 54")
            case .over55: return String(localized: "onboarding.age.55_plus", defaultValue: "55 or older")
            }
        }
        static let reply = String(localized: "onboarding.age.reply", defaultValue: "Thanks. Next, how much time your phone takes.")
    }

    enum Identity {
        static let title = String(localized: "onboarding.identity.title", defaultValue: "Which describes you best?")
        static let body = String(localized: "onboarding.identity.body", defaultValue: "This helps us suggest a first task.")
        static func label(_ choice: OnboardingIdentity) -> String {
            switch choice {
            case .student: return String(localized: "onboarding.identity.student", defaultValue: "Student")
            case .working: return String(localized: "onboarding.identity.working", defaultValue: "Working")
            case .creative: return String(localized: "onboarding.identity.creative", defaultValue: "Creative")
            case .caregiver: return String(localized: "onboarding.identity.caregiver", defaultValue: "Parent or caregiver")
            case .other: return String(localized: "onboarding.identity.other", defaultValue: "Something else")
            }
        }
        static func reply(_ choice: OnboardingIdentity) -> String {
            switch choice {
            case .student: return String(localized: "onboarding.identity.reply_student", defaultValue: "Homework first, scrolling after. That's exactly what locks are for.")
            case .working: return String(localized: "onboarding.identity.reply_working", defaultValue: "Finishing the important task before the feed is a habit that pays off.")
            case .creative: return String(localized: "onboarding.identity.reply_creative", defaultValue: "Time to make things is worth protecting. Your apps can wait.")
            case .caregiver: return String(localized: "onboarding.identity.reply_caregiver", defaultValue: "Your time is in demand. Locks help keep some of it yours.")
            case .other: return String(localized: "onboarding.identity.reply_other", defaultValue: "Whatever your days look like, the rule is the same: finish first, then open.")
            }
        }
    }

    enum Estimate {
        static let title = String(localized: "onboarding.estimate.title", defaultValue: "How much time do you spend on your phone each day?")
        static let body = String(localized: "onboarding.estimate.body", defaultValue: "A rough guess is fine. Use hours and minutes.")
        static let hours = String(localized: "onboarding.estimate.hours", defaultValue: "Hours")
        static let minutes = String(localized: "onboarding.estimate.minutes", defaultValue: "Minutes")
        static let unknown = String(localized: "onboarding.estimate.unknown", defaultValue: "I'm not sure")
        static let invalid = String(localized: "onboarding.estimate.invalid", defaultValue: "Enter a time between zero and 24 hours.")
        static let replyLow = String(localized: "onboarding.estimate.reply_low", defaultValue: "That's already moderate. A few well placed locks will keep it that way.")
        static let replyMid = String(localized: "onboarding.estimate.reply_mid", defaultValue: "That's a typical day for many people. Small locks add up fast.")
        static let replyHigh = String(localized: "onboarding.estimate.reply_high", defaultValue: "That's a big part of your day. Let's take some of it back, one finished task at a time.")
        /// The reply to a guess in minutes: under two hours, under four, or more.
        static func reply(minutes: Int) -> String {
            minutes < 120 ? replyLow : minutes < 240 ? replyMid : replyHigh
        }
    }

    enum Goal {
        static let title = String(localized: "onboarding.goal.title", defaultValue: "What would you like to make time for?")
        static let body = String(localized: "onboarding.goal.body", defaultValue: "We'll use this to suggest how to start.")
        static let none = String(localized: "onboarding.goal.none", defaultValue: "Decide later")
        static func label(_ goal: OnboardingGoal) -> String {
            switch goal {
            case .finishTask: return String(localized: "onboarding.goal.finish_task", defaultValue: "Finish a specific task")
            case .buildRoutine: return String(localized: "onboarding.goal.build_routine", defaultValue: "Build a daily routine")
            case .makeFocusTime: return String(localized: "onboarding.goal.make_focus_time", defaultValue: "Make time to focus")
            }
        }
        static func reply(_ goal: OnboardingGoal) -> String {
            switch goal {
            case .finishTask: return String(localized: "onboarding.goal.reply_finish_task", defaultValue: "One finished task is the quickest way to feel the difference.")
            case .buildRoutine: return String(localized: "onboarding.goal.reply_build_routine", defaultValue: "Routines stick when there's a reason to do them. Your apps will be that reason.")
            case .makeFocusTime: return String(localized: "onboarding.goal.reply_make_focus_time", defaultValue: "Focus time works best when the phone can't interrupt it.")
            }
        }
    }

    enum Building {
        static let title = String(localized: "onboarding.building.title", defaultValue: "Putting your plan together")
        static let lock = String(localized: "onboarding.building.lock", defaultValue: "Preparing your first lock")
    }

    enum Projection {
        static let title = String(localized: "onboarding.projection.title", defaultValue: "Make time for what matters")
        static let assumption = String(localized: "onboarding.projection.assumption", defaultValue: "This estimate assumes you redirect one tenth of your guessed daily screen time, up to 30 minutes a day.")
        static func week(_ duration: String) -> String {
            String(localized: "onboarding.projection.week", defaultValue: "You could reclaim about \(duration) a week.")
        }
        static let zero = String(localized: "onboarding.projection.zero", defaultValue: "Your estimate is too low for a useful time projection.")
        static let unknown = String(localized: "onboarding.projection.unknown", defaultValue: "You can make a plan without a screen time estimate.")
        static let daysUnit = String(localized: "onboarding.projection.days_unit", defaultValue: "days a year")
        static let yearsUnit = String(localized: "onboarding.projection.years_unit", defaultValue: "years")
        static let ofLife = String(localized: "onboarding.projection.of_life", defaultValue: "of the rest of your life on your phone at this pace, counting to 80, from your own estimate.")
        static func lifeBack(_ duration: String, _ years: String) -> String {
            String(localized: "onboarding.projection.life_back", defaultValue: "Taking back \(duration) a day gives you about \(years) years of that life back.")
        }
        static let onPhone = String(localized: "onboarding.projection.on_phone", defaultValue: "on your phone at this pace, from your own estimate.")
        static func yearBack(_ duration: String, _ count: Int) -> String {
            String(localized: "onboarding.projection.year_back", defaultValue: "Taking back \(duration) a day adds up to about \(count) days a year.")
        }
    }

    enum Plan {
        static let title = String(localized: "onboarding.plan.title", defaultValue: "Your first blocking plan")
        static func distractions(_ categories: String) -> String {
            String(localized: "onboarding.plan.distractions", defaultValue: "Apps to consider: \(categories)")
        }
        static func estimate(_ duration: String) -> String {
            String(localized: "onboarding.plan.estimate", defaultValue: "Your daily screen time estimate: \(duration)")
        }
        static func goal(_ goal: String) -> String {
            String(localized: "onboarding.plan.goal", defaultValue: "Your goal: \(goal)")
        }
        static func priority(_ label: String) -> String {
            String(localized: "onboarding.plan.priority", defaultValue: "What matters most: \(label)")
        }
        static let task = String(localized: "onboarding.plan.task", defaultValue: "Start with one task you want to finish today.")
        static let routine = String(localized: "onboarding.plan.routine", defaultValue: "Start with one daily routine.")
        static let focus = String(localized: "onboarding.plan.focus", defaultValue: "Start with a task that will give you time to focus.")
        static let previewTitle = String(localized: "onboarding.plan.preview_title", defaultValue: "What you'll see when an app is blocked")
        static let previewBody = String(localized: "onboarding.plan.preview_body", defaultValue: "Finish your locking item to open the apps you chose.")
        static let start = String(localized: "onboarding.plan.start", defaultValue: "Set up blocking")
    }

    enum Setup {
        static let title = String(localized: "onboarding.setup.title", defaultValue: "Turn on app blocking")
        static var body: String {
            String(localized: "onboarding.setup.body", defaultValue: "\(appName) uses Apple Screen Time to block apps system-wide. Apple will ask you to allow access.")
        }
        static var privacy: String {
            String(localized: "onboarding.setup.privacy", defaultValue: "\(appName) never sees which apps you use, or for how long.")
        }
        static let control = String(localized: "onboarding.setup.control", defaultValue: "You pick exactly which apps get locked.")
        static let localData = String(localized: "onboarding.setup.local_data", defaultValue: "Your tasks and routines stay on this iPhone.")
        static let access = String(localized: "onboarding.setup.access", defaultValue: "Allow Screen Time access")
        static let retry = String(localized: "onboarding.setup.retry", defaultValue: "Try again")
        static let pickerTitle = String(localized: "onboarding.setup.picker_title", defaultValue: "Choose apps to lock")
        static let pickerBody = String(localized: "onboarding.setup.picker_body", defaultValue: "Pick the apps that pull you away most. You can change them anytime on the Blocker tab.")
        static let pickerAction = String(localized: "onboarding.setup.picker_action", defaultValue: "Choose apps")
        static let changeApps = String(localized: "onboarding.setup.change_apps", defaultValue: "Change apps")
        static func selected(_ count: Int) -> String {
            String(localized: "onboarding.setup.selected", defaultValue: "Selected apps and categories: \(count)")
        }
    }

    enum Notifications {
        static let title = String(localized: "onboarding.notifications.title", defaultValue: "Get a heads up before a lock")
        static let body = String(localized: "onboarding.notifications.body", defaultValue: "A reminder when a timed routine starts, so a lock never catches you off guard.")
        static let routines = String(localized: "onboarding.notifications.routines", defaultValue: "Only about your own tasks and routines")
        static let settings = String(localized: "onboarding.notifications.settings", defaultValue: "Turn them off anytime in Settings")
        static let turnOn = String(localized: "onboarding.notifications.turn_on", defaultValue: "Turn on reminders")
    }

    enum FirstItem {
        static let title = String(localized: "onboarding.first_item.title", defaultValue: "What will you finish first?")
        static let body = String(localized: "onboarding.first_item.body", defaultValue: "Your chosen apps stay locked until this is done when blocking is set up.")
        static let deferred = String(localized: "onboarding.first_item.deferred", defaultValue: "You can finish setting up app blocking later from the Blocker tab.")
        static let placeholder = String(localized: "onboarding.first_item.placeholder", defaultValue: "Something you want done")
        static let ideas = String(localized: "onboarding.first_item.ideas", defaultValue: "Ideas")
        static let when = String(localized: "onboarding.first_item.when", defaultValue: "When")
        static let today = String(localized: "onboarding.first_item.today", defaultValue: "Today")
        static let daily = String(localized: "onboarding.first_item.daily", defaultValue: "Every day")
        static let startsAt = String(localized: "onboarding.first_item.starts_at", defaultValue: "Locks from")
        static let save = String(localized: "onboarding.first_item.save", defaultValue: "Lock until it’s done")
        static let failed = String(localized: "onboarding.first_item.failed", defaultValue: "That couldn't be saved. Please try again.")
    }

    enum TryNow {
        static let title = String(localized: "onboarding.try_now.title", defaultValue: "Try a lock now")
        static let body = String(localized: "onboarding.try_now.body", defaultValue: "Lock your chosen apps for a short while, then try opening one to see what happens. It ends on its own.")
        static let duration = String(localized: "onboarding.try_now.duration", defaultValue: "Lock length")
        static func start(_ duration: String) -> String {
            String(localized: "onboarding.try_now.start", defaultValue: "Lock for \(duration)")
        }
        static let locked = String(localized: "onboarding.try_now.locked", defaultValue: "Your apps are locked")
        static let lockedUntilDone = String(localized: "onboarding.try_now.locked_until_done", defaultValue: "Open one of them to see the block screen. They open again when your locking item is done.")
        static let running = String(localized: "onboarding.try_now.running", defaultValue: "Open one of them to see the block screen. This lock ends on its own.")
        static let remaining = String(localized: "onboarding.try_now.remaining", defaultValue: "Time left")
        static let endEarly = String(localized: "onboarding.try_now.end_early", defaultValue: "End lock early")
        static let endedTitle = String(localized: "onboarding.try_now.ended_title", defaultValue: "Lock ended")
        static let endedBody = String(localized: "onboarding.try_now.ended_body", defaultValue: "Your apps are open again. Next time they lock until your first item is done.")
        static let failed = String(localized: "onboarding.try_now.failed", defaultValue: "The lock couldn't start. You can start one anytime from Focus Session on the Blocker tab.")
    }

    /// The Screen Time authorization messages, localized: the same keys and
    /// translations the web layer used (src/lib/screenTimeAuth.ts, until
    /// P3-08), chosen as `ScreenTimeAuthClassifier` chooses its English text
    /// (P2-07).
    enum Auth {
        static var denied: String {
            String(localized: "screen.time.access.wasn.t.allowed.so", defaultValue: "Screen Time access wasn't allowed, so \(appName) can't block apps yet. Tap “Try again” to allow it. If no prompt appears, check Settings › Screen Time.")
        }

        static func failure(_ code: String?) -> String {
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
        static func message(_ result: ScreenTimeAuthResult) -> String? {
            switch result.outcome {
            case .granted: return nil
            case .denied: return denied
            case .unavailable: return failure("unavailable")
            case .failed: return failure(result.code)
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

/// P1-14's suggestions (`FIRST_ITEM_SUGGESTIONS` in src/lib/firstSession.ts).
struct FirstItemIdea: Identifiable {
    let id: String
    let title: String
    let daily: Bool
    /// "HH:mm", for a daily.
    let time: String?

    static let all: [FirstItemIdea] = [
        FirstItemIdea(id: "homework", title: String(localized: "onboarding.first_item.homework", defaultValue: "Finish my homework"), daily: false, time: nil),
        FirstItemIdea(id: "project", title: String(localized: "onboarding.first_item.project", defaultValue: "Work on my project for an hour"), daily: false, time: nil),
        FirstItemIdea(id: "kitchen", title: String(localized: "onboarding.first_item.kitchen", defaultValue: "Clean up the kitchen"), daily: false, time: nil),
        FirstItemIdea(id: "routine", title: String(localized: "onboarding.first_item.routine", defaultValue: "Morning routine"), daily: true, time: "07:30"),
        FirstItemIdea(id: "wind_down", title: String(localized: "onboarding.first_item.wind_down", defaultValue: "Get ready for bed"), daily: true, time: "22:00"),
        FirstItemIdea(id: "call", title: String(localized: "onboarding.first_item.call", defaultValue: "Call someone I care about"), daily: false, time: nil),
    ]

    /// The ideas for these answers, the most fitting first (`OnboardingFlow.orderIdeas`).
    static func ordered(priority: OnboardingPriority?, identity: OnboardingIdentity?) -> [FirstItemIdea] {
        OnboardingFlow.orderIdeas(all.map(\.id), priority: priority, identity: identity).compactMap { id in all.first { $0.id == id } }
    }
}

// MARK: - Model

@MainActor
final class NativeOnboardingModel: ObservableObject {
    @Published private(set) var state: OnboardingState
    @Published var distractions: [OnboardingDistraction] = []
    @Published var estimateHours = 2
    @Published var estimateMinutes = 0
    @Published var estimateAnswered = false
    @Published var estimateUnknown = false
    @Published var goal: OnboardingGoal?
    @Published var priority: OnboardingPriority?
    @Published var identity: OnboardingIdentity?
    @Published var age: OnboardingAge?
    @Published var attribution: OnboardingAttribution?
    @Published var installReason: OnboardingInstallReason?
    @Published var commitment: OnboardingCommitment?
    @Published var blockPreset: BlockPreset?
    @Published var blockStart = NativeOnboardingModel.time(from: "09:00")
    @Published var blockEnd = NativeOnboardingModel.time(from: "12:00")
    @Published var blockEveryDay = false
    @Published var bedtime = NativeOnboardingModel.time(from: "23:00")
    @Published var wakeTime = NativeOnboardingModel.time(from: "07:00")
    @Published private(set) var blockSaveFailed = false
    @Published private(set) var restoring = false
    @Published private(set) var restoreNote: String?
    @Published private(set) var askingReminders = false
    @Published private(set) var authorization: ScreenTimeAuthorization = .notDetermined
    @Published private(set) var selectionCount = 0
    @Published private(set) var requesting = false
    @Published var itemTitle = ""
    @Published var itemDaily = false
    @Published var itemTime = NativeOnboardingModel.time(from: "09:00")
    @Published private(set) var itemFromSuggestion = false
    @Published private(set) var saving = false
    @Published private(set) var saveFailed = false
    @Published var tryMinutes = 30
    @Published private(set) var tryStarting = false
    @Published private(set) var tryFailed = false
    @Published private(set) var tryRunningUntil: Date?
    @Published private(set) var tryEndedEarly = false

    let mode: OnboardingMode
    weak var presenter: UIViewController?
    /// Takes the cover down, then runs `then` (on the main thread) once it is gone.
    var onClose: (_ then: @escaping () -> Void) -> Void = { $0() }

    private let telemetry: Telemetry
    private var firstItem: FirstRunRecord.FirstItem = .none
    private var firstItemKind: FirstRunRecord.ItemKind?
    private var tryOutcome: TryNowOutcome?
    private var started = false
    private var finished = false
    private var attributionSent = false

    init(mode: OnboardingMode, telemetry: Telemetry = .shared) {
        self.mode = mode
        self.telemetry = telemetry
        self.state = OnboardingFlow.start(mode)
    }

    private var replay: Bool { mode == .replay }

    // MARK: Answers

    var estimateValid: Bool { estimateHours * 60 + estimateMinutes <= 24 * 60 }

    var answers: OnboardingAnswers {
        let estimate: Double? = estimateAnswered && !estimateUnknown && estimateValid
            ? Double(estimateHours * 60 + estimateMinutes) : nil
        return OnboardingAnswers(distractions: distractions, estimatedDailyMinutes: estimate, goal: goal, priority: priority, identity: identity, age: age, attribution: attribution, installReason: installReason, commitment: commitment)
    }

    /// The minutes the estimate step shows a reply for: once a value was set, never for "I'm not sure".
    var estimateReplyMinutes: Int? {
        estimateAnswered && !estimateUnknown && estimateValid ? estimateHours * 60 + estimateMinutes : nil
    }

    var ideas: [FirstItemIdea] { FirstItemIdea.ordered(priority: priority, identity: identity) }

    /// What the building beat plays back: the answers given, then the first lock.
    var buildingRows: [String] {
        let plan = self.plan
        var rows: [String] = []
        if !plan.pickerHints.isEmpty {
            rows.append(OnboardingText.Plan.distractions(ListFormatter.localizedString(byJoining: plan.pickerHints.map(OnboardingText.Distractions.label))))
        }
        if let priority = plan.priority { rows.append(OnboardingText.Plan.priority(OnboardingText.Priority.label(priority))) }
        if let estimate = plan.estimatedDailyMinutes { rows.append(OnboardingText.Plan.estimate(OnboardingText.duration(minutes: Int(estimate)))) }
        if let goal = plan.goal { rows.append(OnboardingText.Plan.goal(OnboardingText.Goal.label(goal))) }
        rows.append(OnboardingText.Building.lock)
        return rows
    }

    var plan: PersonalPlan { OnboardingFlow.personalPlan(answers) }

    func toggle(_ choice: OnboardingDistraction) {
        if let index = distractions.firstIndex(of: choice) { distractions.remove(at: index) } else { distractions.append(choice) }
    }

    // MARK: Moving through the steps

    func appear() {
        guard !started else { return }
        started = true
        refreshStatus()
        if !replay { telemetry.track(.onboardingStarted) }
        reportStep()
    }

    // `@_optimize(none)`: Swift 6.3.3 (Xcode 26.6) crashes in the optimizer's
    // CopyPropagation pass on this function in Release builds ("Found ownership
    // error", a borrow of `OnboardingState` used by the `switch_enum` on
    // `phase`), which made the TestFlight archive fail. Debug builds were fine.
    // The function runs once per onboarding step, so skipping optimization
    // costs nothing measurable. Remove once a toolchain fixes the bug; CI's
    // Release build will show whether it still crashes.
    @_optimize(none)
    private func apply(_ action: OnboardingAction) {
        let before = state
        var next = OnboardingFlow.advance(state, action)
        guard next != before else { return }
        // Nothing to ask (reminders already on, or turned down in iOS Settings): the reminders step is passed over unseen.
        if case .afterSetup(.notifications, _) = next.phase, !ShellReminders.shared.canAskForReminders {
            next = OnboardingFlow.advance(next, .notificationsDone)
        }
        state = next
        if case .firstItem = next.phase, before.step != .firstItem {
            // A routine goal starts the first item as a daily; both stay editable.
            itemDaily = plan.firstItemKind == .daily
        }
        if next.step != before.step { reportStep() }
        if case .done = next.phase { finish() }
    }

    private func reportStep() {
        guard let step = state.step else { return }
        telemetry.track(.onboardingStepViewed, [
            "step": .number(Double(step.position)),
            "name": .string(step.rawValue),
            "replay": .bool(replay),
        ])
    }

    func next() {
        // The one answer that leaves the device: where the user heard of the app, once, on a first run.
        if state.phase == .plan(.attribution), let attribution, !replay, !attributionSent {
            attributionSent = true
            telemetry.setPersonProperties(["acquisition_channel": attribution.rawValue], once: true)
        }
        apply(.next)
    }
    func back() { apply(.back) }

    /// The building beat is over; only while it is still on screen.
    func buildingDone() {
        guard state.phase == .plan(.building) else { return }
        apply(.next)
    }

    var canGoBack: Bool { OnboardingFlow.advance(state, .back) != state }

    func skip() {
        guard let step = state.step else { return }
        telemetry.track(.onboardingSkipped, ["from": .string(step.rawValue), "replay": .bool(replay)])
        // P1-17's RevenueCat milestone, recorded here since P3-08 (the web layer's `revenueAttributes.setOnce` was): first value wins, and a replay never touches it.
        if !replay { RevenueAttributes.setOnce(["tl_onboarding": "skipped"]) }
        apply(.skip)
    }

    // MARK: Screen Time

    func refreshStatus() {
        #if canImport(FamilyControls)
        authorization = ScreenTimeAuthorization(rawValue: ScreenTimeAccess.authorization) ?? .notDetermined
        selectionCount = ScreenTimeAccess.mainSelectionCount
        #else
        authorization = .unavailable
        selectionCount = 0
        #endif
    }

    var authResult: ScreenTimeAuthResult? {
        if case .setup(let result) = state.phase { return result }
        return nil
    }

    func requestAccess() async {
        #if canImport(FamilyControls)
        guard !requesting else { return }
        requesting = true
        defer { requesting = false }
        telemetry.track(.screenTimeAuthRequested, ["source": "onboarding"])
        var approved = false
        var code: String?
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            approved = true
        } catch {
            code = ScreenTimeAccess.authorizationErrorCode(error)
        }
        refreshStatus()
        // The answer may be new (P3-04b): the schedules waited for a definite
        // one (step 4) and the shields for an approval (step 5). The web
        // layer's status refresh at its mount used to run its effects after
        // this; now the coordinator is told.
        ShieldCoordinator.shared.authorizationAnswered()
        let result = ScreenTimeAuthClassifier.classify(approved: approved, errorCode: code, statusAfter: authorization, appName: OnboardingText.appName)
        switch result.outcome {
        case .granted:
            telemetry.track(.screenTimeAuthGranted, ["source": "onboarding"])
        case .denied:
            telemetry.track(.screenTimeAuthDenied, ["source": "onboarding", "code": result.code.map(TelemetryProp.string)])
        case .failed, .unavailable:
            telemetry.track(.screenTimeAuthFailed, ["source": "onboarding", "code": .string(result.code ?? result.outcome.rawValue)])
        }
        apply(.authResult(result))
        #endif
    }

    func chooseApps() {
        #if canImport(FamilyControls)
        let hadSelection = ScreenTimeAccess.mainSelectionCount > 0
        ScreenTimeAccess.presentPicker(key: TaskLockShared.selectionKey, from: presenter) { [weak self] count in
            Task { @MainActor in
                guard let self else { return }
                if count > 0 {
                    self.telemetry.track(.screenTimeAppsSelected, ["source": "onboarding", "type": "tasks", "count": .number(Double(count))])
                } else {
                    self.telemetry.track(.screenTimeAppsPickerDismissed, ["source": "onboarding", "type": "tasks"])
                }
                self.refreshStatus()
                // Blocking turns on after a first selection, as React's
                // chooseApps did: since P3-08 the request goes to the Blocker
                // bridge directly, which owns tl_screentime_enabled (P3-04b) —
                // the channel's `apps_chosen` round trip through the web layer
                // went with it.
                Task { @MainActor in
                    _ = try? BlockerBridge.carryOut(.appsChosen(count: count, hadSelection: hadSelection), shield: ShellBlockerScreenTime.shared)
                }
            }
        }
        #endif
    }

    /// Continue on setup: the status read again after the picker closed.
    func finishSetup() {
        refreshStatus()
        apply(.setupDone(authorization: authorization, selectionCount: selectionCount))
    }

    func setupLater() { apply(.setupLater) }

    /// The Mac notice took the access request's place: `mac_notice_viewed` with `source` onboarding, once per session (shared with the Blocker tab's).
    func macNoticeAppeared() {
        SessionOnce.shared.track(.macNoticeViewed, ["source": "onboarding"], with: telemetry)
    }

    // MARK: Schedules

    /// The block wizard's choices. The times are fixed for the presets; `custom` uses the pickers.
    enum BlockPreset: String, CaseIterable {
        case morning, workday, evening, custom

        var times: (start: String, end: String, everyDay: Bool)? {
            switch self {
            case .morning: return ("09:00", "12:00", false)
            case .workday: return ("09:00", "17:00", false)
            case .evening: return ("20:00", "22:00", true)
            case .custom: return nil
            }
        }
    }

    static let weekdays = [1, 2, 3, 4, 5]
    static let everyDay = [0, 1, 2, 3, 4, 5, 6]

    var blockReady: Bool {
        guard let blockPreset else { return false }
        return blockPreset != .custom || Self.text(from: blockStart) != Self.text(from: blockEnd)
    }

    /// The chosen schedule, written through the one writer of `tl_schedules` (`scheduled_block_changed` sent once), then the next step. A refused write stays on the step with its message.
    func saveBlock() {
        guard blockReady, let preset = blockPreset else { return }
        let start = preset.times?.start ?? Self.text(from: blockStart)
        let end = preset.times?.end ?? Self.text(from: blockEnd)
        let everyDay = preset.times?.everyDay ?? blockEveryDay
        if addBlock(label: OnboardingText.BlockWizard.label(preset), start: start, end: end, days: everyDay ? Self.everyDay : Self.weekdays) { next() }
    }

    /// The minutes between bedtime and wake-up, past midnight.
    var sleepMinutes: Int {
        let start = TasksFormat.minutesOfDay(bedtime)
        let end = TasksFormat.minutesOfDay(wakeTime)
        return ((end - start) % 1440 + 1440) % 1440
    }

    func saveSleep() {
        guard sleepMinutes > 0 else { return }
        // P3-14: the sleep lock's own record with its block, so the Blocker's sleep card shows it and its milestone counts.
        blockSaveFailed = false
        let store = PersistedStore.shared
        let old = store.value(SleepSettings.self, for: .sleep) ?? SleepSettings()
        let new = SleepSettings(enabled: true, bedtime: Self.text(from: bedtime), wake: Self.text(from: wakeTime), blockId: old.blockId, unknownFields: old.unknownFields)
        do {
            telemetry.track(try SleepRules.apply(new, in: store, newId: UUID().uuidString.lowercased(), label: OnboardingText.Sleep.label))
            if let change = SleepRules.event(from: old, to: new, source: "onboarding") { telemetry.track(change.0, change.1) }
            next()
        } catch {
            blockSaveFailed = true
        }
    }

    private func addBlock(label: String, start: String, end: String, days: [Int]) -> Bool {
        blockSaveFailed = false
        do {
            let block = ScheduledBlock(id: UUID().uuidString.lowercased(), label: label, startTime: start, endTime: end, days: days, enabled: true)
            let result = try BlockerRules.apply(.add(block: block), to: PersistedStore.shared)
            telemetry.track(result.event)
            return true
        } catch {
            blockSaveFailed = true
            return false
        }
    }

    /// Not now on a wizard: nothing written.
    func skipWizard() {
        blockSaveFailed = false
        next()
    }

    // MARK: Restore

    /// The opening's restore link: the paywall's restore, through the same service (`restore_started`, then its own events).
    func restorePurchases() {
        guard !restoring else { return }
        restoring = true
        restoreNote = nil
        telemetry.track(.restoreStarted)
        Task { @MainActor [weak self] in
            let result = await PurchaseService.shared.restore()
            guard let self else { return }
            self.restoring = false
            switch result.outcome {
            case .restored: self.restoreNote = OnboardingText.Restore.restored
            case .nothingToRestore: self.restoreNote = OnboardingText.Restore.nothing
            case .failed: self.restoreNote = OnboardingText.Restore.failed
            }
        }
    }

    // MARK: Reminders

    /// Turn on reminders: the app's one scheduler turns them on, asks iOS and sends `notification_permission_result` (`source: onboarding`). The step ends whatever iOS answers.
    func turnOnReminders() {
        guard !askingReminders else { return }
        askingReminders = true
        Task { @MainActor [weak self] in
            _ = await ShellReminders.scheduler.setEnabled(true, source: .onboarding)
            guard let self else { return }
            self.askingReminders = false
            self.apply(.notificationsDone)
        }
    }

    func remindersLater() {
        guard !askingReminders else { return }
        apply(.notificationsDone)
    }

    // MARK: First item

    /// P1-14's FIRST_ITEM_MAX_LENGTH, enforced again by `OnboardingFlow.planFirstItem` at the write.
    static let titleLimit = 80

    var itemReady: Bool { !itemTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !saving }

    func use(_ idea: FirstItemIdea) {
        itemTitle = idea.title
        itemDaily = idea.daily
        if let time = idea.time { itemTime = Self.time(from: time) }
        itemFromSuggestion = true
    }

    /// Typing makes it the user's own item again.
    func titleEdited() { itemFromSuggestion = false }

    /// The first item, written here since P3-08: the intro's draft goes through the same rules the web layer applied on the channel's `create_first_item` (`OnboardingFlow.planFirstItem`'s port), then through the one writer of the key, with the same `source` and `user_set` the web layer's own first-item step used. The events the write causes are sent once, by the writer.
    func saveItem() {
        guard itemReady else { return }
        saving = true
        saveFailed = false
        let daily = itemDaily
        let suggestion = itemFromSuggestion
        let draft = OnboardingFlow.planFirstItem(title: itemTitle, daily: daily, time: Self.text(from: itemTime))
        guard let plan = draft else {
            saving = false
            saveFailed = true
            return
        }
        let id = UUID().uuidString
        let store = PersistedStore.shared
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                if daily {
                    // As the web layer's `addDaily` did: the target days are every day, the lock on, the typed (or default) time.
                    let dailyJSON: [String: Any] = [
                        "type": "add", "id": id,
                        "daily": ["title": plan.title, "emoji": "🎯", "targetDays": [0, 1, 2, 3, 4, 5, 6], "time": plan.time, "isLocking": true],
                        "source": suggestion ? "chip" : "form", "userSet": true,
                    ]
                    let request = try ItemsBridge.request(kind: "daily", action: JSONSerialization.data(withJSONObject: dailyJSON))
                    try ItemsBridge.carryOut(request)
                } else {
                    let today = TasksFormat.localDay(Date())
                    let result = try TaskRules.apply(.add(id: id, title: plan.title, isLocking: true, date: today, source: suggestion ? "chip" : "form", userSet: true), to: store)
                    Telemetry.shared.track(result)
                }
                self.saving = false
                self.firstItem = suggestion ? .suggestion : .typed
                self.firstItemKind = daily ? .daily : .task
                self.afterFirstItem()
            } catch {
                // Nothing written, nothing sent: the stored list could not be fully read, or the action is not one this build knows.
                self.saving = false
                self.saveFailed = true
            }
        }
    }

    func skipItem() {
        guard !saving else { return }
        afterFirstItem()
    }

    /// P1-14's live eligibility decides whether Try Now follows, as in React. Since P3-08 the state is read here (`OnboardingFlow.tryNowState`'s port of the rule the web layer answered on the channel).
    private func afterFirstItem() {
        saving = true
        let store = PersistedStore.shared
        let date = Date()
        let today = TasksFormat.localDay(date)
        let tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        let dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        let lock = TaskRules.lockState(tasks: tasks, dailies: dailies, today: today, weekday: TasksFormat.weekday(date), nowMinutes: TasksFormat.minutesOfDay(date))
        let session = store.value(FocusSession.self, for: .focus)
        let focusActive = BlockerRules.isFocusActive(session, now: date)
        let eligibility = OnboardingFlow.tryNowState(
            authorization: authorization.rawValue,
            selectionCount: selectionCount,
            enabled: store.value(Bool.self, for: .screenTimeEnabled) ?? false,
            focusActive: focusActive,
            lockingNow: !lock.allLockingDone
        )
        // A focus lock already running: count it down as React did.
        if eligibility == .running, let session, let end = BlockerRules.date(fromISO: session.endsAt) {
            tryRunningUntil = end
        }
        saving = false
        apply(.firstItemDone(tryNow: eligibility))
    }

    // MARK: Try Now

    var tryPreset: TryNowOutcome? {
        if case .tryNow(let preset) = state.phase { return preset }
        return nil
    }

    func startTryNow() {
        guard !tryStarting else { return }
        tryStarting = true
        tryFailed = false
        let minutes = tryMinutes
        // Since P3-08 the request goes to the Blocker bridge directly (the channel's round trip through the web layer went with it): the bridge starts the session and the shield, and answers with whether the shield accepted.
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.tryStarting = false
            var startedAnswer = false
            if case let .started(shieldStarted) = try? BlockerBridge.carryOut(.startFocus(minutes: Double(minutes), tryNow: true), shield: ShellBlockerScreenTime.shared) {
                startedAnswer = shieldStarted
            }
            // Claim `started` only on a successful native start.
            if startedAnswer {
                self.tryOutcome = .started
                self.tryRunningUntil = Date().addingTimeInterval(TimeInterval(minutes * 60))
            } else {
                self.tryFailed = true
            }
        }
    }

    func endTryNowEarly() {
        // Since P3-08 straight to the Blocker bridge (the channel's `end_focus` went with the web layer).
        Task { @MainActor in
            _ = try? BlockerBridge.carryOut(.cancelFocus(reason: .cancelled), shield: ShellBlockerScreenTime.shared)
        }
        tryRunningUntil = nil
        tryEndedEarly = true
    }

    /// Continue or Not now on Try Now: the outcome so far, or the preset.
    func finishTryNow() {
        apply(.tryNowDone(tryOutcome ?? tryPreset ?? .declined))
    }

    // MARK: The end

    private func finish() {
        guard !finished, case .done(let tryNow) = state.phase else { return }
        finished = true
        guard !replay else {
            // A replay ends with no event, no milestone and no flag.
            onClose {}
            return
        }
        // P1-17's milestones: since P3-08 written here, into `tl_rc_attributes` (the web layer's `revenueAttributes` was the writer, reached over the channel's `finish` message; the same three keys, `setOnce`'s first-value-wins unchanged).
        RevenueAttributes.setOnce(["tl_onboarding": "completed", "tl_first_item": firstItem.rawValue, "tl_try_now": tryNow.rawValue])
        // The rest of the end is native's (P3-02b): the event and the flags, written now, followed once the cover is gone.
        let next = FirstRunFinish.complete(.init(firstItem: firstItem.rawValue, firstItemKind: firstItemKind?.rawValue, tryNow: tryNow.rawValue))
        onClose {
            MainActor.assumeIsolated { FirstRunFinish.offerThenFollow(next) }
        }
    }

    // MARK: Times

    nonisolated static func time(from text: String) -> Date {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.hour = parts.first ?? 9
        components.minute = parts.count > 1 ? parts[1] : 0
        return Calendar.current.date(from: components) ?? Date()
    }

    nonisolated static func text(from date: Date) -> String {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", components.hour ?? 9, components.minute ?? 0)
    }
}

// MARK: - Views

struct NativeOnboardingView: View {
    @ObservedObject var model: NativeOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    content
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
                // A form's width on an iPad, centred; an iPhone is unchanged.
                .padColumn()
            }
        }
        .background(Palette.groupedPage)
        .tint(Palette.accent)
        .onAppear { model.appear() }
        // The steps the web's `animate-slide-up` brought in (Onboarding.tsx): the slide spring now.
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: model.state)
    }

    private var header: some View {
        VStack(spacing: 10) {
            HStack {
                if model.canGoBack && model.state.step != .building {
                    Button(OnboardingText.back) { model.back() }
                }
                Spacer()
                if let step = model.state.step {
                    Text(OnboardingText.progress(step.position, stepCount))
                        .font(.footnote)
                        .foregroundStyle(Palette.textSecondary)
                }
                Spacer()
                if case .plan(let step) = model.state.phase, step != .welcome, step != .building {
                    Button(OnboardingText.skip) { model.skip() }
                }
            }
            // The steps so far, the current one included: the first step already shows one part of the bar, so the
            // flow never reads as 0%. The bar counts real steps only; it says nothing the step count above does not.
            if let step = model.state.step {
                ProgressView(value: Double(step.position), total: Double(stepCount))
                    .tint(Palette.accent)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }

    private var stepCount: Int {
        model.mode == .replay ? OnboardingStep.setup.position : OnboardingStep.allCases.count
    }

    @ViewBuilder private var content: some View {
        switch model.state.phase {
        case .plan(let step):
            switch step {
            case .welcome: WelcomeStep(model: model)
            case .attribution: AttributionStep(model: model)
            case .installReason: InstallReasonStep(model: model)
            case .distractions: DistractionsStep(model: model)
            case .priority: PriorityStep(model: model)
            case .identity: IdentityStep(model: model)
            case .age: AgeStep(model: model)
            case .screenTimeEstimate: EstimateStep(model: model)
            case .goal: GoalStep(model: model)
            case .projection: ProjectionStep(model: model)
            case .goodNews: GoodNewsStep(model: model)
            case .facts: FactsStep(model: model)
            case .building: BuildingStep(model: model)
            case .personalPlan: PersonalPlanStep(model: model)
            case .commitment: CommitmentStep(model: model)
            case .howItWorks: HowItWorksStep(model: model)
            case .screenTimeIntro: ScreenTimeIntroStep(model: model)
            default: EmptyView()
            }
        case .setup:
            SetupStep(model: model)
        case .afterSetup(let step, _):
            switch step {
            case .blockWizard: BlockWizardStep(model: model)
            case .sleep: SleepStep(model: model)
            case .streaks: StreaksStep(model: model)
            case .milestone: MilestoneStep(model: model)
            case .notifications: NotificationsStep(model: model)
            default: WidgetStep(model: model)
            }
        case .firstItem(let setup):
            FirstItemStep(model: model, deferred: setup == .deferred)
        case .tryNow:
            TryNowStep(model: model)
        case .done:
            ProgressView()
        }
    }
}

private struct StepTitle: View {
    let title: String
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.title.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(.body)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, 4)
    }
}

/// A group of rows on one card, as the system's grouped lists. Each row is
/// wrapped in `onboardingRow(last:)`, which draws the hairline under every row
/// but the last.
private struct OnboardingGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
    }
}

private extension View {
    func onboardingRow(last: Bool = false) -> some View {
        VStack(spacing: 0) {
            self
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            if !last { Divider().padding(.leading, 16) }
        }
    }
}

/// A row in a group that picks: its label, and a checkmark in the accent when chosen.
private struct OnboardingChoiceRow: View {
    let title: String
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer(minLength: 8)
                if chosen {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Palette.accent)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A quiet way out of a step ("Not now", "Set up later"): plain text, centered, under the main button.
private struct SecondaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 4)
    }
}

private struct PrimaryButton: View {
    let title: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .prominentButtonStyle()
        .buttonBorderShape(.roundedRectangle(radius: 12))
        .controlSize(.large)
        .disabled(disabled)
        .padding(.top, 8)
    }
}

/// The reply to an answer: a short line in the accent's tint, under the choices, that comes in when an answer is given.
private struct ReplyLine: View {
    let text: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let text {
                Label {
                    Text(text).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "sparkles").foregroundStyle(Palette.accent)
                }
                .font(.callout)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.accent.opacity(0.12)))
                .accessibilityElement(children: .combine)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                .id(text)
            }
        }
        .animation(Motion.adjusted(Motion.slide, reduceMotion: reduceMotion), value: text)
    }
}

/// The opening: what the app does, in one line, over a lock that opens.
private struct WelcomeStep: View {
    @ObservedObject var model: NativeOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false

    var body: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(Palette.accent.opacity(0.12))
                    .frame(width: 168, height: 168)
                    .scaleEffect(open ? 1 : 0.86)
                Image(systemName: open ? "lock.open.fill" : "lock.fill")
                    .font(.system(size: 64, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(.top, 32)
            .accessibilityHidden(true)
            VStack(spacing: 10) {
                Text(OnboardingText.Welcome.title)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(OnboardingText.Welcome.body)
                    .font(.body)
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .task {
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(900)) }
            withAnimation(reduceMotion ? nil : Animation.spring(duration: 0.6, bounce: 0.35)) { open = true }
        }
        PrimaryButton(title: OnboardingText.Welcome.start) { model.next() }
        if model.mode == .firstRun {
            SecondaryButton(title: OnboardingText.Restore.action) { model.restorePurchases() }
                .disabled(model.restoring)
            if let note = model.restoreNote {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Palette.textSecondary)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

private struct DistractionsStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Distractions.title, detail: OnboardingText.Distractions.body)
        OnboardingGroup {
            ForEach(OnboardingDistraction.allCases, id: \.self) { choice in
                Toggle(OnboardingText.Distractions.label(choice), isOn: Binding(
                    get: { model.distractions.contains(choice) },
                    set: { _ in model.toggle(choice) }
                ))
                .onboardingRow(last: choice == OnboardingDistraction.allCases.last)
            }
        }
        ReplyLine(text: OnboardingText.Distractions.reply(model.distractions))
        PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
    }
}

private struct PriorityStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Priority.title, detail: OnboardingText.Priority.body)
        OnboardingGroup {
            ForEach(OnboardingPriority.allCases, id: \.self) { choice in
                OnboardingChoiceRow(title: OnboardingText.Priority.label(choice), chosen: model.priority == choice) { model.priority = choice }
                    .onboardingRow(last: choice == OnboardingPriority.allCases.last)
            }
        }
        ReplyLine(text: model.priority.map(OnboardingText.Priority.reply))
        PrimaryButton(title: OnboardingText.continueLabel, disabled: model.priority == nil) { model.next() }
        SecondaryButton(title: OnboardingText.skipQuestion) {
            model.priority = nil
            model.next()
        }
    }
}

private struct AttributionStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Attribution.title, detail: OnboardingText.Attribution.body)
        OnboardingGroup {
            ForEach(OnboardingAttribution.allCases, id: \.self) { choice in
                OnboardingChoiceRow(title: OnboardingText.Attribution.label(choice), chosen: model.attribution == choice) { model.attribution = choice }
                    .onboardingRow(last: choice == OnboardingAttribution.allCases.last)
            }
        }
        ReplyLine(text: model.attribution == nil ? nil : OnboardingText.Attribution.reply)
        PrimaryButton(title: OnboardingText.continueLabel, disabled: model.attribution == nil) { model.next() }
        SecondaryButton(title: OnboardingText.skipQuestion) {
            model.attribution = nil
            model.next()
        }
    }
}

private struct InstallReasonStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.InstallReason.title, detail: OnboardingText.InstallReason.body)
        OnboardingGroup {
            ForEach(OnboardingInstallReason.allCases, id: \.self) { choice in
                OnboardingChoiceRow(title: OnboardingText.InstallReason.label(choice), chosen: model.installReason == choice) { model.installReason = choice }
                    .onboardingRow(last: choice == OnboardingInstallReason.allCases.last)
            }
        }
        ReplyLine(text: model.installReason.map(OnboardingText.InstallReason.reply))
        PrimaryButton(title: OnboardingText.continueLabel, disabled: model.installReason == nil) { model.next() }
        SecondaryButton(title: OnboardingText.skipQuestion) {
            model.installReason = nil
            model.next()
        }
    }
}

/// Two cards: the user's own figure as the bad news, then what little is needed back.
private struct GoodNewsStep: View {
    @ObservedObject var model: NativeOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showGood = false

    var body: some View {
        StepTitle(title: OnboardingText.GoodNews.title, detail: nil)
        NewsCard(
            label: OnboardingText.GoodNews.badLabel,
            text: model.plan.estimatedDailyMinutes.map { OnboardingText.GoodNews.bad(OnboardingText.duration(minutes: Int($0))) } ?? OnboardingText.GoodNews.badUnknown,
            symbol: "hourglass.bottomhalf.filled",
            tint: Palette.alert
        )
        if showGood {
            NewsCard(label: OnboardingText.GoodNews.goodLabel, text: OnboardingText.GoodNews.good, symbol: "sun.max.fill", tint: Palette.accent)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
        }
        PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
            .task {
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(700)) }
                withAnimation(reduceMotion ? nil : Animation.spring(duration: 0.5)) { showGood = true }
            }
    }
}

private struct NewsCard: View {
    let label: String
    let text: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(label, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(tint)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint.opacity(0.1)))
        .accessibilityElement(children: .combine)
    }
}

/// Three figures worked out from the estimate, one after another.
private struct FactsStep: View {
    @ObservedObject var model: NativeOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0

    private var rows: [(symbol: String, text: String)] {
        guard let facts = OnboardingFlow.facts(dailyMinutes: model.plan.estimatedDailyMinutes) else { return [] }
        let oneDigit: FloatingPointFormatStyle<Double> = .number.precision(.fractionLength(0...1))
        return [
            ("calendar.badge.clock", OnboardingText.Facts.week(facts.hoursPerWeek.formatted(oneDigit))),
            ("sun.horizon", OnboardingText.Facts.year(facts.daysPerYear.formatted(oneDigit))),
            ("hourglass", OnboardingText.Facts.decade(facts.monthsPerDecade.formatted(oneDigit))),
        ]
    }

    var body: some View {
        StepTitle(title: OnboardingText.Facts.title, detail: rows.isEmpty ? nil : OnboardingText.Facts.body)
        if rows.isEmpty {
            Text(OnboardingText.Facts.unknown).foregroundStyle(Palette.textSecondary)
        } else {
            OnboardingGroup {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    Label { Text(row.text).font(.headline) } icon: { Image(systemName: row.symbol).foregroundStyle(Palette.accent) }
                        .opacity(index < shown ? 1 : 0)
                        .onboardingRow(last: index == rows.count - 1)
                }
            }
            .task {
                for index in 1...rows.count {
                    if !reduceMotion { try? await Task.sleep(for: .milliseconds(450)) }
                    withAnimation(reduceMotion ? nil : Animation.easeOut(duration: 0.3)) { shown = index }
                }
            }
        }
        ReplyLine(text: OnboardingText.Facts.lockLine)
        PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
    }
}

private struct CommitmentStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Commitment.title, detail: OnboardingText.Commitment.body)
        OnboardingGroup {
            ForEach(OnboardingCommitment.allCases, id: \.self) { choice in
                OnboardingChoiceRow(title: OnboardingText.Commitment.label(choice), chosen: model.commitment == choice) { model.commitment = choice }
                    .onboardingRow(last: choice == OnboardingCommitment.allCases.last)
            }
        }
        ReplyLine(text: model.commitment.map(OnboardingText.Commitment.reply))
        PrimaryButton(title: OnboardingText.continueLabel, disabled: model.commitment == nil) { model.next() }
        SecondaryButton(title: OnboardingText.skipQuestion) {
            model.commitment = nil
            model.next()
        }
    }
}

/// Three pages, one idea each; Continue turns the page, then moves on.
private struct HowItWorksStep: View {
    @ObservedObject var model: NativeOnboardingModel
    @State private var page = 0

    private let pages: [(symbol: String, title: String, body: String)] = [
        ("checklist", OnboardingText.HowItWorks.taskTitle, OnboardingText.HowItWorks.taskBody),
        ("lock.app.dashed", OnboardingText.HowItWorks.appsTitle, OnboardingText.HowItWorks.appsBody),
        ("lock.open.fill", OnboardingText.HowItWorks.doneTitle, OnboardingText.HowItWorks.doneBody),
    ]

    var body: some View {
        StepTitle(title: OnboardingText.HowItWorks.title, detail: nil)
        TabView(selection: $page) {
            ForEach(Array(pages.enumerated()), id: \.offset) { index, item in
                VStack(spacing: 16) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 56, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .frame(width: 120, height: 120)
                        .background(Circle().fill(Palette.accent.opacity(0.12)))
                        .accessibilityHidden(true)
                    Text(item.title).font(.title3.bold()).multilineTextAlignment(.center)
                    Text(item.body)
                        .foregroundStyle(Palette.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 8)
                .tag(index)
                .accessibilityElement(children: .combine)
                .accessibilityHint(OnboardingText.HowItWorks.page(index + 1, pages.count))
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .frame(height: 340)
        PrimaryButton(title: OnboardingText.continueLabel) {
            if page < pages.count - 1 { withAnimation { page += 1 } } else { model.next() }
        }
    }
}

private struct ScreenTimeIntroStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        Image(systemName: "hourglass.circle.fill")
            .font(.system(size: 64))
            .foregroundStyle(Palette.accent)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
        StepTitle(title: OnboardingText.ScreenTimeIntro.title, detail: OnboardingText.ScreenTimeIntro.body)
        OnboardingGroup {
            Label { Text(OnboardingText.ScreenTimeIntro.prompt) } icon: { Image(systemName: "hand.raised").foregroundStyle(Palette.accent) }
                .onboardingRow()
            Label { Text(OnboardingText.ScreenTimeIntro.privacy) } icon: { Image(systemName: "eye.slash").foregroundStyle(Palette.accent) }
                .onboardingRow()
            Label { Text(OnboardingText.ScreenTimeIntro.control) } icon: { Image(systemName: "switch.2").foregroundStyle(Palette.accent) }
                .onboardingRow(last: true)
        }
        PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
    }
}

private struct BlockWizardStep: View {
    @ObservedObject var model: NativeOnboardingModel

    private func detail(_ preset: NativeOnboardingModel.BlockPreset) -> String? {
        guard let times = preset.times else { return nil }
        return OnboardingText.BlockWizard.detail(
            times.everyDay ? OnboardingText.BlockWizard.everyDay : OnboardingText.BlockWizard.weekdays,
            NativeOnboardingModel.time(from: times.start).formatted(date: .omitted, time: .shortened),
            NativeOnboardingModel.time(from: times.end).formatted(date: .omitted, time: .shortened)
        )
    }

    var body: some View {
        StepTitle(title: OnboardingText.BlockWizard.title, detail: OnboardingText.BlockWizard.body)
        OnboardingGroup {
            ForEach(NativeOnboardingModel.BlockPreset.allCases, id: \.self) { preset in
                Button { model.blockPreset = preset } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(OnboardingText.BlockWizard.label(preset)).foregroundStyle(.primary)
                            if let detail = detail(preset) {
                                Text(detail).font(.footnote).foregroundStyle(Palette.textSecondary)
                            }
                        }
                        Spacer(minLength: 8)
                        if model.blockPreset == preset {
                            Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Palette.accent).accessibilityHidden(true)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.blockPreset == preset ? .isSelected : [])
                .onboardingRow(last: preset == NativeOnboardingModel.BlockPreset.allCases.last)
            }
        }
        if model.blockPreset == .custom {
            OnboardingGroup {
                DatePicker(OnboardingText.BlockWizard.starts, selection: $model.blockStart, displayedComponents: .hourAndMinute)
                    .onboardingRow()
                DatePicker(OnboardingText.BlockWizard.ends, selection: $model.blockEnd, displayedComponents: .hourAndMinute)
                    .onboardingRow()
                Picker(OnboardingText.BlockWizard.weekdays, selection: $model.blockEveryDay) {
                    Text(OnboardingText.BlockWizard.weekdays).tag(false)
                    Text(OnboardingText.BlockWizard.everyDay).tag(true)
                }
                .pickerStyle(.segmented)
                .onboardingRow(last: true)
            }
        }
        if model.blockSaveFailed {
            Text(OnboardingText.BlockWizard.failed).foregroundStyle(Palette.alert).font(.footnote)
        }
        PrimaryButton(title: OnboardingText.BlockWizard.save, disabled: !model.blockReady) { model.saveBlock() }
        SecondaryButton(title: OnboardingText.notNow) { model.skipWizard() }
    }
}

private struct SleepStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        Image(systemName: "moon.stars.fill")
            .font(.system(size: 56))
            .foregroundStyle(Palette.accent)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
        StepTitle(title: OnboardingText.Sleep.title, detail: OnboardingText.Sleep.body)
        OnboardingGroup {
            DatePicker(OnboardingText.Sleep.bedtime, selection: $model.bedtime, displayedComponents: .hourAndMinute)
                .onboardingRow()
            DatePicker(OnboardingText.Sleep.wake, selection: $model.wakeTime, displayedComponents: .hourAndMinute)
                .onboardingRow(last: true)
        }
        ReplyLine(text: model.sleepMinutes > 0 ? OnboardingText.Sleep.summary(OnboardingText.duration(minutes: model.sleepMinutes)) : nil)
        if model.blockSaveFailed {
            Text(OnboardingText.BlockWizard.failed).foregroundStyle(Palette.alert).font(.footnote)
        }
        PrimaryButton(title: OnboardingText.Sleep.save, disabled: model.sleepMinutes == 0) { model.saveSleep() }
        SecondaryButton(title: OnboardingText.notNow) { model.skipWizard() }
    }
}

private struct StreaksStep: View {
    @ObservedObject var model: NativeOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false

    var body: some View {
        Image(systemName: "flame.fill")
            .font(.system(size: 72))
            .foregroundStyle(Palette.streak)
            .scaleEffect(lit ? 1 : 0.6)
            .opacity(lit ? 1 : 0.3)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
            .task { withAnimation(reduceMotion ? nil : Animation.spring(duration: 0.6, bounce: 0.4)) { lit = true } }
        StepTitle(title: OnboardingText.Streaks.title, detail: OnboardingText.Streaks.body)
        OnboardingGroup {
            Label { Text(OnboardingText.Streaks.daily) } icon: { Image(systemName: "checkmark.circle").foregroundStyle(Palette.accent) }
                .onboardingRow()
            Label { Text(OnboardingText.Streaks.freeze) } icon: { Image(systemName: "snowflake").foregroundStyle(Palette.accent) }
                .onboardingRow()
            Label { Text(OnboardingText.Streaks.reminder) } icon: { Image(systemName: "bell").foregroundStyle(Palette.accent) }
                .onboardingRow(last: true)
        }
        PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
    }
}

/// The first milestone, face down until Reveal; then it turns over.
private struct MilestoneStep: View {
    @ObservedObject var model: NativeOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    var body: some View {
        StepTitle(title: OnboardingText.Milestone.title, detail: nil)
        ZStack {
            Circle()
                .fill(revealed ? AnyShapeStyle(Palette.accent.gradient) : AnyShapeStyle(Palette.card))
                .frame(width: 180, height: 180)
                .shadow(color: Palette.accent.opacity(revealed ? 0.35 : 0), radius: 20)
            if revealed {
                VStack(spacing: 6) {
                    Image(systemName: "star.fill").font(.system(size: 44))
                    Text(OnboardingText.Milestone.badge).font(.title3.bold())
                }
                .foregroundStyle(Palette.onAccent)
            } else {
                Image(systemName: "questionmark").font(.system(size: 52, weight: .bold)).foregroundStyle(Palette.textSecondary)
            }
        }
        .rotation3DEffect(.degrees(revealed && !reduceMotion ? 360 : 0), axis: (x: 0, y: 1, z: 0))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(revealed ? OnboardingText.Milestone.badge : OnboardingText.Milestone.title)
        if revealed {
            Text(OnboardingText.Milestone.body).font(.headline).fixedSize(horizontal: false, vertical: true)
            Text(OnboardingText.Milestone.next).foregroundStyle(Palette.textSecondary)
            PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
        } else {
            PrimaryButton(title: OnboardingText.Milestone.reveal) {
                withAnimation(reduceMotion ? nil : Animation.spring(duration: 0.8, bounce: 0.3)) { revealed = true }
            }
        }
    }
}

private struct WidgetStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        Image(systemName: "apps.iphone.badge.plus")
            .font(.system(size: 60))
            .foregroundStyle(Palette.accent)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
        StepTitle(title: OnboardingText.Widget.title, detail: OnboardingText.Widget.body)
        OnboardingGroup {
            Label { Text(OnboardingText.Widget.hold) } icon: { Image(systemName: "1.circle.fill").foregroundStyle(Palette.accent) }
                .onboardingRow()
            Label { Text(OnboardingText.Widget.edit) } icon: { Image(systemName: "2.circle.fill").foregroundStyle(Palette.accent) }
                .onboardingRow()
            Label { Text(OnboardingText.Widget.add) } icon: { Image(systemName: "3.circle.fill").foregroundStyle(Palette.accent) }
                .onboardingRow(last: true)
        }
        PrimaryButton(title: OnboardingText.Widget.done) { model.next() }
    }
}

private struct AgeStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Age.title, detail: OnboardingText.Age.body)
        OnboardingGroup {
            ForEach(OnboardingAge.allCases, id: \.self) { choice in
                OnboardingChoiceRow(title: OnboardingText.Age.label(choice), chosen: model.age == choice) { model.age = choice }
                    .onboardingRow(last: choice == OnboardingAge.allCases.last)
            }
        }
        ReplyLine(text: model.age == nil ? nil : OnboardingText.Age.reply)
        PrimaryButton(title: OnboardingText.continueLabel, disabled: model.age == nil) { model.next() }
        SecondaryButton(title: OnboardingText.skipQuestion) {
            model.age = nil
            model.next()
        }
    }
}

private struct IdentityStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Identity.title, detail: OnboardingText.Identity.body)
        OnboardingGroup {
            ForEach(OnboardingIdentity.allCases, id: \.self) { choice in
                OnboardingChoiceRow(title: OnboardingText.Identity.label(choice), chosen: model.identity == choice) { model.identity = choice }
                    .onboardingRow(last: choice == OnboardingIdentity.allCases.last)
            }
        }
        ReplyLine(text: model.identity.map(OnboardingText.Identity.reply))
        PrimaryButton(title: OnboardingText.continueLabel, disabled: model.identity == nil) { model.next() }
        SecondaryButton(title: OnboardingText.skipQuestion) {
            model.identity = nil
            model.next()
        }
    }
}

/// The plan is "put together": the answers come back one row at a time, then the plan follows by itself.
private struct BuildingStep: View {
    @ObservedObject var model: NativeOnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0

    var body: some View {
        let rows = model.buildingRows
        StepTitle(title: OnboardingText.Building.title, detail: nil)
        OnboardingGroup {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 12) {
                    Image(systemName: index < shown ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(index < shown ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(Palette.textSecondary))
                        .contentTransition(.symbolEffect(.replace))
                        .accessibilityHidden(true)
                    Text(row)
                        .foregroundStyle(index < shown ? AnyShapeStyle(Color.primary) : AnyShapeStyle(Palette.textSecondary))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .onboardingRow(last: index == rows.count - 1)
            }
        }
        .task {
            let beat: Duration = reduceMotion ? .milliseconds(120) : .milliseconds(650)
            for index in rows.indices {
                try? await Task.sleep(for: beat)
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : Animation.easeOut(duration: 0.25)) { shown = index + 1 }
            }
            try? await Task.sleep(for: reduceMotion ? .milliseconds(300) : .milliseconds(800))
            guard !Task.isCancelled else { return }
            model.buildingDone()
        }
    }
}

private struct NotificationsStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Notifications.title, detail: OnboardingText.Notifications.body)
        OnboardingGroup {
            Label { Text(OnboardingText.Notifications.routines) } icon: { Image(systemName: "bell.badge").foregroundStyle(Palette.accent) }
                .onboardingRow()
            Label { Text(OnboardingText.Notifications.settings) } icon: { Image(systemName: "gearshape").foregroundStyle(Palette.accent) }
                .onboardingRow(last: true)
        }
        PrimaryButton(title: OnboardingText.Notifications.turnOn, disabled: model.askingReminders) { model.turnOnReminders() }
        SecondaryButton(title: OnboardingText.notNow) { model.remindersLater() }.disabled(model.askingReminders)
    }
}

private struct EstimateStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Estimate.title, detail: OnboardingText.Estimate.body)
        OnboardingGroup {
            Stepper(value: Binding(get: { model.estimateHours }, set: { model.estimateHours = $0; model.estimateAnswered = true; model.estimateUnknown = false }), in: 0...24) {
                Text("\(OnboardingText.Estimate.hours): \(model.estimateHours)").monospacedDigit()
            }
            .onboardingRow()
            Stepper(value: Binding(get: { model.estimateMinutes }, set: { model.estimateMinutes = $0; model.estimateAnswered = true; model.estimateUnknown = false }), in: 0...55, step: 5) {
                Text("\(OnboardingText.Estimate.minutes): \(model.estimateMinutes)").monospacedDigit()
            }
            .onboardingRow(last: true)
        }
        if !model.estimateValid {
            Text(OnboardingText.Estimate.invalid).foregroundStyle(Palette.alert).font(.footnote)
        }
        ReplyLine(text: model.estimateReplyMinutes.map { OnboardingText.Estimate.reply(minutes: $0) })
        PrimaryButton(title: OnboardingText.continueLabel, disabled: !model.estimateValid) {
            model.estimateAnswered = true
            model.next()
        }
        SecondaryButton(title: OnboardingText.Estimate.unknown) {
            model.estimateUnknown = true
            model.next()
        }
    }
}

private struct GoalStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Goal.title, detail: OnboardingText.Goal.body)
        OnboardingGroup {
            ForEach(OnboardingGoal.allCases, id: \.self) { goal in
                OnboardingChoiceRow(title: OnboardingText.Goal.label(goal), chosen: model.goal == goal) { model.goal = goal }
                    .onboardingRow(last: goal == OnboardingGoal.allCases.last)
            }
        }
        ReplyLine(text: model.goal.map(OnboardingText.Goal.reply))
        PrimaryButton(title: OnboardingText.continueLabel, disabled: model.goal == nil) { model.next() }
        SecondaryButton(title: OnboardingText.Goal.none) {
            model.goal = nil
            model.next()
        }
    }
}

private struct ProjectionStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Projection.title, detail: nil)
        if let estimate = model.plan.estimatedDailyMinutes,
           let years = OnboardingFlow.lifeYears(dailyMinutes: estimate, age: model.plan.age), years >= 0.1 {
            BigFigure(value: years, fractionDigits: 1, unit: OnboardingText.Projection.yearsUnit, caption: OnboardingText.Projection.ofLife)
            if let projection = model.plan.projection, projection.dailyMinutes > 0,
               let back = OnboardingFlow.lifeYears(dailyMinutes: Double(projection.dailyMinutes), age: model.plan.age), back >= 0.1 {
                Text(OnboardingText.Projection.lifeBack(OnboardingText.duration(minutes: projection.dailyMinutes), back.formatted(.number.precision(.fractionLength(1)))))
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if let estimate = model.plan.estimatedDailyMinutes, let days = OnboardingFlow.daysPerYear(dailyMinutes: estimate), days > 0 {
            BigFigure(value: Double(days), fractionDigits: 0, unit: OnboardingText.Projection.daysUnit, caption: OnboardingText.Projection.onPhone)
            if let projection = model.plan.projection, projection.dailyMinutes > 0,
               let back = OnboardingFlow.daysPerYear(dailyMinutes: Double(projection.dailyMinutes)), back > 0 {
                Text(OnboardingText.Projection.yearBack(OnboardingText.duration(minutes: projection.dailyMinutes), back))
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if let projection = model.plan.projection {
            if projection.weeklyMinutes > 0 {
                Text(OnboardingText.Projection.week(OnboardingText.duration(minutes: projection.weeklyMinutes)))
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(OnboardingText.Projection.assumption).font(.footnote).foregroundStyle(Palette.textSecondary)
            } else {
                Text(OnboardingText.Projection.zero)
            }
        } else {
            Text(OnboardingText.Projection.unknown)
        }
        PrimaryButton(title: OnboardingText.continueLabel) { model.next() }
    }
}

/// A projection figure counted up from zero when the step appears (at once with Reduce Motion), with its unit and what it means.
private struct BigFigure: View {
    let value: Double
    let fractionDigits: Int
    let unit: String
    let caption: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    private func text(_ number: Double) -> String { number.formatted(.number.precision(.fractionLength(fractionDigits))) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: text(shown))
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: shown))
                    .foregroundStyle(Palette.accent)
                Text(unit)
                    .font(.title3.weight(.semibold))
            }
            Text(caption)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [text(value), unit, caption].joined(separator: " ")))
        .task {
            guard !reduceMotion else { shown = value; return }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(Animation.easeOut(duration: 1.2)) { shown = value }
        }
    }
}

private struct PersonalPlanStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        let plan = model.plan
        StepTitle(title: OnboardingText.Plan.title, detail: nil)
        if !plan.pickerHints.isEmpty {
            Text(OnboardingText.Plan.distractions(ListFormatter.localizedString(byJoining: plan.pickerHints.map(OnboardingText.Distractions.label))))
        }
        if let priority = plan.priority {
            Text(OnboardingText.Plan.priority(OnboardingText.Priority.label(priority)))
        }
        if let estimate = plan.estimatedDailyMinutes {
            Text(OnboardingText.Plan.estimate(OnboardingText.duration(minutes: Int(estimate))))
        }
        if let projection = plan.projection, projection.weeklyMinutes > 0 {
            Text(OnboardingText.Projection.week(OnboardingText.duration(minutes: projection.weeklyMinutes)))
            Text(OnboardingText.Projection.assumption).font(.footnote).foregroundStyle(Palette.textSecondary)
        }
        if let goal = plan.goal {
            Text(OnboardingText.Plan.goal(OnboardingText.Goal.label(goal)))
        }
        Text(plan.goal == .buildRoutine ? OnboardingText.Plan.routine : plan.goal == .makeFocusTime ? OnboardingText.Plan.focus : OnboardingText.Plan.task)
        VStack(alignment: .leading, spacing: 6) {
            Label(OnboardingText.Plan.previewTitle, systemImage: "lock.fill").font(.headline)
            Text(OnboardingText.Plan.previewBody).foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.card))
        PrimaryButton(title: OnboardingText.Plan.start) { model.next() }
    }
}

private struct SetupStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        StepTitle(title: OnboardingText.Setup.title, detail: OnboardingText.Setup.body)
        OnboardingGroup {
            Label { Text(OnboardingText.Setup.privacy) } icon: { Image(systemName: "eye.slash").foregroundStyle(Palette.accent) }
                .onboardingRow()
            Label { Text(OnboardingText.Setup.control) } icon: { Image(systemName: "hand.tap").foregroundStyle(Palette.accent) }
                .onboardingRow()
            Label { Text(OnboardingText.Setup.localData) } icon: { Image(systemName: "iphone").foregroundStyle(Palette.accent) }
                .onboardingRow(last: true)
        }
        if DeviceKind.isMac {
            // The iPad app on a Mac: Screen Time cannot block apps here, so there is no access to ask for (the request could only fail). The notice, and on: the same way out as "Set up later".
            MacNoticeCard { model.macNoticeAppeared() }
            PrimaryButton(title: OnboardingText.continueLabel) { model.setupLater() }
        } else if model.authorization == .approved {
            StepTitle(title: OnboardingText.Setup.pickerTitle, detail: OnboardingText.Setup.pickerBody)
            Button(model.selectionCount > 0 ? OnboardingText.Setup.changeApps : OnboardingText.Setup.pickerAction) { model.chooseApps() }
                .secondaryButtonStyle()
            if model.selectionCount > 0 {
                Text(OnboardingText.Setup.selected(model.selectionCount)).font(.footnote)
            }
            PrimaryButton(title: OnboardingText.continueLabel, disabled: model.selectionCount == 0) { model.finishSetup() }
        } else {
            // Access denied before this run (Settings, an earlier run) shows the denied text too.
            let message = model.authResult.flatMap(OnboardingText.Auth.message)
                ?? (model.authorization == .denied ? OnboardingText.Auth.denied : nil)
            if let message {
                Text(message).foregroundStyle(Palette.alert).font(.footnote)
            }
            PrimaryButton(title: message == nil ? OnboardingText.Setup.access : OnboardingText.Setup.retry, disabled: model.requesting) {
                Task { await model.requestAccess() }
            }
        }
        if !DeviceKind.isMac {
            SecondaryButton(title: OnboardingText.setupLater) { model.setupLater() }
        }
    }
}

private struct FirstItemStep: View {
    @ObservedObject var model: NativeOnboardingModel
    let deferred: Bool

    var body: some View {
        StepTitle(title: OnboardingText.FirstItem.title, detail: deferred ? OnboardingText.FirstItem.deferred : OnboardingText.FirstItem.body)
        OnboardingGroup {
            TextField(OnboardingText.FirstItem.placeholder, text: Binding(get: { model.itemTitle }, set: { model.itemTitle = String($0.prefix(NativeOnboardingModel.titleLimit)); model.titleEdited() }))
                .onboardingRow(last: true)
        }
        Text(OnboardingText.FirstItem.ideas)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.textSecondary)
            .padding(.leading, 16)
            .accessibilityAddTraits(.isHeader)
        OnboardingGroup {
            let ideas = model.ideas
            ForEach(ideas) { idea in
                OnboardingChoiceRow(title: idea.title, chosen: model.itemTitle == idea.title) { model.use(idea) }
                    .onboardingRow(last: idea.id == ideas.last?.id)
            }
        }
        Picker(OnboardingText.FirstItem.when, selection: $model.itemDaily) {
            Text(OnboardingText.FirstItem.today).tag(false)
            Text(OnboardingText.FirstItem.daily).tag(true)
        }
        .pickerStyle(.segmented)
        if model.itemDaily {
            DatePicker(OnboardingText.FirstItem.startsAt, selection: $model.itemTime, displayedComponents: .hourAndMinute)
        }
        if model.authorization == .approved {
            Button(model.selectionCount > 0 ? OnboardingText.Setup.changeApps : OnboardingText.Setup.pickerAction) { model.chooseApps() }
                .secondaryButtonStyle()
            if model.selectionCount > 0 {
                Text(OnboardingText.Setup.selected(model.selectionCount)).font(.footnote)
            }
        }
        if model.saveFailed {
            Text(OnboardingText.FirstItem.failed).foregroundStyle(Palette.alert).font(.footnote)
        }
        PrimaryButton(title: OnboardingText.FirstItem.save, disabled: !model.itemReady) { model.saveItem() }
        SecondaryButton(title: OnboardingText.notNow) { model.skipItem() }.disabled(model.saving)
    }
}

private struct TryNowStep: View {
    @ObservedObject var model: NativeOnboardingModel

    var body: some View {
        if model.tryPreset == .lockedByItem {
            StepTitle(title: OnboardingText.TryNow.locked, detail: OnboardingText.TryNow.lockedUntilDone)
            PrimaryButton(title: OnboardingText.continueLabel) { model.finishTryNow() }
        } else if let until = model.tryRunningUntil {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = max(0, Int(until.timeIntervalSince(context.date)))
                VStack(alignment: .leading, spacing: 20) {
                    if left > 0 {
                        StepTitle(title: OnboardingText.TryNow.locked, detail: OnboardingText.TryNow.running)
                        Text("\(OnboardingText.TryNow.remaining): \(left / 60):\(String(format: "%02d", left % 60))")
                            .font(.title3.monospacedDigit())
                        PrimaryButton(title: OnboardingText.continueLabel) { model.finishTryNow() }
                        SecondaryButton(title: OnboardingText.TryNow.endEarly) { model.endTryNowEarly() }
                    } else {
                        // It ended on its own.
                        StepTitle(title: OnboardingText.TryNow.endedTitle, detail: OnboardingText.TryNow.endedBody)
                        PrimaryButton(title: OnboardingText.continueLabel) { model.finishTryNow() }
                    }
                }
            }
        } else if model.tryEndedEarly {
            StepTitle(title: OnboardingText.TryNow.endedTitle, detail: OnboardingText.TryNow.endedBody)
            PrimaryButton(title: OnboardingText.continueLabel) { model.finishTryNow() }
        } else if model.tryPreset == .started {
            // A focus lock was already running, and its end time didn't come.
            StepTitle(title: OnboardingText.TryNow.locked, detail: OnboardingText.TryNow.running)
            PrimaryButton(title: OnboardingText.continueLabel) { model.finishTryNow() }
            SecondaryButton(title: OnboardingText.TryNow.endEarly) { model.endTryNowEarly() }
        } else {
            StepTitle(title: OnboardingText.TryNow.title, detail: OnboardingText.TryNow.body)
            Picker(OnboardingText.TryNow.duration, selection: $model.tryMinutes) {
                ForEach([30, 45, 60], id: \.self) { minutes in
                    Text(OnboardingText.duration(minutes: minutes)).tag(minutes)
                }
            }
            .pickerStyle(.segmented)
            if model.tryFailed {
                Text(OnboardingText.TryNow.failed).foregroundStyle(Palette.alert).font(.footnote)
            }
            PrimaryButton(title: OnboardingText.TryNow.start(OnboardingText.duration(minutes: model.tryMinutes)), disabled: model.tryStarting) {
                model.startTryNow()
            }
            SecondaryButton(title: OnboardingText.notNow) { model.finishTryNow() }.disabled(model.tryStarting)
        }
    }
}

// MARK: - Presentation

/// Shows the native onboarding full screen over the app. Called at launch
/// when a first run is due (`FirstRunLaunch`, once the backup check says
/// onboarding may start) and for a replay from settings.
@MainActor
enum NativeOnboardingPresenter {
    private static weak var current: UIViewController?

    /// On screen, or on its way there.
    static var isPresented: Bool { current != nil }

    /// `completion` says whether it is on screen: false if iOS refused to present it.
    static func present(mode: OnboardingMode, from presenter: UIViewController, completion: @escaping (Bool) -> Void = { _ in }) {
        guard current == nil else { return completion(true) }
        let model = NativeOnboardingModel(mode: mode)
        let host = UIHostingController(rootView: NativeOnboardingView(model: model))
        host.modalPresentationStyle = .fullScreen
        host.isModalInPresentation = true
        model.presenter = host
        model.onClose = { [weak host] then in
            current = nil
            ReviewPrompter.shared.setOnboardingOpen(false)
            guard let host else {
                then()
                DismissReasonPresenter.shared.presentPendingIfDue()
                return
            }
            host.dismiss(animated: true) {
                then()
                // A dismiss-reason question that waited behind the onboarding is asked for now that it is gone, as after the weekly report. Asked for before, it was presented from the onboarding still on screen and went with it, back to the next foreground (the final audit's F7).
                DismissReasonPresenter.shared.presentPendingIfDue()
            }
        }
        current = host
        // Over whatever the app has on screen (an alert, a sheet).
        var top = presenter
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        var answered = false
        let answer: (Bool) -> Void = { shown in
            guard !answered else { return }
            answered = true
            if shown {
                ReviewPrompter.shared.setOnboardingOpen(true)
            } else {
                current = nil
            }
            completion(shown)
        }
        top.present(host, animated: true) {
            answer(host.presentingViewController != nil)
        }
        // UIKit sets this at once when it accepts; a refusal (another
        // presentation under way) may never call the completion above.
        if top.presentedViewController !== host { answer(false) }
    }
}

// MARK: - The end of a first run (P3-02b)

/// What follows a first run, natively: `FirstRunCompletion` with the live Screen Time readings, then the landing tab or the routine builder.
@MainActor
enum FirstRunFinish {
    /// `onboarding_completed`'s live readings, as the web layer read them at the end: the authorization, whether apps are chosen, and the blocking switch (`tl_screentime_enabled`, `BlockerWriters`' to write).
    static func liveStatus() -> FirstRunCompletion.Status {
        #if canImport(FamilyControls)
        let screenTime = ScreenTimeAccess.authorization
        let appsSelected = ScreenTimeAccess.mainSelectionCount > 0
        #else
        let screenTime = "unavailable"
        let appsSelected = false
        #endif
        return FirstRunCompletion.Status(screenTime: screenTime, appsSelected: appsSelected, blockingOn: PersistedStore.shared.value(Bool.self, for: .screenTimeEnabled) ?? false)
    }

    /// The event and the flags, now.
    static func complete(_ result: FirstRunCompletion.Result) -> FirstRunCompletion.Next {
        FirstRunCompletion.complete(result, status: liveStatus())
    }

    /// Ali's call of 2026-12-11, in place of D11's "no paywall at the end of first-run setup": a first run that
    /// finished offers Premium once, as the user leaves the onboarding with their plan fresh. It can be closed, and the
    /// app then goes on as before. The source is `onboarding`, the name the 1.0 builds used for the same moment, so
    /// funnels compare across versions. The trigger is `proactive`, so no dismiss-reason question follows it. The
    /// first-unlock offer stays. A subscriber, a store that has not answered yet, or a cover that cannot be shown goes
    /// straight to what follows.
    static func offerThenFollow(_ next: FirstRunCompletion.Next) {
        // Not before RevenueCat has answered: a subscriber who reinstalled reads as free until then and would see the cover flash (review 6298932591, note 2). A fresh install's onboarding takes long enough that it has almost always answered.
        guard next != .alreadyDone, PurchaseService.shared.answered else { return follow(next) }
        let payload: [String: Any] = ["source": "onboarding", "trigger": "proactive", "throttled": 0, "sessionViews": 0]
        let request = PaywallModel.Request(payload: payload)
        var resolution: PaywallActions.Resolution?
        PaywallPresenter.present(payload: payload, from: NativeRouter.shell, onShown: { shown in
            if !shown { follow(next) }
        }, onGone: {
            MainActor.assumeIsolated {
                if let request, let resolution {
                    DismissReasonPresenter.shared.afterDismiss(request: request, resolution: resolution)
                }
                follow(next)
            }
        }, completion: { outcome in
            resolution = outcome
        })
    }

    /// Once the onboarding is off screen: the landing tab, or the routine builder, which keeps `onboardingVisible` true (`TasksEnvironment`) so the first-unlock offer and the day-7 report hold back until it closes.
    static func follow(_ next: FirstRunCompletion.Next) {
        switch next {
        case .land(let tab):
            ShellModel.shared.navigate(to: tab)
        case .starter:
            StarterPresenter.present()
        case .stay, .alreadyDone:
            break
        }
    }
}

/// Shows the first-run routine builder (`StarterScreen`, P3-02b) full screen over the shell: in place of the web `StarterSetup`, after a first run without a first item.
@MainActor
enum StarterPresenter {
    /// On screen, or on its way there.
    private(set) static var isPresented = false
    /// A builder whose presentation was refused (a cover was up): due at the next foreground, as long as the first run still asks for it (`presentIfDue`). In memory only: a kill drops it, as it dropped the builder before (review 6215581983, note 5).
    private static var due = false

    static func present() {
        guard !isPresented else { return }
        isPresented = true
        // Its tick and success haptics go through the app's one haptics, as the tabs' do (the final audit's F20).
        let model = StarterModel(questions: StarterText.questions, isPremium: { PurchaseService.shared.isPremium }, haptics: TasksEnvironment.haptics)
        weak var shown: UIViewController?
        let done: @MainActor () -> Void = {
            // `finishStarter`: the flag, then the landing tab once the dailies are there.
            let tab = FirstRunCompletion.finishStarter()
            isPresented = false
            ReviewPrompter.shared.setOnboardingOpen(false)
            guard let host = shown else {
                DismissReasonPresenter.shared.presentPendingIfDue()
                return
            }
            // The router is told first, so that the question below can be presented; it waits for the builder's dismissal to be over (the final audit's F7).
            NativeRouter.didDismiss(host)
            host.dismiss(animated: true) {
                DismissReasonPresenter.shared.presentPendingIfDue()
            }
            if let tab { ShellModel.shared.navigate(to: tab) }
        }
        let host = UIHostingController(rootView: StarterScreen(model: model, onDone: done).environment(\.wideLayout, UIDevice.current.userInterfaceIdiom == .pad))
        host.modalPresentationStyle = .fullScreen
        host.isModalInPresentation = true
        shown = host
        NativeRouter.present(host, from: NativeRouter.shell) { presented in
            guard !presented else {
                // On screen, however it came here: nothing is due any more.
                due = false
                ReviewPrompter.shared.setOnboardingOpen(true)
                return
            }
            // Another cover is up: no builder this time, and nothing recorded (`tl_starter_done` stays unset). It is due at the next foreground.
            isPresented = false
            due = true
        }
    }

    /// The app came to the foreground: a builder that was refused is presented now, while the first run still asks for it. That rule is restated here from `FirstRunCompletion.complete` (`tl_onboarded` set, `tl_starter_done` not set and no daily) and must be kept in step with it — a kit call would be the cleaner shape, but it is documented, not wired (review 6236089994, finding 5). A cover up or the onboarding wait as they do for a first presentation: the builder stays due. The first run no longer asking for it clears the debt, so a builder is never shown that the user was not owed.
    static func presentIfDue() {
        guard due else { return }
        guard !isPresented else { return }
        let store = PersistedStore.shared
        let dailies = store.list(Daily.self, for: .dailies).map { $0.items.count + $0.unreadableCount } ?? 0
        let wanted = FirstRunFlags.read(.onboarded, in: store) == true
            && !(FirstRunFlags.read(.starterDone, in: store) ?? false)
            && dailies == 0
        guard wanted else {
            due = false
            return
        }
        present()
    }
}
