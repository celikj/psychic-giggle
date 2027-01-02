import SwiftUI
import UIKit

public struct EarlyStops: Codable, Equatable, Sendable {
    public var date: String
    public var count: Int

    public init(date: String, count: Int) {
        self.date = date
        self.count = count
    }
}

public enum EarlyStopRules {
    public static let waits = [15, 30, 60, 120, 300]
    public static let longestHeldMinutes = 23 * 60

    public static func stops(_ record: EarlyStops?, on today: String) -> Int {
        guard let record, record.date == today else { return 0 }
        return max(0, record.count)
    }

    public static func wait(after stops: Int) -> Int {
        waits[min(max(0, stops), waits.count - 1)]
    }

    public static func leavesAGap(_ block: ScheduledBlock) -> Bool {
        let length = SleepRules.minutes(bedtime: block.startTime, wake: block.endTime)
        return length > 0 && length <= longestHeldMinutes
    }

    public static func weakenedBlock(_ action: BlockerRules.ScheduleAction) -> String? {
        switch action {
        case let .toggle(id), let .delete(id): return id
        case let .edit(id, _): return id
        case let .snooze(id, snooze): return snooze == nil ? nil : id
        case .add: return nil
        }
    }

    public static func onlyTightens(_ old: SleepSettings, _ new: SleepSettings) -> Bool {
        new.enabled && new.bedtime == old.bedtime && new.wake == old.wake && (new.level == old.level || new.level == .allNight)
    }
}

public enum EarlyStop: Equatable {
    case schedule(BlockerRules.ScheduleAction)
    case sleep(SleepSettings, label: String)
    case focus
    case lockSwitch
    case calendar

    var name: String {
        switch self {
        case .schedule: return "schedule"
        case .sleep: return "sleep"
        case .focus: return "focus"
        case .lockSwitch: return "switch"
        case .calendar: return "calendar"
        }
    }
}

enum EarlyStopText {
    static let endNow = String(localized: "early_stop.end", defaultValue: "End the lock")
    static let longerEachTime = String(localized: "early_stop.longer", defaultValue: "The wait gets longer each time you end a lock early today.")
    static let strictHolds = String(localized: "early_stop.strict", defaultValue: "Strict Mode is on, so a lock that is running can't be ended early. An emergency pass still works for scheduled blocks.")
    static let strictLine = String(localized: "early_stop.strict_line", defaultValue: "Active: running locks can't be ended early")
    static let strictAlso = String(localized: "early_stop.strict_also", defaultValue: "Scheduled blocks and focus sessions that are running can't be ended early either.")

    static let windDown = String(localized: "sleep_level.wind_down", defaultValue: "Wind down")
    static let windDownDetail = String(localized: "sleep_level.wind_down.detail", defaultValue: "You can end it early, after a wait.")
    static let allNight = String(localized: "sleep_level.all_night", defaultValue: "All night")
    static let allNightDetail = String(localized: "sleep_level.all_night.detail", defaultValue: "It holds until wake-up. Only an emergency pass opens your apps.")
    static func nightLocked(_ time: String) -> String {
        String(localized: "sleep_level.locked", defaultValue: "Locked until \(time). You can change it once the night is over.")
    }

    static let passcodeRow = String(localized: "passcode.row", defaultValue: "Protect Screen Time access")
    static let passcodeRowDetail = String(localized: "passcode.row.detail", defaultValue: "Have iOS ask for a passcode before it is turned off")
    static let passcodeIntro = String(localized: "passcode.intro", defaultValue: "Turning off Screen Time access in iOS Settings ends every lock. A Screen Time passcode protects that setting, and only that setting.")
    static let passcodeSteps = [
        String(localized: "passcode.step.open", defaultValue: "Open the Settings app and tap Screen Time."),
        String(localized: "passcode.step.lock", defaultValue: "Tap Lock Screen Time Settings."),
        String(localized: "passcode.step.friend", defaultValue: "Let someone you trust choose the four digits, so you don't know them."),
        String(localized: "passcode.step.recovery", defaultValue: "If iOS asks for an Apple Account for recovery, let them use theirs."),
    ]
    static let passcodeAfter = String(localized: "passcode.after", defaultValue: "From then on, iOS asks for this passcode before access can be turned off.")
    static let passcodeOldSystem = String(localized: "passcode.old_system", defaultValue: "This needs iOS 26.4 or later. On your version, Face ID or the iPhone's own passcode gets around it, so update iOS first.")
}

struct SleepLevelPicker: View {
    let level: SleepLevel
    let pick: (SleepLevel) -> Void

    var body: some View {
        VStack(spacing: 8) {
            row(.windDown, EarlyStopText.windDown, EarlyStopText.windDownDetail)
            row(.allNight, EarlyStopText.allNight, EarlyStopText.allNightDetail)
        }
    }

    private func row(_ value: SleepLevel, _ title: String, _ detail: String) -> some View {
        let chosen = level == value
        return Button {
            guard !chosen else { return }
            Haptic.selection()
            pick(value)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                AppIcon.image(chosen ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(chosen ? AnyShapeStyle(Palette.purple) : AnyShapeStyle(Palette.textTertiary))
                    .accessibilityHidden(true)
            }
            .padding(12)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct PasscodeCard: View {
    var body: some View {
        HStack(spacing: 12) {
            AppIcon.image("lock.shield")
                .font(.title3)
                .foregroundStyle(ItemsTheme.accent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(EarlyStopText.passcodeRow).font(.subheadline.weight(.semibold))
                Text(EarlyStopText.passcodeRowDetail).font(.caption).foregroundStyle(Palette.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            AppIcon.image("chevron.right")
                .font(.caption2)
                .foregroundStyle(Palette.textSecondary)
                .accessibilityHidden(true)
        }
        .padding(16)
        .background(CardSurface(radius: 20))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

public struct ScreenTimePasscodePage: View {
    let closesTheDoor: Bool
    @Environment(\.openURL) private var openURL

    public init(closesTheDoor: Bool = ScreenTimePasscodePage.systemClosesTheDoor) {
        self.closesTheDoor = closesTheDoor
    }

    public static var systemClosesTheDoor: Bool {
        ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 26, minorVersion: 4, patchVersion: 0))
    }

    public var body: some View {
        Form {
            Group {
                Section {
                    Text(EarlyStopText.passcodeIntro)
                        .fixedSize(horizontal: false, vertical: true)
                    if !closesTheDoor {
                        Label(EarlyStopText.passcodeOldSystem, icon: "exclamationmark.triangle")
                            .font(.subheadline)
                            .foregroundStyle(Palette.amber)
                    }
                }
                Section {
                    ForEach(Array(EarlyStopText.passcodeSteps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Text(index + 1, format: .number)
                                .font(.headline)
                                .monospacedDigit()
                                .foregroundStyle(Palette.accentText)
                            Text(step)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } footer: {
                    Text(EarlyStopText.passcodeAfter).foregroundStyle(Palette.textSecondary)
                }
                Section {
                    Button(EngagementText.openSettings) {
                        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                        openURL(url)
                    }
                }
            }
            .listRowBackground(Palette.card)
        }
        .scrollContentBackground(.hidden)
        .readableWidth(nil)
        .background(Palette.groupedPage)
        .navigationTitle(EarlyStopText.passcodeRow)
        .navigationBarTitleDisplayMode(.inline)
    }
}
