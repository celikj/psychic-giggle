import ActivityKit
import SwiftUI
import WidgetKit

/// The Live Activity's look (`LockCountdownAttributes`, written by the app's
/// `LockCountdownDriver`): what runs, and a countdown to its end, on the Lock
/// Screen and in the Dynamic Island. The countdown is the system's own timer
/// text, so it keeps moving with the app closed; past its end the activity is
/// stale and says it ended.
struct LockCountdownLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LockCountdownAttributes.self) { context in
            LockCountdownBanner(state: context.state, isStale: context.isStale)
                .padding(16)
                .activityBackgroundTint(Color.black.opacity(0.75))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: LockCountdownText.icon(context.state.kind))
                        .font(.title2)
                        .foregroundStyle(LockCountdownText.tint(context.state.kind))
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LockCountdownTimer(endsAt: context.state.endsAt, isStale: context.isStale)
                        .font(.title2.monospacedDigit().weight(.semibold))
                        .frame(maxWidth: 90, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LockCountdownText.title(context.state.kind)).font(.headline)
                        Text(LockCountdownText.detail(context.state.kind)).font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Image(systemName: LockCountdownText.icon(context.state.kind))
                    .foregroundStyle(LockCountdownText.tint(context.state.kind))
            } compactTrailing: {
                LockCountdownTimer(endsAt: context.state.endsAt, isStale: context.isStale)
                    .monospacedDigit()
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: LockCountdownText.icon(context.state.kind))
                    .foregroundStyle(LockCountdownText.tint(context.state.kind))
            }
        }
    }
}

/// The Lock Screen banner: icon, what runs, and the countdown.
private struct LockCountdownBanner: View {
    let state: LockCountdownAttributes.ContentState
    let isStale: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: LockCountdownText.icon(state.kind))
                .font(.title)
                .foregroundStyle(LockCountdownText.tint(state.kind))
            VStack(alignment: .leading, spacing: 2) {
                Text(LockCountdownText.title(state.kind)).font(.headline).foregroundStyle(.white)
                Text(LockCountdownText.detail(state.kind)).font(.caption).foregroundStyle(.white.opacity(0.7))
            }
            Spacer(minLength: 8)
            LockCountdownTimer(endsAt: state.endsAt, isStale: isStale)
                .font(.title.monospacedDigit().weight(.semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110, alignment: .trailing)
        }
    }
}

/// The countdown to `endsAt`, or "Ended" once it is past.
private struct LockCountdownTimer: View {
    let endsAt: Date
    let isStale: Bool

    var body: some View {
        if isStale || endsAt <= Date() {
            Text(String(localized: "Ended"))
        } else {
            Text(timerInterval: Date()...endsAt, countsDown: true)
        }
    }
}

/// The activity's copy and symbols. The copy is in the widget's String Catalog.
enum LockCountdownText {
    static func title(_ kind: LockCountdownAttributes.Kind) -> String {
        switch kind {
        case .focus: return String(localized: "Focus session")
        case .emergencyPass: return String(localized: "Emergency pass")
        }
    }

    static func detail(_ kind: LockCountdownAttributes.Kind) -> String {
        switch kind {
        case .focus: return String(localized: "Your focus apps stay blocked until the timer ends.")
        case .emergencyPass: return String(localized: "Your apps lock again when the timer ends.")
        }
    }

    static func icon(_ kind: LockCountdownAttributes.Kind) -> String {
        switch kind {
        case .focus: return "scope"
        case .emergencyPass: return "lifepreserver"
        }
    }

    static func tint(_ kind: LockCountdownAttributes.Kind) -> Color {
        switch kind {
        case .focus: return Color(red: 1.0, green: 0.42, blue: 0.208)
        case .emergencyPass: return .yellow
        }
    }
}
