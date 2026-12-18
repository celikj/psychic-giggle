import SwiftUI
import UIKit
import WidgetKit

/// Home screen and Lock Screen widgets showing TaskLock's lock state: how many
/// locking items stand between the user and their apps, which one is next, and
/// a button that marks that one done (roadmap P1-05).
///
/// The extension runs no app logic and links no Screen Time framework (PR
/// #18). Everything it shows comes from the App Group: the widget state
/// (TaskLockShared.swift) and the shield snapshot (ShieldSnapshot.swift),
/// both written by the app's `ShieldCoordinator`. The shield reads the same
/// snapshot, so both name the same next item.

// The widget's colours, in Light and in Dark (P3-10). Dark: exactly the
// colours it always had. Light: the light values of the app's palette
// (TaskLockKit's Palette.swift: the accent #D9480F, the secondary text
// #5C5B62) on white. The extension does not link TaskLockKit, so the few
// values are named here.
//
// Which of the two it draws follows the app's Appearance setting (P3-10b),
// mirrored into the App Group as `WidgetAppearance` (TaskLockShared.swift):
// System follows the iPhone's Light or Dark Mode, as the widget always did;
// Light or Dark draws that one, whatever the iPhone's mode. Only a home
// screen widget drawn in full colour is forced: on the Lock Screen and in the
// tinted or clear home screen styles the system renders the widget itself
// (`widgetRenderingMode` is not `.fullColor`), and those stay the system's.
//
// Named `WidgetPalette` and `tl…` so nothing collides with View's own
// `background`/`accentColor` members inside view bodies.
struct WidgetPalette {
    let accent: Color
    let background: Color
    /// The title and the status heading.
    let text: Color
    /// The heading over the next item and the status line under it.
    let textMuted: Color

    private static let accentDark = UIColor(red: 1.0, green: 0.42, blue: 0.208, alpha: 1) // #FF6B35
    private static let accentLight = UIColor(red: 217 / 255, green: 72 / 255, blue: 15 / 255, alpha: 1) // #D9480F
    private static let backgroundDark = UIColor(red: 0.04, green: 0.04, blue: 0.06, alpha: 1) // #0A0A0F
    private static let backgroundLight = UIColor.white
    private static let textDark = UIColor.white
    private static let textLight = UIColor(red: 28 / 255, green: 27 / 255, blue: 31 / 255, alpha: 1) // #1C1B1F
    private static let textMutedDark = UIColor.white.withAlphaComponent(0.45)
    private static let textMutedLight = UIColor(red: 92 / 255, green: 91 / 255, blue: 98 / 255, alpha: 1) // #5C5B62

    /// The colours for `scheme`: fixed ones when a scheme is forced, colours
    /// that follow the system's Light or Dark Mode when it is nil.
    init(forcing scheme: ColorScheme?) {
        func pick(_ dark: UIColor, _ light: UIColor) -> Color {
            switch scheme {
            case .dark?: return Color(uiColor: dark)
            case .light?: return Color(uiColor: light)
            default: return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
            }
        }
        accent = pick(Self.accentDark, Self.accentLight)
        background = pick(Self.backgroundDark, Self.backgroundLight)
        text = pick(Self.textDark, Self.textLight)
        textMuted = pick(Self.textMutedDark, Self.textMutedLight)
    }

