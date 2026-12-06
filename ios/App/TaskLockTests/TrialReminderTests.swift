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
