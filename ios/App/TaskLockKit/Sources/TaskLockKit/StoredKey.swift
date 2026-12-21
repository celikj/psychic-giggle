/// Every key the app persists in the store Capacitor Preferences used, and
/// what each one holds. The web layer wrote all of them until P2-02b, when
/// `PersistedStore` became the one writer; since P3-08 removed the web layer,
/// native code is the only reader and writer.
///
/// Three groups: the 23 keys the web layer's `usePersisted` hook owned, the 11
/// it wrote to Preferences directly (as the roadmap and ADR 0001 section 2
/// count them), and twelve that are native's alone (`trialReminder` since
/// P2-05b, `day7ReportShown` since P2-06b, `appearance` since P3-10,
/// `ipadTipDismissed` since the iPad layout, `notificationPrefs` since P3-13,
/// `waitingRoom`, `sleep`, `calendar` and `milestones` since P3-14,
/// `uninstallLock` since P3-20, `streakIntroShown` since P3-21,
/// `onboardingProgress` since P3-22, and `trialReminderLead` since P3-23).
/// The names never change (decision D16): a rename would be a migration of
/// every install with nothing to gain. Every key has a fixture of its own
/// under `ios/App/TaskLockKit/Tests/Fixtures/`, which `TaskLockKitTests`
/// checks: a new key needs its case, its model and its fixture.
public enum StoredKey: String, CaseIterable, Hashable {
    // What the user keeps: items, and the state around them.
    case tasks = "tl_tasks"
    case habits = "tl_habits"
    case dailies = "tl_dailies"
    case schedules = "tl_schedules"
    case focus = "tl_focus"
    case strict = "tl_strict"
    case emergencyPass = "tl_emergency_pass"
    case freezesUsed = "tl_freezes_used"
    case freezeMonth = "tl_freeze_month"

    // Blocking and reminders.
    case screenTimeEnabled = "tl_screentime_enabled"
    case notificationsEnabled = "tl_notifications_enabled"
    case notifPrompted = "tl_notif_prompted"
    /// Which kinds of reminder are on (P3-13, `NotificationPreferences`). Native's alone; absent on every install before P3-13, which reads as all on.
    case notificationPrefs = "tl_notification_prefs"
    /// The pause before an emergency pass unlocks (P3-14, `WaitingRoomSettings`). Native's alone; absent reads as on, 30 seconds.
    case waitingRoom = "tl_waiting_room"
    /// The nightly lock (P3-14, `SleepSettings`); its block is in `tl_schedules`. Native's alone.
    case sleep = "tl_sleep"
    /// The calendar lock (P3-14, `CalendarSettings`): the calendars followed and the next windows armed. Native's alone.
    case calendar = "tl_calendar"
    /// The milestones earned, kind to day (P3-14, `MilestoneRules`). Native's alone.
    case milestones = "tl_milestones"
    /// "Prevent uninstall while blocking" (P3-20, `UninstallLock`): JSON `true` when on. Native's alone; absent on every install before P3-20, and absent, `false` or unreadable read as off.
    case uninstallLock = "tl_uninstall_lock"

    // First run and the paywall.
    case onboarded = "tl_onboarded"
    case starterDone = "tl_starter_done"
    case firstUnlockPaywallShown = "tl_first_unlock_paywall_shown"
    /// Written by builds before P1-12. Read only, to tell an old install from a new one.
    case onboardingPaywallShown = "tl_onboarding_paywall_shown"
    case quickstartDailiesHidden = "tl_quickstart_dailies_hidden"
    case quickstartHabitsHidden = "tl_quickstart_habits_hidden"

    // Settings.
    case locale = "tl_locale"
    case shieldTheme = "tl_shield_theme"
    case shieldMessage = "tl_shield_message"
    case lastBackup = "tl_last_backup"
    /// The app's look: `"system"`, `"light"` or `"dark"` (P3-10, `AppearanceChoice`). Native's alone; absent on every install before P3-10, which reads as `system`.
    case appearance = "tl_appearance"

    // Telemetry and diagnostics. Stored on the device only.
    case telemetryOnce = "tl_telemetry_once"
    case focusTelemetry = "tl_focus_telemetry"
    case installDate = "tl_install_date"
    case usageStats = "tl_usage_stats"
    case pageSession = "tl_page_session"
    /// Whether the install's first locking item was the user's own (P1-14). Written once; absent on older installs.
    case firstLocking = "tl_first_locking"

    // The paywall's follow-up question, RevenueCat attributes and the review prompt (P1-17). Absent on installs that last ran 1.1 or earlier.
    /// Exists once the paywall dismiss-reason question was shown; its value is never read.
    case paywallReasonAsked = "tl_paywall_reason_asked"
    case revenueAttributes = "tl_rc_attributes"
    case reviewPrompt = "tl_review_prompt"

    // The native paywall (P2-05b). Native alone writes and reads this one: the
    // scheduler of the day-5 trial reminder (TrialReminderScheduler). The web
    // layer never names it, so it is the one key `src/lib/storedFixtures.test.ts`
    // lists as native-only.
    case trialReminder = "tl_trial_reminder"
    /// How many days before the billing day the trial reminder fires (P3-23, `TrialReminderLead`): a JSON number, 2 or 3. Native alone writes and reads it; absent on every install before P3-23, which reads as 3 (D17).
    case trialReminderLead = "tl_trial_reminder_lead"

    /// The day-7 weekly report was already shown on this install (P2-06b). Native alone writes it, as JSON `true`, the moment before the cover is presented, and alone reads it (`Day7ReportShown`): absent, `false`, `null` or unreadable all read as not shown. "Clear data" removes it with every `tl_` key and re-dates the install, which is how "once per install" holds.
    case day7ReportShown = "tl_day7_report_shown"

    /// The iPad tip ("Use it on your iPhone too") was closed on this install. Native alone writes it, as JSON `true`, and alone reads it (`IPadTip`): absent, `false`, `null` or unreadable all read as not closed, so the tip shows. New with the iPad layout; absent on every earlier install.
    case ipadTipDismissed = "tl_ipad_tip_dismissed"

    /// The streak introduction was shown on this install (P3-21). Native alone writes it, as JSON `true`, the moment before the cover is presented, and alone reads it (`StreakIntroShown`): absent, `false`, `null` or unreadable all read as not shown. Absent on every install before P3-21.
    case streakIntroShown = "tl_streak_intro_shown"

    /// Where an unfinished first run stands (P3-22, `OnboardingProgress`): the screen and the answers, so an interrupted run returns to it. Native alone writes and reads it, and removes it when the run ends. Absent on every install before P3-22 and on every finished first run; absent, unreadable or of another version reads as no run to return to. A backup never holds it.
    case onboardingProgress = "tl_onboarding_progress"

    /// Markers the 1.0.0 release left behind. This build only asks whether they exist.
    case trackAppsSelected = "tl_track_apps_selected"
    case trackAuthorized = "tl_track_authorized"
    case trackFirstLocking = "tl_track_first_locking"

    /// The key as the web layer spells it, without Capacitor's prefix.
    public var rawKey: String { rawValue }

    /// True for the three keys only the 1.0.0 release wrote. Their value is never read; that they exist says the install is older than this build.
    public var isLegacyMarker: Bool {
        switch self {
        case .trackAppsSelected, .trackAuthorized, .trackFirstLocking: return true
        default: return false
        }
    }
}