    /// The scheme a widget is forced into: the app's choice, but only on the
    /// home screen in full colour. Nil follows the system. StandBy also draws
    /// home-screen families in full colour, but removes the container
    /// background and puts the widget on black: forcing Light there would draw
    /// near-black text on black, so without its background the widget follows
    /// the system (StandBy is dark).
    static func forcedScheme(
        for appearance: WidgetAppearance,
        family: WidgetFamily,
        renderingMode: WidgetRenderingMode,
        showsContainerBackground: Bool = true
    ) -> ColorScheme? {
        guard renderingMode == .fullColor, showsContainerBackground else { return nil }
        switch family {
        case .systemSmall, .systemMedium, .systemLarge, .systemExtraLarge: break
        default: return nil
        }
        switch appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct LockEntry: TimelineEntry {
    let date: Date
    let model: LockWidgetModel
    /// The app's Appearance setting, as the app mirrored it (P3-10b).
    var appearance: WidgetAppearance = .system
}

/// The lock state at one moment, built only from what the app last wrote to
/// the App Group. It mirrors the web build's computeLockState
/// (src/lib/storeLogic.ts, in git history): a locking to-do gates all day, a
/// timed locking daily from its start time.
///
/// The shield snapshot covers today and the coming week, so the state is
/// right for a new day before the app has been opened in it.
struct LockWidgetModel {
    enum Phase {
        /// Locking items gate apps now.
        case locked
        /// Nothing gates now.
        case unlocked
        /// Nothing gates now and nothing was scheduled to: no locking item today.
        case noLocksToday
        /// Nothing is known about today: the app has not written it. Open it to sync.
        case unknown
    }

    /// The item the Done button acts on.
    struct NextItem {
        let id: String
        let title: String
        /// A daily that needs a barcode scan to check off. The button opens
        /// the app's scanner for it instead of marking it done.
        let needsProof: Bool
        /// "HH:MM" this item starts gating at, when that is still ahead.
        let startsAt: String?
    }

    let phase: Phase
    /// Locking items gating apps right now.
    let gatingLeft: Int
    /// "HH:MM" start times still ahead today, earliest first.
    let upcomingStarts: [String]
    let next: NextItem?

    static func make(
        state: TaskLockWidgetState?,
        snapshot: ShieldSnapshot?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> LockWidgetModel {
        let today = TaskLockShared.localDateString(now)
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        let nowMinutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let items = (snapshot?.days?[today]?.items ?? []).filter {
            !($0.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        // The snapshot has today's open locking items: they decide. A
        // widget state written before today would only count yesterday's.
        guard !items.isEmpty else {
            guard let state = state, state.date == today else {
                // No widget state for today, but a snapshot from an earlier
                // day whose agenda reaches today and lists nothing for it:
                // nothing locks today, so say that instead of "open to sync".
                if (snapshot?.days?[today]?.items ?? []).isEmpty,
                   snapshotCoversToday(snapshot, now: now, calendar: calendar) {
                    return LockWidgetModel(phase: .noLocksToday, gatingLeft: 0, upcomingStarts: [], next: nil)
                }
                return LockWidgetModel(phase: .unknown, gatingLeft: 0, upcomingStarts: [], next: nil)
            }
            let left = max(0, state.lockingLeft)
            return LockWidgetModel(
                phase: state.allLockingDone ? (state.hasLockingToday ? .unlocked : .noLocksToday) : .locked,
                gatingLeft: left,
                upcomingStarts: [],
                next: nil
            )
        }

        var gatingLeft = 0
        var upcoming: [Int] = []
        for item in items {
            guard let from = item.from, let start = TaskLockShared.hourMinute(from: from) else {
                gatingLeft += 1
                continue
            }
            let startMinutes = start.hour * 60 + start.minute
            if startMinutes <= nowMinutes {
                gatingLeft += 1
            } else {
                upcoming.append(startMinutes)
            }
        }

        return LockWidgetModel(
            phase: gatingLeft > 0 ? .locked : .unlocked,
            gatingLeft: gatingLeft,
            upcomingStarts: upcoming.sorted().map(Self.clock),
            next: nextItem(in: items, nowMinutes: nowMinutes)
        )
    }

    /// Days the snapshot's agenda covers, from the day it was written:
    /// `ShieldSnapshotBuilder.agendaDays` in the kit (the web build's
    /// SHIELD_AGENDA_DAYS).
    static let snapshotAgendaDays = 8

    /// Whether `snapshot` was written on an earlier day and its agenda still
    /// reaches today. Each covered day with open locking items has an entry;
    /// a day without one, or with an empty list, had nothing to lock. A
    /// snapshot written today is left out: an empty list then may also mean
    /// everything is done, which only the widget state can tell.
    ///
    /// Today's key is the device's local date, as the monitor and the shield
    /// use it. The agenda's keys, though, start from the app's local date
    /// when it wrote, and the device may have changed time zone since (e.g.
    /// flown east). So the upper bound is the last day the agenda covers
    /// whatever zone it was written in (`lastDaySurelyCovered`). Past it, the
    /// widget says "open the app to sync" rather than "No locks today".
    static func snapshotCoversToday(_ snapshot: ShieldSnapshot?, now: Date, calendar: Calendar) -> Bool {
        guard let written = snapshot?.writtenAt.flatMap(parseTimestamp) else { return false }
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: written),
            to: calendar.startOfDay(for: now)
        ).day ?? -1
        guard days >= 1, let lastCovered = lastDaySurelyCovered(writtenAt: written) else { return false }
        // Both are "yyyy-MM-dd", so string order is date order.
        return TaskLockShared.localDateString(now) <= lastCovered
    }

    /// The westernmost UTC offset in use (UTC-12). No zone's local date of an
    /// instant is earlier than this zone's.
    private static let westernmostZone = TimeZone(secondsFromGMT: -12 * 3600)

    /// The last agenda day ("yyyy-MM-dd") a snapshot written at `writtenAt`
    /// covers in any time zone: its first key is the writer's local date, at
    /// the earliest the date in UTC-12, and it runs `snapshotAgendaDays` days.
    /// Never later than the bound in the device's current zone, so this only
    /// ever turns "No locks today" into "open the app to sync".
    static func lastDaySurelyCovered(writtenAt: Date) -> String? {
        guard let zone = westernmostZone else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard let last = calendar.date(byAdding: .day, value: snapshotAgendaDays - 1, to: writtenAt) else {
            return nil
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = zone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: last)
    }

    /// `writtenAt` as the app writes it (Date.toISOString, with milliseconds).
    private static func parseTimestamp(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }

    private static func clock(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    /// "HH:MM" as minutes past midnight, or nil for anything else.
    private static func minutes(_ time: String?) -> Int? {
        guard let time = time, let parts = TaskLockShared.hourMinute(from: time) else { return nil }
        return parts.hour * 60 + parts.minute
    }

    /// The item the shield names first (the first one gating now), or the
    /// first one still to start when nothing gates yet: a routine can be
    /// finished before it locks anything. Items without an id, from a snapshot
    /// written before the button existed, get no button.
    private static func nextItem(in items: [ShieldSnapshot.Item], nowMinutes: Int) -> NextItem? {
        func isGating(_ item: ShieldSnapshot.Item) -> Bool {
            guard let start = minutes(item.from) else { return true }
            return start <= nowMinutes
        }
        func button(for item: ShieldSnapshot.Item) -> NextItem? {
            guard let id = item.id, !id.isEmpty else { return nil }
            return NextItem(
                id: id,
                title: item.title ?? "",
                needsProof: item.proof == true,
                startsAt: isGating(item) ? nil : item.from
            )
        }
        return items.first(where: isGating).flatMap(button) ?? items.first.flatMap(button)
    }
}

// MARK: - Timeline

struct LockStateProvider: TimelineProvider {
    func placeholder(in context: Context) -> LockEntry {
        LockEntry(
            date: Date(),
            model: LockWidgetModel(
                phase: .locked,
                gatingLeft: 2,
                upcomingStarts: ["21:30"],
                next: LockWidgetModel.NextItem(id: "preview", title: String(localized: "Send the invoice"), needsProof: false, startsAt: nil)
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (LockEntry) -> Void) {
        completion(Self.entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LockEntry>) -> Void) {
        let now = Date()
        var entries = [Self.entry(at: now)]
        // One entry per start time still ahead, so a timed locking daily
        // changes the widget at its minute with the app closed (a PR #27
        // finding). Midnight ends the timeline: the next one starts from the
        // new day. The app and the monitor reload it whenever the lock changes.
        for time in entries[0].model.upcomingStarts {
            if let date = Self.date(time, on: now), date > now {
                entries.append(Self.entry(at: date))
            }
        }
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now)
        completion(Timeline(entries: entries, policy: .after(midnight)))
    }

    private static func entry(at date: Date) -> LockEntry {
        LockEntry(
            date: date,
            model: LockWidgetModel.make(
                state: TaskLockShared.loadWidgetState(),
                snapshot: TaskLockShared.loadShieldSnapshot(),
                now: date
            ),
            appearance: WidgetAppearance.load()
        )
    }

    /// Today at "HH:MM", in the device's time zone.
    private static func date(_ time: String, on now: Date) -> Date? {
        guard let parts = TaskLockShared.hourMinute(from: time) else { return nil }
        return Calendar.current.date(bySettingHour: parts.hour, minute: parts.minute, second: 0, of: now)
    }
}

// MARK: - Views

struct TaskLockWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.showsWidgetContainerBackground) private var showsContainerBackground
    var entry: LockEntry

    /// The app's Appearance, where it applies (`WidgetPalette.forcedScheme`).
    private var forcedScheme: ColorScheme? {
        WidgetPalette.forcedScheme(for: entry.appearance, family: family, renderingMode: renderingMode, showsContainerBackground: showsContainerBackground)
    }

    private var palette: WidgetPalette { WidgetPalette(forcing: forcedScheme) }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // The system colours inside (the status tints, the button's style) follow the forced scheme too.
            .environment(\.colorScheme, forcedScheme ?? systemScheme)
            // A fixed colour when forced: the container is drawn by the system, outside the environment above.
            .containerBackground(palette.background, for: .widget)
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .systemMedium: medium
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: inline
        default: small
        }
    }

    // ---- Home screen ----

    /// The status, with the Done button across the bottom when there is a next item.
    private var small: some View {
        VStack(alignment: .leading, spacing: 10) {
            homeStatus(iconAboveTitle: false)
            Spacer(minLength: 0)
            if let next = entry.model.next {
                homeDoneButton(next)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    /// The status on the left; on the right, the next item and its button.
    private var medium: some View {
        HStack(alignment: .top, spacing: 14) {
            homeStatus(iconAboveTitle: true)
                .frame(width: 108, alignment: .topLeading)
            if let next = entry.model.next {
                VStack(alignment: .leading, spacing: 5) {
                    Text(entry.model.heading(for: next))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(palette.textMuted)
                        .lineLimit(1)
                    // StandBy shows home screen widgets while the device is
                    // locked: redact the title there like on the Lock Screen.
                    Text(next.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(palette.text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .privacySensitive()
                    Spacer(minLength: 0)
                    homeDoneButton(next)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                Spacer(minLength: 0)
            }
        }
        .padding(14)
    }

    private func homeStatus(iconAboveTitle: Bool) -> some View {
        let status = entry.model.status(accent: palette.accent)
        let heading = Text(status.title)
            .font(.system(size: iconAboveTitle ? 17 : 15, weight: .bold, design: .rounded))
            .foregroundColor(palette.text)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        let symbol = Image(systemName: status.icon)
            .font(.system(size: iconAboveTitle ? 26 : 22, weight: .bold))
            .foregroundColor(status.tint)
        return VStack(alignment: .leading, spacing: iconAboveTitle ? 6 : 4) {
            if iconAboveTitle {
                symbol
                heading
            } else {
                HStack(spacing: 8) {
                    symbol
                    heading
                }
            }
            Text(status.subtitle)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(palette.textMuted)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
    }

    private func homeDoneButton(_ next: LockWidgetModel.NextItem) -> some View {
        Button(intent: MarkLockingItemDoneIntent(itemId: next.id)) {
            HStack(spacing: 6) {
                Image(systemName: next.needsProof ? "barcode.viewfinder" : "checkmark")
                Text(next.needsProof ? String(localized: "Scan to finish") : String(localized: "Done"))
            }
            .font(.system(size: 14, weight: .bold))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(palette.accent)
    }

    // ---- Lock Screen ----

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            switch entry.model.phase {
            case .locked:
                VStack(spacing: -4) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text("\(entry.model.gatingLeft)")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            case .unlocked:
                Image(systemName: "checkmark")
                    .font(.system(size: 24, weight: .bold))
            case .noLocksToday:
                Image(systemName: "lock.open.fill")
                    .font(.system(size: 24, weight: .bold))
            case .unknown:
                Text("…")
                    .font(.system(size: 20, weight: .bold))
            }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: entry.model.status(accent: palette.accent).icon)
                Text(entry.model.status(accent: palette.accent).title)
            }
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            if let next = entry.model.next {
                // The user's own text: redacted on the locked screen when they
                // turned off lock-screen widget data for the app.
                Text(next.title)
                    .font(.subheadline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .privacySensitive()
                HStack(spacing: 6) {
                    Text(entry.model.status(accent: palette.accent).subtitle)
                        .font(.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Button(intent: MarkLockingItemDoneIntent(itemId: next.id)) {
                        Label(next.needsProof ? String(localized: "Scan") : String(localized: "Done"), systemImage: next.needsProof ? "barcode.viewfinder" : "checkmark")
                            .font(.caption.weight(.semibold))
                            .imageScale(.small)
                            .labelStyle(.titleAndIcon)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Text(entry.model.status(accent: palette.accent).subtitle)
                    .font(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
    }

    private var inline: some View {
        Text(Image(systemName: entry.model.status(accent: palette.accent).icon)) + Text(" \(entry.model.inlineText)")
    }
}

// MARK: - Words

private extension LockWidgetModel {
    /// Icon, tint, title and subtitle of the status block on the home screen.
    struct Status {
        let icon: String
        let tint: Color
        let title: String
        let subtitle: String
    }

    /// `accent` is the palette's, so a forced appearance reaches the tint.
    func status(accent: Color) -> Status {
        switch phase {
        case .locked:
            return Status(
                icon: "lock.fill",
                tint: .red,
                title: gatingLeft == 1 ? String(localized: "1 item left") : String(format: String(localized: "%lld items left"), locale: .current, gatingLeft),
                subtitle: String(localized: "to unlock your apps")
            )
        case .unlocked:
            return Status(
                icon: "lock.open.fill",
                tint: .green,
                title: String(localized: "Unlocked"),
                subtitle: nextStart.map { String(format: String(localized: "next lock at %@"), locale: .current, $0) } ?? String(localized: "all locking items done")
            )
        case .noLocksToday:
            return Status(icon: "checkmark.circle.fill", tint: accent, title: String(localized: "No locks today"), subtitle: String(localized: "enjoy your day"))
        case .unknown:
            return Status(icon: "lock.circle", tint: .gray, title: AppBrand.displayName, subtitle: String(localized: "open the app to sync"))
        }
    }

    /// The first start time still ahead, as the device shows a time of day.
    private var nextStart: String? {
        upcomingStarts.first.flatMap(LockWidgetModel.clockText)
    }

    /// One short line for the Lock Screen's inline slot.
    var inlineText: String {
        switch phase {
        case .locked:
            return gatingLeft == 1 ? String(localized: "1 item left to unlock") : String(format: String(localized: "%lld items left to unlock"), locale: .current, gatingLeft)
        case .unlocked:
            return nextStart.map { String(format: String(localized: "Unlocked until %@"), locale: .current, $0) } ?? String(localized: "Unlocked")
        case .noLocksToday:
            return String(localized: "No locks today")
        case .unknown:
            return String(localized: "Open to sync")
        }
    }

    /// The line above the next item on the medium widget.
    func heading(for next: NextItem) -> String {
        if let startsAt = next.startsAt, let time = LockWidgetModel.clockText(startsAt) {
            return String(format: String(localized: "Starts at %@"), locale: .current, time)
        }
        return String(localized: "Up next")
    }

    /// "21:30" as the device shows a time of day.
    static func clockText(_ time: String) -> String? {
        guard let parts = TaskLockShared.hourMinute(from: time),
              let date = Calendar.current.date(bySettingHour: parts.hour, minute: parts.minute, second: 0, of: Date())
        else { return nil }
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: date)
    }
}

struct TaskLockStatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TaskLockStatus", provider: LockStateProvider()) { entry in
            TaskLockWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Lock Status")
        .description("How many locking items stand between you and your apps.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct TaskLockWidgetBundle: WidgetBundle {
    var body: some Widget {
        TaskLockStatusWidget()
        LockCountdownLiveActivity()
    }
}
