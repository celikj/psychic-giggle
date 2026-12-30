import Foundation
import XCTest
import TaskLockKit

final class TrialReminderTests: XCTestCase {
    private var fixture: [String: JSONValue] = [:]
    private var zone: TimeZone = .current

    override func setUpWithError() throws {
        let text = String(decoding: try SharedFixture.data(named: "trial-reminder.json"), as: UTF8.self)
        guard case .object(let members)? = JSONValue.parse(text) else { return XCTFail("trial-reminder.json is not a JSON object") }
        fixture = members
        zone = try XCTUnwrap(TimeZone(identifier: try XCTUnwrap(string(members["timeZone"]))))
    }

    private func string(_ value: JSONValue?) -> String? {
        if case .string(let text)? = value { return text }
        return nil
    }

    private func number(_ value: JSONValue?) -> Double? {
        if case .number(let n)? = value { return n }
        return nil
    }

    private func bool(_ value: JSONValue?) -> Bool? {
        if case .bool(let b)? = value { return b }
        return nil
    }

    private func object(_ value: JSONValue?) -> [String: JSONValue] {
        if case .object(let members)? = value { return members }
        return [:]
    }

    private func list(_ name: String) -> [JSONValue] {
        if case .array(let values)? = fixture[name] { return values }
        return []
    }

    private func record(_ value: JSONValue?) -> TrialReminder.Record? {
        let members = object(value)
        guard let ends = number(members["trialEndsAt"]), let remind = number(members["remindAt"]) else { return nil }
        return TrialReminder.Record(trialEndsAt: ends, remindAt: remind)
    }

    func testTheConstantsMatch() {
        XCTAssertEqual(string(fixture["reminderId"]) ?? number(fixture["reminderId"]).map { String(Int64($0)) }, TrialReminder.id)
        XCTAssertEqual(number(fixture["reminderHour"]), Double(TrialTimeline.reminderHour))
        XCTAssertEqual(number(fixture["daysBeforeBilling"]), Double(TrialTimeline.reminderDaysBeforeBilling))
    }

    func testEveryTimelineMatchesTheReference() throws {
        let cases = list("timelines")
        XCTAssertGreaterThan(cases.count, 200)
        for value in cases {
            let c = object(value)
            let name = string(c["name"]) ?? "?"
            let startedAt = try XCTUnwrap(number(c["startedAt"]), name)
            let now = try XCTUnwrap(number(c["now"]), name)
            let hour = number(c["reminderHour"]).map(Int.init) ?? TrialTimeline.reminderHour
            let t: TrialTimeline.Timeline
            if let days = number(c["trialDays"]) {
                XCTAssertEqual(TrialTimeline.trialEndsAt(startedAt: startedAt, trialDays: Int(days), timeZone: zone), number(c["expectEndsAt"]), "\(name): trialEndsAt")
                t = TrialTimeline.prospective(now: now, trialDays: Int(days), reminderHour: hour, timeZone: zone)
            } else {
                let endsAt = try XCTUnwrap(number(c["endsAt"]), name)
                t = TrialTimeline.timeline(startedAt: startedAt, endsAt: endsAt, now: now, reminderHour: hour, timeZone: zone)
            }
            let e = object(c["expect"])
            XCTAssertEqual(Double(t.dayIndex), number(e["dayIndex"]), "\(name): dayIndex")
            XCTAssertEqual(Double(t.dayNumber), number(e["dayNumber"]), "\(name): dayNumber")
            XCTAssertEqual(Double(t.totalDays), number(e["totalDays"]), "\(name): totalDays")
            XCTAssertEqual(t.ended ? "ended" : "trial", string(e["phase"]), "\(name): phase")
            XCTAssertEqual(t.startedAt, number(e["startedAt"]), "\(name): startedAt")
            XCTAssertEqual(t.endsAt, number(e["endsAt"]), "\(name): endsAt")
            XCTAssertEqual(t.reminderDayIndex.map(Double.init), number(e["reminderDayIndex"]), "\(name): reminderDayIndex")
            XCTAssertEqual(t.reminderAt, number(e["reminderAt"]), "\(name): reminderAt")
            XCTAssertEqual(t.reminder.rawValue, string(e["reminder"]), "\(name): reminder")
            XCTAssertEqual(t.startDay, string(e["startDay"]), "\(name): startDay")
            XCTAssertEqual(t.reminderDay, string(e["reminderDay"]), "\(name): reminderDay")
            XCTAssertEqual(t.lastTrialDay, string(e["lastTrialDay"]), "\(name): lastTrialDay")
            XCTAssertEqual(t.billedDay, string(e["billedDay"]), "\(name): billedDay")
            XCTAssertEqual(t.cancelBefore, number(e["cancelBefore"]), "\(name): cancelBefore")
            XCTAssertEqual(t.stage.rawValue, string(e["stage"]), "\(name): stage")
        }
    }

