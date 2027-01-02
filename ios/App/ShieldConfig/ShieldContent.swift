import Foundation

enum ShieldOffer: String {
    case app
    case notification
    case close

    enum Step: Equatable {
        case openApp
        case notify
        case close
    }

    static var opensApp: Bool {
        if #available(iOS 26.5, *) { return true }
        return false
    }

    static func current(opensApp: Bool = ShieldOffer.opensApp, canNotify: () -> Bool) -> ShieldOffer {
        if opensApp { return .app }
        return canNotify() ? .notification : .close
    }

    static func step(primary: Bool, offered: ShieldOffer?, opensApp: Bool = ShieldOffer.opensApp) -> Step {
        guard primary else { return .close }
        if opensApp { return .openApp }
        return offered == .notification ? .notify : .close
    }
}

enum ShieldContent {

    enum Reason: Equatable {
        case focus(endsAt: Date, openItems: Int)
        case schedule(label: String?, endHour: Int, endMinute: Int, openItems: Int)
        case event(endsAt: Date, openItems: Int)
        case tasks(remaining: Int, next: String?, strict: Bool)
        case unknown
    }

    static func streak(in snapshot: ShieldSnapshot?, now: Date) -> Int {
        snapshot?.days?[TaskLockShared.localDateString(now)]?.streak ?? 0
    }

    struct Copy: Equatable {
        let icon: String
        let title: String
        let subtitle: String
        let button: String
        let secondButton: String?
        let themeId: String?
    }

    static func reason(
        snapshot: ShieldSnapshot?,
        widget: TaskLockWidgetState?,
        now: Date,
        calendar: Calendar = ShieldContent.gregorian()
    ) -> Reason {
        let today = TaskLockShared.localDateString(now)
        let parts = calendar.dateComponents([.hour, .minute, .weekday], from: now)
        let nowMinutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)

        var openItems = 0
        var next: String?
        if let snapshot = snapshot {
            let items = snapshot.days?[today]?.items ?? []
            let gating = items.filter { item in
                guard let from = item.from, let start = TaskLockShared.hourMinute(from: from) else { return true }
                return start.hour * 60 + start.minute <= nowMinutes
            }
            openItems = gating.count
            next = gating
                .compactMap { $0.title?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first(where: { !$0.isEmpty })
        } else if let widget = widget, widget.date == today, !widget.allLockingDone {
            openItems = max(0, widget.lockingLeft)
        }

        if let endsAtMs = snapshot?.focusEndsAt {
            let endsAt = Date(timeIntervalSince1970: endsAtMs / 1000)
            if endsAt > now { return .focus(endsAt: endsAt, openItems: openItems) }
        }

        let nowMs = now.timeIntervalSince1970 * 1000
        if let end = (snapshot?.events ?? []).compactMap({ window -> Double? in
            guard let from = window.from, let to = window.to, from <= nowMs, nowMs < to else { return nil }
            return to
        }).max() {
            return .event(endsAt: Date(timeIntervalSince1970: end / 1000), openItems: openItems)
        }

        let weekday = (parts.weekday ?? 1) - 1
        if let block = activeSchedule(snapshot?.schedules ?? [], weekday: weekday, nowMinutes: nowMinutes) {
            return .schedule(label: block.label, endHour: block.endHour, endMinute: block.endMinute, openItems: openItems)
        }

        if openItems > 0 {
            return .tasks(remaining: openItems, next: next, strict: snapshot?.strict ?? false)
        }
        return .unknown
    }

