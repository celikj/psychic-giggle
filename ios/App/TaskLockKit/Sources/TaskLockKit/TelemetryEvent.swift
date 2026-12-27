import Foundation

/// Every event name the app sends: the Swift half of `TelemetryEvent` in
/// `src/lib/telemetry.ts`. The names never change (ADR 0001, constraint 5), so
/// funnels stay comparable while screens move from React to SwiftUI, and a
/// native screen reports what the React screen it replaces reported.
///
/// `src/lib/__fixtures__/telemetry-events.json` is the list both layers are
/// held to: `TelemetryParityTests` compares it with `allCases` here, and
/// `src/lib/telemetryParity.test.ts` with the TypeScript list. The event table
/// with each event's properties is `docs/telemetry.md`.
public enum TelemetryEvent: String, CaseIterable, Sendable {
    // The activation and monetization funnel (`FUNNEL_EVENTS`), in the order a
    // new user moves through it.
    case onboardingStarted = "onboarding_started"
    case onboardingStepViewed = "onboarding_step_viewed"
    case onboardingSkipped = "onboarding_skipped"
    case screenTimeAuthRequested = "screen_time_auth_requested"
    case screenTimeAuthGranted = "screen_time_auth_granted"
    case screenTimeAuthDenied = "screen_time_auth_denied"
    case screenTimeAuthFailed = "screen_time_auth_failed"
    case screenTimeAppsSelected = "screen_time_apps_selected"
    case screenTimeAppsPickerDismissed = "screen_time_apps_picker_dismissed"
    case blockingEnabled = "blocking_enabled"
    case blockingDisabled = "blocking_disabled"
    case onboardingCompleted = "onboarding_completed"
    case starterSetupCompleted = "starter_setup_completed"
    case starterSetupSkipped = "starter_setup_skipped"
    case firstBlockCreated = "first_block_created"
    case firstShieldApplied = "first_shield_applied"
    case paywallViewed = "paywall_viewed"
    /// A page of the paywall cover seen for the first time on that cover (P3-23): how far people get.
    case paywallPageViewed = "paywall_page_viewed"
    case offeringsUnavailable = "offerings_unavailable"
    case paywallDismissed = "paywall_dismissed"
    case purchaseStarted = "purchase_started"
    case trialStarted = "trial_started"
    case purchaseCompleted = "purchase_completed"
    case purchaseCancelled = "purchase_cancelled"
    case purchasePending = "purchase_pending"
    case purchaseFailed = "purchase_failed"
    case restoreStarted = "restore_started"
    case restoreCompleted = "restore_completed"
    case restoreFailed = "restore_failed"

    // Engagement events that predate the funnel naming; kept for continuity.
    case appLaunched = "appLaunched"
    case addTask = "addTask"
    case completeTask = "completeTask"
    case addHabit = "addHabit"
    case checkoffHabit = "checkoffHabit"
    case addDaily = "addDaily"
    case checkoffDaily = "checkoffDaily"
    case applyFreeze = "applyFreeze"

    // Block screen settings. Never the message text.
    case shieldCustomized = "shield_customized"

    // True opens and closes. Sent by `Telemetry` only.
    case appOpen = "app_open"
    case appBackground = "app_background"

    // Web view reloads (P1-13), from `src/lib/pageSession.ts` only.
    case webviewReloaded = "webview_reloaded"

    // Item lifecycle.
    case itemUnchecked = "item_unchecked"
    case itemEdited = "item_edited"
    case itemDeleted = "item_deleted"
    case itemDeleteUndone = "item_delete_undone"

    // Low-volume feature use.
    case notificationPermissionResult = "notification_permission_result"
    case focusStarted = "focus_started"
    case focusEnded = "focus_ended"
    case scheduledBlockChanged = "scheduled_block_changed"
    case strictModeChanged = "strict_mode_changed"
    case emergencyPassUsed = "emergency_pass_used"
    case widgetMarkDone = "widget_mark_done"
    // The Mac and the iPad: the Mac's "blocking works on iPhone and iPad" notice seen (once per session), and the iPad tip closed.
    case macNoticeViewed = "mac_notice_viewed"
    case ipadTipDismissed = "ipad_tip_dismissed"
    // The engagement pack (P3-14).
    case milestoneEarned = "milestone_earned"
    case sleepLockChanged = "sleep_lock_changed"
    case calendarLockChanged = "calendar_lock_changed"
    case waitingRoomFinished = "waiting_room_finished"
    // P3-20: "Prevent uninstall while blocking" switched.
    case uninstallLockChanged = "uninstall_lock_changed"
    // The streak introduction (P3-21): shown once per install, and closed.
    case streakIntroViewed = "streak_intro_viewed"
    case streakIntroCompleted = "streak_intro_completed"

    // Revenue learning (P1-17), and the weekly report's view (P2-06b): a funnel step before the paywall it opens.
    case paywallDismissReason = "paywall_dismiss_reason"
    case reviewPromptRequested = "review_prompt_requested"
    // P3-20: the star question before the review request, answered or closed.
    case preratingAnswered = "prerating_answered"
    case preratingDismissed = "prerating_dismissed"
    // P3-22: the first run's yes-or-no rating ask, answered or passed.
    case onboardingRatingAnswered = "onboarding_rating_answered"
    case weeklyReportViewed = "weekly_report_viewed"
    // A renewal payment that failed: Settings' banner seen, and its button tapped. `state`: grace or lapsed.
    case billingIssueViewed = "billing_issue_viewed"
    case billingIssueFixTapped = "billing_issue_fix_tapped"

    /// The error's kind and name only, never its message.
    case appError = "app_error"
    // The lock's health and crashes (P3-29): a schedule iOS refused, a shield that is not what it should be, a crash iOS reported.
    case lockScheduleFailed = "lock_schedule_failed"
    case lockOutOfStep = "lock_out_of_step"
    case appCrashed = "app_crashed"

    // iCloud sync: the Settings switch, and a failure by its kind only (`quota`, `account`, `zone`, `write`, `other`).
    case syncEnabled = "sync_enabled"
    case syncDisabled = "sync_disabled"
    case syncError = "sync_error"

    /// The name as the event tables and dashboards spell it.
    public var name: String { rawValue }
}