    func testEveryDecisionMatchesTheReference() throws {
        let cases = list("reminders")
        XCTAssertGreaterThan(cases.count, 300)
        for value in cases {
            let c = object(value)
            let name = string(c["name"]) ?? "?"
            let s = object(c["subscription"])
            let subscription = TrialReminder.Subscription(
                active: try XCTUnwrap(bool(s["active"]), name),
                trial: try XCTUnwrap(bool(s["trial"]), name),
                willRenew: try XCTUnwrap(bool(s["willRenew"]), name),
                startedAt: number(s["startedAt"]),
                endsAt: number(s["endsAt"]),
                ownership: try XCTUnwrap(TrialReminder.Subscription.Ownership(rawValue: string(s["ownership"]) ?? ""), name)
            )
            let permission = try XCTUnwrap(TrialReminder.Permission(rawValue: string(c["permission"]) ?? ""), name)
            let decision = TrialReminder.reconcile(
                subscription: subscription,
                record: record(c["record"]),
                permission: permission,
                now: try XCTUnwrap(number(c["now"]), name),
                timeZone: zone
            )
            let e = object(c["expect"])
            let wanted = record(e["record"])
            let expected: TrialReminder.Decision
            switch string(e["action"]) {
            case "cancel": expected = .cancel
            case "keep": expected = .keep(try XCTUnwrap(wanted, name))
            case "schedule": expected = .schedule(try XCTUnwrap(wanted, name))
            case "blocked": expected = .blocked(try XCTUnwrap(wanted, name))
            default: return XCTFail("\(name): unknown action \(String(describing: e["action"]))")
            }
            XCTAssertEqual(decision, expected, name)
        }
    }

    func testTheRecordReadsAndWritesAsTheWebLayers() {
        let cases = list("records")
        XCTAssertGreaterThan(cases.count, 8)
        for value in cases {
            let c = object(value)
            let raw = string(c["raw"])
            XCTAssertEqual(TrialReminder.Record.parse(raw), record(c["expect"]), "raw \(raw ?? "nil")")
        }
        let encoded = string(fixture["encoded"])
        let parsed = TrialReminder.Record.parse(encoded)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.encoded, encoded)
    }

    func testOnlyWebIdsAreTheWebLayers() {
        for value in list("ids") {
            let c = object(value)
            guard let id = number(c["id"]), let expected = bool(c["expect"]) else { return XCTFail("bad id case") }
            XCTAssertEqual(TrialReminder.isWebReminderId(id), expected, "id \(id)")
        }
        XCTAssertFalse(TrialReminder.isWebReminderId(Double(TrialReminder.id)!))
    }

    func testThePermissionIsAskedOnlyWhileUndetermined() {
        XCTAssertTrue(TrialReminder.mayAskPermission(.prompt))
        XCTAssertFalse(TrialReminder.mayAskPermission(.granted))
        XCTAssertFalse(TrialReminder.mayAskPermission(.denied))
    }
}

final class ReminderRulesTests: XCTestCase {
    private var fixture: [String: JSONValue] = [:]
    private var zone: TimeZone = .current

    override func setUpWithError() throws {
        let text = String(decoding: try SharedFixture.data(named: "settings.json"), as: UTF8.self)
        guard case .object(let members)? = JSONValue.parse(text) else { return XCTFail("settings.json is not a JSON object") }
        fixture = members
        zone = try XCTUnwrap(TimeZone(identifier: try XCTUnwrap(string(members["timeZone"]))))
    }

    private func string(_ value: JSONValue?) -> String? {
        if case .string(let text)? = value { return text }
        return nil
    }