    static func activeSchedule(
        _ schedules: [ShieldSnapshot.Schedule],
        weekday: Int,
        nowMinutes: Int
    ) -> (label: String?, endHour: Int, endMinute: Int)? {
        let yesterday = (weekday + 6) % 7
        var best: (label: String?, endHour: Int, endMinute: Int, minutesLeft: Int)?
        for block in schedules {
            guard let startText = block.start, let start = TaskLockShared.hourMinute(from: startText),
                  let endText = block.end, let end = TaskLockShared.hourMinute(from: endText),
                  let days = block.days else { continue }
            let startMinutes = start.hour * 60 + start.minute
            let endMinutes = end.hour * 60 + end.minute
            var minutesLeft: Int?
            if startMinutes < endMinutes {
                if days.contains(weekday), nowMinutes >= startMinutes, nowMinutes < endMinutes {
                    minutesLeft = endMinutes - nowMinutes
                }
            } else if days.contains(weekday), nowMinutes >= startMinutes {
                minutesLeft = 24 * 60 - nowMinutes + endMinutes
            } else if days.contains(yesterday), nowMinutes < endMinutes {
                minutesLeft = endMinutes - nowMinutes
            }
            if let left = minutesLeft, left > (best?.minutesLeft ?? -1) {
                let label = block.label?.trimmingCharacters(in: .whitespacesAndNewlines)
                best = (label: label?.isEmpty == false ? label : nil, endHour: end.hour, endMinute: end.minute, minutesLeft: left)
            }
        }
        return best.map { (label: $0.label, endHour: $0.endHour, endMinute: $0.endMinute) }
    }

    static func copy(
        for reason: Reason,
        snapshot: ShieldSnapshot?,
        blockedName: String?,
        offer: ShieldOffer,
        now: Date,
        calendar: Calendar = ShieldContent.gregorian()
    ) -> Copy {
        let app = AppBrand.displayName
        let icon: String
        let title: String
        var details: [String] = []

        switch reason {
        case let .tasks(remaining, next, strict):
            if strict {
                icon = "lock.shield.fill"
                title = L("shield.strict.title", "Strict Mode is on")
                details.append(P("shield.strict.remaining", remaining, one: "%lld locking item left. No shortcuts today.", other: "%lld locking items left. No shortcuts today."))
            } else {
                icon = "lock.fill"
                title = P("shield.tasks.title", remaining, one: "%lld locking item left", other: "%lld locking items left")
            }
            if let next = next {
                details.append(format(L("shield.tasks.next", "Next up: %@"), next))
            }
            if let name = blockedName {
                details.append(format(L("shield.tasks.howApp", "Finish your list in %1$@ to unlock %2$@."), app, name))
            } else {
                details.append(format(L("shield.tasks.how", "Finish your list in %@ to unlock your apps."), app))
            }

        case let .focus(endsAt, openItems):
            icon = "timer"
            title = L("shield.focus.title", "Focus session")
            let minutesLeft = max(1, Int((endsAt.timeIntervalSince(now) / 60).rounded(.up)))
            details.append(format(L("shield.focus.left", "%1$@ left · ends at %2$@"), duration(minutes: minutesLeft), clock(endsAt)))
            if openItems > 0 {
                details.append(P("shield.alsoOpen", openItems, one: "%lld locking item is still open, too.", other: "%lld locking items are still open, too."))
            }

        case let .schedule(label, endHour, endMinute, openItems):
            icon = "calendar.badge.clock"
            title = L("shield.schedule.title", "Scheduled block")
            let end = calendar.date(bySettingHour: endHour, minute: endMinute, second: 0, of: now) ?? now
            if let label = label {
                details.append(format(L("shield.schedule.untilNamed", "%1$@ · until %2$@"), label, clock(end)))
            } else {
                details.append(format(L("shield.schedule.until", "Locked until %@"), clock(end)))
            }
            if openItems > 0 {
                details.append(P("shield.alsoOpen", openItems, one: "%lld locking item is still open, too.", other: "%lld locking items are still open, too."))
            }

        case let .event(endsAt, openItems):
            icon = "calendar"
            title = L("shield.event.title", "Calendar event")
            details.append(format(L("shield.schedule.until", "Locked until %@"), clock(endsAt)))
            if openItems > 0 {
                details.append(P("shield.alsoOpen", openItems, one: "%lld locking item is still open, too.", other: "%lld locking items are still open, too."))
            }

        case .unknown:
            icon = "lock.fill"
            title = format(L("shield.generic.title", "Locked by %@"), app)
            details.append(format(L("shield.generic.subtitle", "Open %@ to see what's left."), app))
        }

        var lines = details
        lines.append("")
        let streak = streak(in: snapshot, now: now)
        if streak > 0 {
            lines.append(P("shield.streak", streak, one: "🔥 %lld-day streak. Keep it going.", other: "🔥 %lld-day streak. Keep it going."))
        }
        let custom = snapshot?.style?.message?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        lines.append(custom.isEmpty ? dailyLine(for: now, calendar: calendar) : custom)

        return Copy(
            icon: icon,
            title: title,
            subtitle: lines.joined(separator: "\n"),
            button: button(for: offer),
            secondButton: offer == .close ? nil : button(for: .close),
            themeId: snapshot?.style?.theme
        )
    }

