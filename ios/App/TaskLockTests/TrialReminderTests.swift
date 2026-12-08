import Foundation
import XCTest
import TaskLockKit

/// `TrialTimeline` and `TrialReminder` answer as `src/lib/trialTimeline.ts` and
/// `src/lib/trialReminder.ts` do (roadmap P2-05b1). The cases come from
/// `src/lib/__fixtures__/trial-reminder.json`, generated from the TypeScript in
/// a zone with daylight saving; every call here passes that zone.
final class TrialReminderTests: XCTestCase {
    private var fixture: [String: JSONValue] = [:]
    private var zone: TimeZone = .current

    override func setUpWithError() throws {
        let text = String(decoding: try SharedFixture.data(named: "trial-reminder.json"), as: UTF8.self)
        guard case .object(let members)? = JSONValue.parse(text) else { return XCTFail("trial-reminder.json is not a JSON object") }
        fixture = members
        zone = try XCTUnwrap(TimeZone(identifier: try XCTUnwrap(string(members["timeZone"]))))
    }

    // MARK: Reading the fixture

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

    // MARK: Constants

    func testTheConstantsMatch() {
        XCTAssertEqual(string(fixture["reminderId"]) ?? number(fixture["reminderId"]).map { String(Int64($0)) }, TrialReminder.id)
        XCTAssertEqual(number(fixture["reminderHour"]), Double(TrialTimeline.reminderHour))
        XCTAssertEqual(number(fixture["daysBeforeBilling"]), Double(TrialTimeline.reminderDaysBeforeBilling))
    }

    // MARK: The timeline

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

    // MARK: The reminder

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

    // MARK: The record and the ids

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

// MARK: - The task reminders' rules (P3-06)

/// `ReminderRules` answer as `src/hooks/useNotifications.ts`, `src/lib/reminderHash.ts` and `src/lib/notificationTimes.ts` do (roadmap P3-06). The hashed ids, the leads and the deferred times come from `src/lib/__fixtures__/settings.json`, generated from the TypeScript in a zone with daylight saving; the plan is held to the hook's own list by hand.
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

    /// An instant in the fixture's zone.
    private func date(_ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
    }

    private func input(dailies: [Daily] = [], openTonight: Bool = false, passEndsAt: Date? = nil, now: Date) -> ReminderRules.Input {
        ReminderRules.Input(dailies: dailies, hasOpenLockTonight: openTonight, emergencyPassExpiresAt: passEndsAt.map { $0.timeIntervalSince1970 * 1000 }, now: now, timeZone: zone)
    }

    // MARK: Constants and ids

    func testTheConstantsAreTheWebLayerS() throws {
        XCTAssertEqual(number(fixture["leadMinutes"]), Double(ReminderRules.leadMinutes))
        XCTAssertEqual(number(object(fixture["quietHours"])["start"]), Double(ReminderRules.quietHoursStart))
        XCTAssertEqual(number(object(fixture["quietHours"])["end"]), Double(ReminderRules.quietHoursEnd))
        XCTAssertEqual(ReminderRules.eveningNudgeId, "2000000000")
        XCTAssertEqual(ReminderRules.emergencyEndId, "2000000001")
        // Both are of the web layer's scheme, and the day-5 reminder is not.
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
        // The id of a daily's reminder on a day: hash * 10 + the shifted day, below 1,000,000,000.
        let hash = ReminderRules.hashId("d1a2b3c4-5e6f-4a7b-8c9d-0e1f2a3b4c5d")
        XCTAssertEqual(ReminderRules.leadIdentifier(dailyId: "d1a2b3c4-5e6f-4a7b-8c9d-0e1f2a3b4c5d", shifted: 6), "\(hash * 10 + 6)")
        XCTAssertTrue(TrialReminder.isWebReminderId(Double(hash * 10 + 6)))
        // The hash of the empty string is the basis itself, modulo the limit, as JavaScript reads it.
        XCTAssertEqual(ReminderRules.hashId(""), 2_166_136_261 % 100_000_000)
    }

    // MARK: The lead and the quiet hours