    private func number(_ value: JSONValue?) -> Double? {
        if case .number(let n)? = value { return n }
        return nil
    }

    private func object(_ value: JSONValue?) -> [String: JSONValue] {
        if case .object(let members)? = value { return members }
        return [:]
    }

    private func array(_ value: JSONValue?) -> [JSONValue] {
        if case .array(let values)? = value { return values }
        return []
    }

    private func list(_ name: String) -> [JSONValue] { array(fixture[name]) }

    private func date(_ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
    }

    private func input(dailies: [Daily] = [], openTonight: Bool = false, passEndsAt: Date? = nil, now: Date) -> ReminderRules.Input {
        ReminderRules.Input(dailies: dailies, hasOpenLockTonight: openTonight, emergencyPassExpiresAt: passEndsAt.map { $0.timeIntervalSince1970 * 1000 }, now: now, timeZone: zone)
    }

    func testTheConstantsAreTheWebLayerS() throws {
        XCTAssertEqual(number(fixture["leadMinutes"]), Double(ReminderRules.leadMinutes))
        XCTAssertEqual(number(object(fixture["quietHours"])["start"]), Double(ReminderRules.quietHoursStart))
        XCTAssertEqual(number(object(fixture["quietHours"])["end"]), Double(ReminderRules.quietHoursEnd))
        XCTAssertEqual(ReminderRules.eveningNudgeId, "2000000000")
        XCTAssertEqual(ReminderRules.emergencyEndId, "2000000001")
        XCTAssertTrue(TrialReminder.isWebReminderId(try XCTUnwrap(Double(ReminderRules.eveningNudgeId))))
        XCTAssertTrue(TrialReminder.isWebReminderId(try XCTUnwrap(Double(ReminderRules.emergencyEndId))))
        XCTAssertFalse(TrialReminder.isWebReminderId(try XCTUnwrap(Double(TrialReminder.id))))
    }

    func testEveryHashedIdMatchesTheReference() throws {
        let cases = list("hashIds")
        XCTAssertGreaterThan(cases.count, 30)
        for value in cases {
            let c = object(value)
            let id = string(c["id"]) ?? ""
            let expect = try XCTUnwrap(number(c["expect"]), id)
            XCTAssertEqual(ReminderRules.hashId(id), Int(expect), id)
        }
        let hash = ReminderRules.hashId("d1a2b3c4-5e6f-4a7b-8c9d-0e1f2a3b4c5d")
        XCTAssertEqual(ReminderRules.leadIdentifier(dailyId: "d1a2b3c4-5e6f-4a7b-8c9d-0e1f2a3b4c5d", shifted: 6), "\(hash * 10 + 6)")
        XCTAssertTrue(TrialReminder.isWebReminderId(Double(hash * 10 + 6)))
        XCTAssertEqual(ReminderRules.hashId(""), 2_166_136_261 % 100_000_000)
    }

    func testTheLeadOfEveryMinuteOfADayMatchesTheReference() throws {
        let cases = list("leads")
        XCTAssertGreaterThanOrEqual(cases.count, 24 * 60)
        for value in cases {
            let c = object(value)
            let time = string(c["time"]) ?? ""
            let expect = array(c["expect"])
            let lead = ReminderRules.leadReminder(for: time)
            if number(expect[0]) == nil {
                XCTAssertNil(lead, time)
                continue
            }
            let found = try XCTUnwrap(lead, time)
            XCTAssertEqual([Double(found.minuteOfDay), Double(found.dayOffset), Double(found.leadMinutes)] as [Double?], expect.map { number($0) }, time)
        }
    }