    static func button(for offer: ShieldOffer) -> String {
        switch offer {
        case .app: return format(L("shield.button.open", "Open %@"), AppBrand.displayName)
        case .notification: return L("shield.button.notify", "Open via notification")
        case .close: return L("shield.button.close", "Close app")
        }
    }

    static func notice() -> (title: String, body: String) {
        (
            format(L("shield.notice.title", "Open %@"), AppBrand.displayName),
            L("shield.notice.body", "Tap here to see what's left today.")
        )
    }

    static func linePool() -> [String] {
        [
            L("shield.line.01", "This app will still be here later."),
            L("shield.line.02", "Future you is already grateful."),
            L("shield.line.03", "Nothing new happened here in the last ten minutes."),
            L("shield.line.04", "Your attention is worth protecting."),
            L("shield.line.05", "Small steps still move you forward."),
            L("shield.line.06", "The feed is endless. Your day isn't."),
            L("shield.line.07", "Take a breath. Then do the next thing."),
            L("shield.line.08", "You set this lock for a reason. Trust that version of you."),
            L("shield.line.09", "Five focused minutes beat an hour of scrolling."),
            L("shield.line.10", "Done feels better than scrolled."),
            L("shield.line.11", "Start small. Start now."),
            L("shield.line.12", "A quiet phone leaves room for real progress."),
            L("shield.line.13", "The best part of your day isn't in this app."),
            L("shield.line.14", "You're closer than you think."),
            L("shield.line.15", "Tiny progress is still progress."),
            L("shield.line.16", "Notifications can wait. You're busy."),
            L("shield.line.17", "Make the next ten minutes count."),
            L("shield.line.18", "Look up. Something real is happening."),
            L("shield.line.19", "Boredom is where good ideas start."),
            L("shield.line.20", "Finish first. Scroll later, guilt-free."),
            L("shield.line.21", "One thing at a time is plenty."),
            L("shield.line.22", "Your goals didn't go anywhere. Neither did this app."),
            L("shield.line.23", "Momentum is built, not found."),
            L("shield.line.24", "Today's list is shorter than it looks."),
        ]
    }

    static func dailyLine(for now: Date, calendar: Calendar = ShieldContent.gregorian()) -> String {
        let pool = linePool()
        return pool[dailyLineIndex(for: now, calendar: calendar, count: pool.count)]
    }

    static func dailyLineIndex(for now: Date, calendar: Calendar, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let day = calendar.dateComponents([.year, .month, .day], from: now)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? utc.timeZone
        let midnight = utc.date(from: day) ?? now
        let dayNumber = Int((midnight.timeIntervalSince1970 / 86_400).rounded(.down))
        return ((dayNumber % count) + count) % count
    }

    static func gregorian() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    private static func duration(minutes: Int) -> String {
        let formatter = DateComponentsFormatter()
        let units: NSCalendar.Unit = minutes >= 60 ? [.hour, .minute] : [.minute]
        formatter.allowedUnits = units
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        return formatter.string(from: TimeInterval(minutes * 60)) ?? "\(minutes)"
    }

    private static func clock(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private static func format(_ format: String, _ args: CVarArg...) -> String {
        String(format: format, locale: Locale.current, arguments: args)
    }

    private static func L(_ key: String, _ english: String) -> String {
        Bundle.main.localizedString(forKey: key, value: english, table: nil)
    }

    private static func P(_ key: String, _ count: Int, one: String, other: String) -> String {
        let fallback = count == 1 ? one : other
        let localized = Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
        return String.localizedStringWithFormat(localized, count)
    }
}