    func testTheLeadOfEveryMinuteOfADayMatchesTheReference() throws {
        let cases = list("leads")
        XCTAssertGreaterThanOrEqual(cases.count, 24 * 60)
        for value in cases {
            let c = object(value)
            let time = string(c["time"]) ?? ""
            let expect = array(c["expect"])
            let lead = ReminderRules.leadReminder(for: time)
            // A NaN minute is null in the fixture: a time that does not read has no lead.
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
        // In the device's zone the same rule holds: 00:10 moves to 00:30, 00:30 stays.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let night = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 0, minute: 10))!
        let halfPast = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 0, minute: 30))!
        XCTAssertEqual(ReminderRules.deferOutOfQuietHours(night), halfPast)
        XCTAssertEqual(ReminderRules.deferOutOfQuietHours(halfPast), halfPast)
    }

    // MARK: The cancel rule

    func testOnlyTheWebLayerSIdentifiersAreCancelled() {
        // A lead's id at most (hash 99,999,999 on day 6), the two fixed ones, the last integer below the limit; and what stays: the limit itself, the day-5 reminder and its neighbour, anything that is not a non-negative integer below the limit.
        let pending = ["12", "999999996", "2000000000", "2000000001", "2099999999", "2100000000", "3000000000", "3000000001", "abc", "-1", "1.5", "", "0"]
        XCTAssertEqual(ReminderRules.webOwnedIdentifiers(pending), ["12", "999999996", "2000000000", "2000000001", "2099999999", "0"])
        XCTAssertEqual(ReminderRules.webOwnedIdentifiers([]), [])
        // The day-5 reminder is never in the cancelled set.
        XCTAssertFalse(ReminderRules.webOwnedIdentifiers([TrialReminder.id]).contains(TrialReminder.id))
    }

    // MARK: The plan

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
        // Tuesday 00:15: the lead would be in the quiet hours, so it fires Monday 23:45 and says 30 minutes.
        let late = Daily(id: "d2", title: "Sleep", emoji: "🌙", targetDays: [2], time: "00:15", isLocking: true)
        XCTAssertEqual(ReminderRules.plan(input(dailies: [late], now: date(7, 19, 0))), [
            ReminderRequest(identifier: "\(ReminderRules.hashId("d2") * 10 + 1)", message: .lead(emoji: "🌙", title: "Sleep", leadMinutes: 30, time: "00:15"), trigger: .weekly(weekday: 2, hour: 23, minute: 45))
        ])
        // Sunday 00:20 is reminded on Saturday (the web's weekday 6, which `DateComponents` calls 7).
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
        // At or after 20:00 it is no longer ahead.
        XCTAssertTrue(ReminderRules.plan(input(openTonight: true, now: date(7, 20, 0))).isEmpty)
        XCTAssertTrue(ReminderRules.plan(input(openTonight: true, now: date(7, 23, 30))).isEmpty)
        // Nothing open tonight: no nudge.
        XCTAssertTrue(ReminderRules.plan(input(openTonight: false, now: date(7, 19, 0))).isEmpty)
    }

    func testThePassEndNoteInTheFutureInsideTheQuietHoursAndNotInThePast() {
        let now = date(7, 19, 0)
        let ends = now.addingTimeInterval(3600)
        let note = ReminderRequest(identifier: ReminderRules.emergencyEndId, message: .emergencyPassEnded, trigger: .at(ends))
        XCTAssertEqual(ReminderRules.plan(input(passEndsAt: ends, now: now)).map(\.identifier), [note.identifier])
        assertOneShotDates(ReminderRules.plan(input(passEndsAt: ends, now: now)), [ends])
        // A pass ending between 00:00 and 00:30 is noted at 00:30.
        XCTAssertEqual(ReminderRules.plan(input(passEndsAt: date(8, 0, 10), now: now)), [
            ReminderRequest(identifier: ReminderRules.emergencyEndId, message: .emergencyPassEnded, trigger: .at(date(8, 0, 30)))
        ])
        // One that ended, or ends now: nothing.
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

    /// The plan's one-shot requests fire at these dates, to the millisecond (the pass's end travels through epoch milliseconds, which a `Double` need not bring back to the very bit).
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

    // MARK: The text

    func testTheTextIsTheWebLayerS() {
        XCTAssertEqual(ReminderText.content(.eveningNudge), ReminderContent(title: "Still locked", body: "You've got locking items open tonight — finish them to unlock your apps."))
        XCTAssertEqual(ReminderText.content(.emergencyPassEnded).title, "Emergency pass ended")
        XCTAssertEqual(ReminderText.content(.emergencyPassEnded).body, "Your apps are locked again — finish your locking items to unlock.")
        let lead = ReminderText.content(.lead(emoji: "📖", title: "Read", leadMinutes: 15, time: "21:30"), locale: Locale(identifier: "en_US"))
        XCTAssertTrue(lead.title.hasSuffix(" in 15 min"), lead.title)
        XCTAssertTrue(lead.title.contains("Read"), lead.title)
        XCTAssertTrue(lead.body.hasPrefix("Apps lock at "), lead.body)
        XCTAssertTrue(lead.body.hasSuffix(" until it's done."), lead.body)
        XCTAssertTrue(lead.body.contains("9:30"), lead.body)
    }
}