    func testEveryDeferredTimeMatchesTheReference() {
        let cases = list("defers")
        XCTAssertGreaterThan(cases.count, 8)
        for value in cases {
            let c = object(value)
            let name = string(c["name"]) ?? "?"
            let at = Date(timeIntervalSince1970: (number(c["at"]) ?? 0) / 1000)
            XCTAssertEqual(ReminderRules.deferOutOfQuietHours(at, timeZone: zone).timeIntervalSince1970 * 1000, number(c["expect"]) ?? -1, accuracy: 0.001, name)
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let night = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 0, minute: 10))!
        let halfPast = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 0, minute: 30))!
        XCTAssertEqual(ReminderRules.deferOutOfQuietHours(night), halfPast)
        XCTAssertEqual(ReminderRules.deferOutOfQuietHours(halfPast), halfPast)
    }

    func testOnlyTheWebLayerSIdentifiersAreCancelled() {
        let pending = ["12", "999999996", "2000000000", "2000000001", "2099999999", "2100000000", "3000000000", "3000000001", "abc", "-1", "1.5", "", "0"]
        XCTAssertEqual(ReminderRules.webOwnedIdentifiers(pending), ["12", "999999996", "2000000000", "2000000001", "2099999999", "0"])
        XCTAssertEqual(ReminderRules.webOwnedIdentifiers([]), [])
        XCTAssertFalse(ReminderRules.webOwnedIdentifiers([TrialReminder.id]).contains(TrialReminder.id))
    }

    func testAWeeklyReminderBeforeEachTimedLockingDailyOnEachOfItsDays() {
        let morning = Daily(id: "d1", title: "Read", emoji: "📖", targetDays: [1, 3, 5], time: "09:00", isLocking: true)
        let hash = ReminderRules.hashId("d1")
        let lead = ReminderMessage.lead(emoji: "📖", title: "Read", leadMinutes: 15, time: "09:00")
        let plan = ReminderRules.plan(input(dailies: [morning], now: date(7, 19, 0)))
        XCTAssertEqual(plan, [
            ReminderRequest(identifier: "\(hash * 10 + 1)", message: lead, trigger: .weekly(weekday: 2, hour: 8, minute: 45)),
            ReminderRequest(identifier: "\(hash * 10 + 3)", message: lead, trigger: .weekly(weekday: 4, hour: 8, minute: 45)),
            ReminderRequest(identifier: "\(hash * 10 + 5)", message: lead, trigger: .weekly(weekday: 6, hour: 8, minute: 45)),
        ])
    }

    func testADailyJustAfterMidnightIsRemindedTheEveningBeforeWithTheRealLead() {
        let late = Daily(id: "d2", title: "Sleep", emoji: "🌙", targetDays: [2], time: "00:15", isLocking: true)
        XCTAssertEqual(ReminderRules.plan(input(dailies: [late], now: date(7, 19, 0))), [
            ReminderRequest(identifier: "\(ReminderRules.hashId("d2") * 10 + 1)", message: .lead(emoji: "🌙", title: "Sleep", leadMinutes: 30, time: "00:15"), trigger: .weekly(weekday: 2, hour: 23, minute: 45))
        ])
        let sunday = Daily(id: "d3", title: "Late", emoji: "", targetDays: [0], time: "00:20", isLocking: true)
        let plan = ReminderRules.plan(input(dailies: [sunday], now: date(7, 19, 0)))
        XCTAssertEqual(plan.map(\.trigger), [.weekly(weekday: 7, hour: 23, minute: 45)])
        XCTAssertEqual(plan.first?.message, .lead(emoji: "", title: "Late", leadMinutes: 35, time: "00:20"))
    }

    func testADailyWithoutATimeNotLockingOrWithATimeThatDoesNotReadGetsNothing() {
        let dailies = [
            Daily(id: "a", title: "A", emoji: "", targetDays: [1], isLocking: true),
            Daily(id: "b", title: "B", emoji: "", targetDays: [1], time: "09:00", isLocking: false),
            Daily(id: "c", title: "C", emoji: "", targetDays: [1], time: "soon", isLocking: true),
            Daily(id: "d", title: "D", emoji: "", targetDays: [1], time: "", isLocking: true),
        ]
        XCTAssertTrue(ReminderRules.plan(input(dailies: dailies, now: date(7, 19, 0))).isEmpty)
    }

    func testTheEveningNudgeAtTwentyWhileThatIsStillAhead() {
        let nudge = ReminderRequest(identifier: ReminderRules.eveningNudgeId, message: .eveningNudge, trigger: .at(date(7, 20, 0)))
        XCTAssertEqual(ReminderRules.plan(input(openTonight: true, now: date(7, 19, 59, 59))), [nudge])
        XCTAssertTrue(ReminderRules.plan(input(openTonight: true, now: date(7, 20, 0))).isEmpty)
        XCTAssertTrue(ReminderRules.plan(input(openTonight: true, now: date(7, 23, 30))).isEmpty)
        XCTAssertTrue(ReminderRules.plan(input(openTonight: false, now: date(7, 19, 0))).isEmpty)
    }

    func testThePassEndNoteInTheFutureInsideTheQuietHoursAndNotInThePast() {
        let now = date(7, 19, 0)
        let ends = now.addingTimeInterval(3600)
        let note = ReminderRequest(identifier: ReminderRules.emergencyEndId, message: .emergencyPassEnded, trigger: .at(ends))
        XCTAssertEqual(ReminderRules.plan(input(passEndsAt: ends, now: now)).map(\.identifier), [note.identifier])
        assertOneShotDates(ReminderRules.plan(input(passEndsAt: ends, now: now)), [ends])
        XCTAssertEqual(ReminderRules.plan(input(passEndsAt: date(8, 0, 10), now: now)), [
            ReminderRequest(identifier: ReminderRules.emergencyEndId, message: .emergencyPassEnded, trigger: .at(date(8, 0, 30)))
        ])
        XCTAssertTrue(ReminderRules.plan(input(passEndsAt: now.addingTimeInterval(-60), now: now)).isEmpty)
        XCTAssertTrue(ReminderRules.plan(input(passEndsAt: now, now: now)).isEmpty)
    }

    func testThePlanIsInTheWebLayerSOrder() {
        let morning = Daily(id: "d1", title: "Read", emoji: "📖", targetDays: [1], time: "09:00", isLocking: true)
        let now = date(7, 19, 0)
        let ends = now.addingTimeInterval(1800)
        let plan = ReminderRules.plan(input(dailies: [morning], openTonight: true, passEndsAt: ends, now: now))
        XCTAssertEqual(plan.map(\.identifier), ["\(ReminderRules.hashId("d1") * 10 + 1)", ReminderRules.eveningNudgeId, ReminderRules.emergencyEndId])
        XCTAssertEqual(plan.first?.trigger, .weekly(weekday: 2, hour: 8, minute: 45))
        XCTAssertEqual(plan.dropFirst().first, ReminderRequest(identifier: ReminderRules.eveningNudgeId, message: .eveningNudge, trigger: .at(date(7, 20, 0))))
        assertOneShotDates(plan, [date(7, 20, 0), ends])
    }

    private func assertOneShotDates(_ plan: [ReminderRequest], _ expected: [Date], file: StaticString = #filePath, line: UInt = #line) {
        let found = plan.compactMap { request -> Date? in
            if case .at(let date) = request.trigger { return date }
            return nil
        }
        XCTAssertEqual(found.count, expected.count, file: file, line: line)
        for (a, b) in zip(found, expected) {
            XCTAssertEqual(a.timeIntervalSince1970, b.timeIntervalSince1970, accuracy: 0.001, file: file, line: line)
        }
    }

    func testTheTextIsTheWebLayerS() {
        XCTAssertEqual(ReminderText.content(.eveningNudge), ReminderContent(title: "Still locked", body: "You've got locking items open tonight. Finish them to unlock your apps."))
        XCTAssertEqual(ReminderText.content(.nextEvening), ReminderContent(title: "Anything left for today?", body: "Check off what's done, or add the next thing that unlocks your apps."))
        XCTAssertEqual(ReminderText.content(.emergencyPassEnded).title, "Emergency pass ended")
        XCTAssertEqual(ReminderText.content(.emergencyPassEnded).body, "Your apps are locked again. Finish your locking items to unlock.")
        let lead = ReminderText.content(.lead(emoji: "📖", title: "Read", leadMinutes: 15, time: "21:30"), locale: Locale(identifier: "en_US"))
        XCTAssertTrue(lead.title.hasSuffix(" in 15 min"), lead.title)
        XCTAssertTrue(lead.title.contains("Read"), lead.title)
        XCTAssertTrue(lead.body.hasPrefix("Apps lock at "), lead.body)
        XCTAssertTrue(lead.body.hasSuffix(" until it's done."), lead.body)
        XCTAssertTrue(lead.body.contains("9:30"), lead.body)
    }
}

