public enum StoredKey: String, CaseIterable, Hashable {
    case tasks = "tl_tasks"
    case habits = "tl_habits"
    case dailies = "tl_dailies"
    case schedules = "tl_schedules"
    case focus = "tl_focus"
    case strict = "tl_strict"
    case emergencyPass = "tl_emergency_pass"
    case freezesUsed = "tl_freezes_used"
    case freezeMonth = "tl_freeze_month"

    case screenTimeEnabled = "tl_screentime_enabled"
    case notificationsEnabled = "tl_notifications_enabled"
    case notifPrompted = "tl_notif_prompted"
    case reminderOfferClosed = "tl_reminder_offer_closed"
    case notificationPrefs = "tl_notification_prefs"
    case waitingRoom = "tl_waiting_room"
    case sleep = "tl_sleep"
    case earlyStops = "tl_early_stops"
    case calendar = "tl_calendar"
    case milestones = "tl_milestones"
    case peekHat = "tl_peek_hat"
    case uninstallLock = "tl_uninstall_lock"

    case onboarded = "tl_onboarded"
    case starterDone = "tl_starter_done"
    case firstUnlockPaywallShown = "tl_first_unlock_paywall_shown"
    case onboardingPaywallShown = "tl_onboarding_paywall_shown"
    case quickstartDailiesHidden = "tl_quickstart_dailies_hidden"
    case quickstartHabitsHidden = "tl_quickstart_habits_hidden"

    case locale = "tl_locale"
    case shieldTheme = "tl_shield_theme"
    case shieldMessage = "tl_shield_message"
    case lastBackup = "tl_last_backup"
    case appearance = "tl_appearance"

    case telemetryOnce = "tl_telemetry_once"
    case focusTelemetry = "tl_focus_telemetry"
    case installDate = "tl_install_date"
    case usageStats = "tl_usage_stats"
    case pageSession = "tl_page_session"
    case firstLocking = "tl_first_locking"

    case paywallReasonAsked = "tl_paywall_reason_asked"
    case revenueAttributes = "tl_rc_attributes"
    case reviewPrompt = "tl_review_prompt"

    case paywallGroup = "tl_paywall_group"

    case trialReminder = "tl_trial_reminder"
    case trialReminderLead = "tl_trial_reminder_lead"

    case day7ReportShown = "tl_day7_report_shown"

    case ipadTipDismissed = "tl_ipad_tip_dismissed"

    case streakIntroShown = "tl_streak_intro_shown"

    case onboardingProgress = "tl_onboarding_progress"

    case trackAppsSelected = "tl_track_apps_selected"
    case trackAuthorized = "tl_track_authorized"
    case trackFirstLocking = "tl_track_first_locking"

    public var rawKey: String { rawValue }

    public var isLegacyMarker: Bool {
        switch self {
        case .trackAppsSelected, .trackAuthorized, .trackFirstLocking: return true
        default: return false
        }
    }
}
