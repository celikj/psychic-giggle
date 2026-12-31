import SwiftUI
import UIKit
import WidgetKit

struct WidgetPalette {
    let accent: Color
    let peek: UIColor
    let background: Color
    let text: Color
    let textMuted: Color
    let onAccent: Color

    private static let accentDark = UIColor(red: 0xFF / 255, green: 0x6B / 255, blue: 0x7D / 255, alpha: 1)
    private static let peekDark = UIColor(red: 0xE5 / 255, green: 0x30 / 255, blue: 0x4C / 255, alpha: 1)
    private static let accentLight = UIColor(red: 0xD4 / 255, green: 0x21 / 255, blue: 0x3D / 255, alpha: 1)
    private static let onAccentDark = UIColor(red: 0x1E / 255, green: 0x0A / 255, blue: 0x11 / 255, alpha: 1)
    private static let backgroundDark = UIColor(red: 0x12 / 255, green: 0x10 / 255, blue: 0x0F / 255, alpha: 1)
    private static let backgroundLight = UIColor.white
    private static let textDark = UIColor.white
    private static let textLight = UIColor(red: 28 / 255, green: 27 / 255, blue: 31 / 255, alpha: 1)
    private static let textMutedDark = UIColor.white.withAlphaComponent(0.45)
    private static let textMutedLight = UIColor(red: 0x5E / 255, green: 0x53 / 255, blue: 0x55 / 255, alpha: 1)

    init(forcing scheme: ColorScheme?) {
        func pickColor(_ dark: UIColor, _ light: UIColor) -> UIColor {
            switch scheme {
            case .dark?: return dark
            case .light?: return light
            default: return UIColor { $0.userInterfaceStyle == .dark ? dark : light }
            }
        }
        func pick(_ dark: UIColor, _ light: UIColor) -> Color { Color(uiColor: pickColor(dark, light)) }
        peek = pickColor(Self.peekDark, Self.accentLight)
        accent = pick(Self.accentDark, Self.accentLight)
        background = pick(Self.backgroundDark, Self.backgroundLight)
        text = pick(Self.textDark, Self.textLight)
        textMuted = pick(Self.textMutedDark, Self.textMutedLight)
        onAccent = pick(Self.onAccentDark, .white)
    }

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
    var appearance: WidgetAppearance = .system
    var wear = LockWear.nothing
}

struct LockWidgetModel {
    enum Phase {
        case locked
        case unlocked
        case noLocksToday
        case unknown
    }

    struct NextItem {
        let id: String
        let title: String
        let needsProof: Bool
        let startsAt: String?
    }

    let phase: Phase
    let gatingLeft: Int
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

        guard !items.isEmpty else {
            guard let state = state, state.date == today else {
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

    static let snapshotAgendaDays = 8

    static func snapshotCoversToday(_ snapshot: ShieldSnapshot?, now: Date, calendar: Calendar) -> Bool {
        guard let written = snapshot?.writtenAt.flatMap(parseTimestamp) else { return false }
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: written),
            to: calendar.startOfDay(for: now)
        ).day ?? -1
        guard days >= 1, let lastCovered = lastDaySurelyCovered(writtenAt: written) else { return false }
        return TaskLockShared.localDateString(now) <= lastCovered
    }

    private static let westernmostZone = TimeZone(secondsFromGMT: -12 * 3600)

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

    private static func minutes(_ time: String?) -> Int? {
        guard let time = time, let parts = TaskLockShared.hourMinute(from: time) else { return nil }
        return parts.hour * 60 + parts.minute
    }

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
        let snapshot = TaskLockShared.loadShieldSnapshot()
        let today = TaskLockShared.localDateString(date)
        return LockEntry(
            date: date,
            model: LockWidgetModel.make(state: TaskLockShared.loadWidgetState(), snapshot: snapshot, now: date),
            appearance: WidgetAppearance.load(),
            wear: .worn(streak: snapshot?.days?[today]?.streak ?? 0, hat: snapshot?.hat.flatMap(PeekHat.init(rawValue:)), on: today)
        )
    }

    private static func date(_ time: String, on now: Date) -> Date? {
        guard let parts = TaskLockShared.hourMinute(from: time) else { return nil }
        return Calendar.current.date(bySettingHour: parts.hour, minute: parts.minute, second: 0, of: now)
    }
}

struct TaskLockWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.showsWidgetContainerBackground) private var showsContainerBackground
    var entry: LockEntry

    private var forcedScheme: ColorScheme? {
        WidgetPalette.forcedScheme(for: entry.appearance, family: family, renderingMode: renderingMode, showsContainerBackground: showsContainerBackground)
    }

    private var palette: WidgetPalette { WidgetPalette(forcing: forcedScheme) }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .environment(\.colorScheme, forcedScheme ?? systemScheme)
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
                        .minimumScaleFactor(0.7)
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
            .lineLimit(iconAboveTitle ? 2 : 1)
            .minimumScaleFactor(0.7)
        let symbol = lock(size: iconAboveTitle ? 36 : 28, status: status)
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

    @ViewBuilder
    private func lock(size: CGFloat, status: LockWidgetModel.Status) -> some View {
        if renderingMode == .fullColor {
            PeekFigure(size: size, mood: entry.model.mood, wear: entry.wear, colors: PeekColors(body: palette.peek))
                .accessibilityHidden(true)
        } else {
            Image(systemName: status.icon)
                .font(.system(size: size * 0.75, weight: .bold))
                .foregroundColor(status.tint)
        }
    }

    private func homeDoneButton(_ next: LockWidgetModel.NextItem) -> some View {
        Button(intent: MarkLockingItemDoneIntent(itemId: next.id)) {
            HStack(spacing: 6) {
                Image(systemName: next.needsProof ? "barcode.viewfinder" : "checkmark")
                Text(next.needsProof ? String(localized: "Scan to finish") : String(localized: "Done"))
            }
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(renderingMode == .fullColor ? palette.onAccent : nil)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(palette.accent)
    }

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

private extension LockWidgetModel {
    struct Status {
        let icon: String
        let tint: Color
        let title: String
        let subtitle: String
    }

    var mood: LockMood {
        switch phase {
        case .locked: return .of(itemsLeft: max(1, gatingLeft))
        case .unlocked, .noLocksToday: return .open
        case .unknown: return .asleep
        }
    }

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

    private var nextStart: String? {
        upcomingStarts.first.flatMap(LockWidgetModel.clockText)
    }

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

    func heading(for next: NextItem) -> String {
        if let startsAt = next.startsAt, let time = LockWidgetModel.clockText(startsAt) {
            return String(format: String(localized: "Starts at %@"), locale: .current, time)
        }
        return String(localized: "Up next")
    }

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