final class NotificationKindsTests: XCTestCase {
    private let zone = TimeZone(identifier: "Europe/Berlin")!

    private func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func plan(
        _ preferences: NotificationPreferences? = .allOn, now: Date, dailies: [Daily] = [], habits: [Habit] = [], tasks: [ToDo] = [],
        schedules: [ScheduledBlock] = [], focus: FocusSession? = nil, passEndsAt: Date? = nil, openTonight: Bool = false
    ) -> [ReminderRequest] {
        ReminderRules.plan(ReminderRules.Input(
            dailies: dailies, hasOpenLockTonight: openTonight, emergencyPassExpiresAt: passEndsAt.map { $0.timeIntervalSince1970 * 1000 },
            now: now, timeZone: zone, preferences: preferences, schedules: schedules, focus: focus, habits: habits, tasks: tasks
        ))
    }

    private let tomorrowTask = ToDo(id: "t", title: "T", completed: false, date: "2026-12-08", priority: .medium, isLocking: true)

    func testTheChoicesReadAsAllOnUntilTheUserTurnsAKindOff() throws {
        XCTAssertTrue(NotificationCategory.allCases.allSatisfy { NotificationPreferences.allOn.isOn($0) })
        XCTAssertEqual(NotificationCategory.allCases.map(\.rawValue), ["routines", "schedules", "focus", "breaks", "streaks", "planning"])
        XCTAssertEqual(StoredKey.notificationPrefs.rawValue, "tl_notification_prefs")
        let stored = try XCTUnwrap(StoredJSON.decode(NotificationPreferences.self, try TaskLockFixture.text(StoredKey.notificationPrefs.rawKey)))
        XCTAssertFalse(stored.isOn(.schedules))
        XCTAssertFalse(stored.isOn(.planning))
        XCTAssertTrue(stored.isOn(.routines))
        let lenient = try XCTUnwrap(StoredJSON.decode(NotificationPreferences.self, #"{"focus":null,"future":1}"#))
        XCTAssertTrue(lenient.isOn(.focus))
        let written = try StoredJSON.encode(lenient.setting(.streaks, on: false))
        XCTAssertTrue(written.contains(#""streaks":false"#), written)
        XCTAssertTrue(written.contains(#""focus":null"#), written)
        XCTAssertTrue(written.contains(#""future":1"#), written)
        let focusOff = try StoredJSON.encode(lenient.setting(.focus, on: false))
        XCTAssertTrue(focusOff.contains(#""focus":false"#), focusOff)
        XCTAssertFalse(focusOff.contains("null"), focusOff)
    }

    func testWithoutChoicesThePlanIsP306s() {
        let block = ScheduledBlock(id: "s", startTime: "20:00", endTime: "21:00", days: [1], enabled: true)
        let now = date(7, 19, 0)
        let ends = now.addingTimeInterval(1800)
        XCTAssertEqual(plan(nil, now: now, schedules: [block], passEndsAt: ends).map(\.identifier), [ReminderRules.emergencyEndId])
    }

    func testAKindTurnedOffIsNotPlanned() {
        let morning = Daily(id: "d1", title: "Read", emoji: "📖", targetDays: [1], time: "09:00", isLocking: true)
        let now = date(7, 19, 0)
        let off = NotificationPreferences.allOn.setting(.routines, on: false).setting(.breaks, on: false)
        XCTAssertTrue(plan(off, now: now, dailies: [morning], tasks: [tomorrowTask], passEndsAt: now.addingTimeInterval(1800), openTonight: true).isEmpty)
    }

    func testABlockGetsAHeadsUpAStartAndAnEndNoteOnEachOfItsDays() {
        let block = ScheduledBlock(id: "s1", label: "Deep work", startTime: "20:00", endTime: "21:00", days: [1, 3], enabled: true)
        let notes = ReminderRules.scheduleNotes([block])
        XCTAssertEqual(notes.map(\.trigger), [
            .weekly(weekday: 2, hour: 19, minute: 50), .weekly(weekday: 2, hour: 20, minute: 0), .weekly(weekday: 2, hour: 21, minute: 0),
            .weekly(weekday: 4, hour: 19, minute: 50), .weekly(weekday: 4, hour: 20, minute: 0), .weekly(weekday: 4, hour: 21, minute: 0),
        ])
        XCTAssertEqual(notes.first?.message, .scheduleSoon(label: "Deep work", minutes: ReminderRules.scheduleLeadMinutes))
        XCTAssertEqual(notes[1].message, .scheduleStarted(label: "Deep work"))
        XCTAssertEqual(notes[2].message, .scheduleEnded(label: "Deep work"))
        XCTAssertEqual(notes.first?.identifier, ReminderRules.scheduleIdentifier(blockId: "s1", note: .soon, weekday: 1))
        XCTAssertEqual(Set(notes.map(\.identifier)).count, 6)
    }

    func testABlockPastMidnightEndsTheNextDayAndTheQuietHoursAreLeftOut() {
        let night = ScheduledBlock(id: "n", label: "  ", startTime: "23:00", endTime: "07:00", days: [5], enabled: true)
        let notes = ReminderRules.scheduleNotes([night])
        XCTAssertEqual(notes.map(\.trigger), [.weekly(weekday: 6, hour: 22, minute: 50), .weekly(weekday: 6, hour: 23, minute: 0), .weekly(weekday: 7, hour: 7, minute: 0)])
        XCTAssertEqual(notes.first?.message, .scheduleSoon(label: nil, minutes: ReminderRules.scheduleLeadMinutes))
        let early = ScheduledBlock(id: "e", startTime: "00:10", endTime: "01:00", days: [0], enabled: true)
        XCTAssertEqual(ReminderRules.scheduleNotes([early]).map(\.trigger), [.weekly(weekday: 1, hour: 1, minute: 0)])
        let justAfter = ScheduledBlock(id: "j", startTime: "00:05", endTime: "02:00", days: [1], enabled: true)
        XCTAssertEqual(ReminderRules.scheduleNotes([justAfter]).first?.trigger, .weekly(weekday: 1, hour: 23, minute: 55))
        XCTAssertEqual(ReminderRules.scheduleNotes([justAfter]).first?.identifier, ReminderRules.scheduleIdentifier(blockId: "j", note: .soon, weekday: 0))
    }

    func testADisabledOrUnreadableBlockGetsNothing() {
        XCTAssertTrue(ReminderRules.scheduleNotes([
            ScheduledBlock(id: "a", startTime: "20:00", endTime: "21:00", days: [1], enabled: false),
            ScheduledBlock(id: "b", startTime: "soon", endTime: "21:00", days: [1], enabled: true),
            ScheduledBlock(id: "c", startTime: "20:00", endTime: "21:00", days: [9], enabled: true),
        ]).isEmpty)
    }

    func testTheScheduleIdentifiersAreOfTheReplacedSchemeAndApartFromTheOthers() throws {
        for id in ["s1", "a-long-uuid-0000-1111-2222", ""] {
            for note in ReminderRules.ScheduleNote.allCases {
                for weekday in 0...6 {
                    let value = try XCTUnwrap(Int(ReminderRules.scheduleIdentifier(blockId: id, note: note, weekday: weekday)))
                    XCTAssertGreaterThanOrEqual(value, 1_000_000_000)
                    XCTAssertLessThan(value, 2_000_000_000)
                    XCTAssertTrue(TrialReminder.isWebReminderId(Double(value)))
                }
            }
        }
        let fixed = [ReminderRules.eveningNudgeId, ReminderRules.nextEveningId, ReminderRules.emergencyEndId, ReminderRules.focusEndId, ReminderRules.passSoonId, ReminderRules.streakAtRiskId, ReminderRules.planTomorrowId]
        XCTAssertEqual(Set(fixed).count, fixed.count)
        XCTAssertTrue(fixed.allSatisfy { TrialReminder.isWebReminderId(Double($0)!) })
    }

    func testTheFocusSessionsEndIsNotedWhileItRuns() {
        let now = date(7, 19, 0)
        let end = now.addingTimeInterval(25 * 60)
        let running = FocusSession(id: "f", duration: 25, startedAt: BlockerRules.isoString(now), endsAt: BlockerRules.isoString(end), completed: false)
        let notes = plan(now: now, tasks: [tomorrowTask], focus: running)
        XCTAssertEqual(notes.map(\.identifier), [ReminderRules.focusEndId])
        if case .at(let fires)? = notes.first?.trigger {
            XCTAssertEqual(fires.timeIntervalSince1970, end.timeIntervalSince1970, accuracy: 0.001)
        } else {
            XCTFail("not a one-off")
        }
        var done = running
        done.completed = true
        XCTAssertTrue(plan(now: now, tasks: [tomorrowTask], focus: done).isEmpty)
        XCTAssertTrue(plan(now: end, tasks: [tomorrowTask], focus: running).isEmpty)
    }

    func testThePassIsWarnedTwoMinutesBeforeItsEnd() {
        let now = date(7, 19, 0)
        let ends = now.addingTimeInterval(15 * 60)
        let notes = plan(now: now, tasks: [tomorrowTask], passEndsAt: ends)
        XCTAssertEqual(notes.map(\.identifier), [ReminderRules.emergencyEndId, ReminderRules.passSoonId])
        XCTAssertEqual(notes.last?.message, .passEndingSoon(minutes: 2))
        XCTAssertEqual(plan(now: now, tasks: [tomorrowTask], passEndsAt: now.addingTimeInterval(60)).map(\.identifier), [ReminderRules.emergencyEndId])
    }

    func testAStreakOfTwoOrMoreThatEndsTonightIsNotedAtTwentyOne() {
        let now = date(7, 19, 0)
        let daily = Daily(id: "d", title: "Floss", emoji: "", targetDays: [0, 1, 2, 3, 4, 5, 6], isLocking: false, completedDates: ["2026-12-05", "2026-12-06"])
        let notes = plan(now: now, dailies: [daily])
        XCTAssertEqual(notes, [ReminderRequest(identifier: ReminderRules.streakAtRiskId, message: .streakAtRisk(days: 2), trigger: .at(date(7, 21, 0)))])
        var done = daily
        done.completedDates = ["2026-12-05", "2026-12-06", "2026-12-07"]
        XCTAssertTrue(plan(now: now, dailies: [done]).isEmpty)
        var short = daily
        short.completedDates = ["2026-12-06"]
        XCTAssertTrue(plan(now: now, dailies: [short]).isEmpty)
        XCTAssertTrue(plan(now: date(7, 21, 0), dailies: [daily]).isEmpty)
        let habit = Habit(id: "h", title: "Walk", emoji: "", completedDates: ["2026-12-04", "2026-12-05", "2026-12-06"], color: "blue", targetDays: [0, 1, 2, 3, 4, 5, 6])
        XCTAssertEqual(plan(now: now, dailies: [daily], habits: [habit]).first?.message, .streakAtRisk(days: 3))
    }

    func testTomorrowWithNothingPlannedIsNotedAtTwentyOneThirty() {
        let now = date(7, 19, 0)
        XCTAssertEqual(plan(now: now), [ReminderRequest(identifier: ReminderRules.planTomorrowId, message: .planTomorrow, trigger: .at(date(7, 21, 30)))])
        XCTAssertTrue(plan(now: now, tasks: [tomorrowTask]).isEmpty)
        XCTAssertTrue(plan(now: now, dailies: [Daily(id: "d", title: "D", emoji: "", targetDays: [2], isLocking: false)]).isEmpty)
        var done = tomorrowTask
        done.completed = true
        XCTAssertEqual(plan(now: now, tasks: [done]).map(\.identifier), [ReminderRules.planTomorrowId])
        XCTAssertTrue(plan(now: date(7, 21, 30)).isEmpty)
    }

    func testTheNewKindsText() {
        XCTAssertEqual(ReminderText.content(.scheduleSoon(label: "Deep work", minutes: 10)), ReminderContent(title: "Deep work starts in 10 min", body: "Your chosen apps lock until it ends."))
        XCTAssertEqual(ReminderText.content(.scheduleStarted(label: nil)).title, "Scheduled block started")
        XCTAssertEqual(ReminderText.content(.scheduleEnded(label: "Night")).title, "Night ended")
        XCTAssertEqual(ReminderText.content(.focusEnded).title, "Focus session done")
        XCTAssertEqual(ReminderText.content(.passEndingSoon(minutes: 2)).title, "Emergency pass ends in 2 min")
        XCTAssertEqual(ReminderText.content(.streakAtRisk(days: 5)).title, "Streak at risk: 5 days")
        XCTAssertEqual(ReminderText.content(.planTomorrow).title, "Plan tomorrow")
    }
}
