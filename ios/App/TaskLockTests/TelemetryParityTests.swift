import Foundation
import XCTest
import TaskLockKit

/**
 * The Swift half of telemetry parity (roadmap P2-08, ADR 0001 exit criterion
 * 3): `TelemetryEvent`, `TelemetryBuckets`, `TelemetryUsage`,
 * `sanitizeTelemetryProps`, `TelemetryIdentity` and
 * `PostHogPersonProperties` answer as `src/lib/telemetry.ts` and its helper
 * modules do, so an event means the same whichever layer sent it.
 *
 * The web half is `src/lib/telemetryParity.test.ts`. Both read the same
 * fixtures under `src/lib/__fixtures__/`, and each case is what the web
 * functions return. A number that is not finite cannot be in JSON, so those
 * cases are here only.
 */
final class TelemetryParityTests: XCTestCase {
    private func fixture(_ name: String) throws -> JSONValue {
        let text = String(decoding: try SharedFixture.data(named: name), as: UTF8.self)
        return try XCTUnwrap(JSONValue.parse(text), "The fixture \(name) is not JSON")
    }

    /// The fixture's text turned into properties the way the bridge hands them over.
    private func props(_ object: JSONValue) -> [String: TelemetryProp?] {
        object.fields.mapValues { value in
            switch value {
            case .string(let text): return .string(text)
            case .number(let number): return .number(number)
            case .bool(let flag): return .bool(flag)
            case .null, .array, .object: return nil
            }
        }
    }

    /// Sanitized properties as JSON, to compare with the fixture.
    private func json(_ props: [String: TelemetryProp]) -> JSONValue {
        .object(props.mapValues { value in
            switch value {
            case .string(let text): return .string(text)
            case .number(let number): return .number(number)
            case .bool(let flag): return .bool(flag)
            }
        })
    }

    // MARK: Events

    func testTheEventNamesAreTheOnesTheFixtureListsInTheSameOrder() throws {
        let groups = try fixture("telemetry-events.json").fields
        let names = ["funnel", "legacy", "shield", "lifecycle", "reload", "items", "features", "revenue", "errors", "sync"].flatMap {
            groups[$0]?.items.compactMap(\.text) ?? []
        }
        XCTAssertEqual(names.count, 76)
        XCTAssertEqual(Set(names).count, names.count)
        XCTAssertEqual(names, TelemetryEvent.allCases.map(\.name))
    }

    // MARK: Buckets

    func testTheBucketsAnswerAsTheFixtureSays() throws {
        let cases = try fixture("telemetry-buckets.json").fields
        func check(_ name: String, _ run: ([JSONValue]) -> JSONValue, file: StaticString = #filePath, line: UInt = #line) {
            let rows = cases[name]?.items ?? []
            XCTAssertFalse(rows.isEmpty, "No cases for \(name)", file: file, line: line)
            for row in rows {
                let inputs = Array(row.items.dropLast())
                XCTAssertEqual(run(inputs), row.items.last ?? .null, "\(name)(\(inputs))", file: file, line: line)
            }
        }
        func text(_ value: JSONValue) -> String { value.text ?? "" }
        func number(_ value: JSONValue) -> Double { value.number ?? .nan }
        func optionalNumber(_ value: JSONValue) -> Double? { value.isNull ? nil : value.number }
        func dayCount(_ days: Int?) -> JSONValue { days.map { .number(Double($0)) } ?? .null }
        func string(_ label: String) -> JSONValue { .string(label) }

        check("daysBetween") { dayCount(TelemetryBuckets.daysBetween(from: text($0[0]), to: text($0[1]))) }
        check("isoWeek") { TelemetryBuckets.isoWeek(text($0[0])).map(JSONValue.string) ?? .null }
        check("daysSinceInstall") { string(TelemetryBuckets.daysSinceInstall(number($0[0]))) }
        check("sessionIndex") { string(TelemetryBuckets.sessionIndex(number($0[0]))) }
        check("activeDays") { string(TelemetryBuckets.activeDays(number($0[0]))) }
        check("sinceLastOpen") { string(TelemetryBuckets.sinceLastOpen(optionalNumber($0[0]))) }
        check("foregroundTime") { string(TelemetryBuckets.foregroundTime(number($0[0]))) }
        check("smallCount") { string(TelemetryBuckets.smallCount(number($0[0]))) }
        check("weeklyAttempts") { string(TelemetryBuckets.weeklyAttempts(number($0[0]))) }
    }

    func testABucketOfANumberThatIsNotFiniteIsUnknown() {
        XCTAssertEqual(TelemetryBuckets.daysSinceInstall(.nan), "unknown")
        XCTAssertEqual(TelemetryBuckets.daysSinceInstall(.infinity), "unknown")
        XCTAssertEqual(TelemetryBuckets.sessionIndex(.nan), "unknown")
        XCTAssertEqual(TelemetryBuckets.activeDays(.infinity), "unknown")
        XCTAssertEqual(TelemetryBuckets.sinceLastOpen(.nan), "unknown")
        XCTAssertEqual(TelemetryBuckets.sinceLastOpen(nil), "first")
        XCTAssertEqual(TelemetryBuckets.foregroundTime(.nan), "unknown")
        XCTAssertEqual(TelemetryBuckets.smallCount(.infinity), "unknown")
        XCTAssertEqual(TelemetryBuckets.weeklyAttempts(.nan), "unknown")
        XCTAssertEqual(TelemetryBuckets.weeklyAttempts(-.infinity), "unknown")
    }

    func testALocalDayIsTheGregorianDayOfThatTimeZone() throws {
        let midnight = Date(timeIntervalSince1970: 1_796_515_200) // 2026-12-06T00:00:00Z
        XCTAssertEqual(TelemetryBuckets.localDay(midnight, timeZone: try XCTUnwrap(TimeZone(secondsFromGMT: 0))), "2026-12-06")
        XCTAssertEqual(TelemetryBuckets.localDay(midnight, timeZone: try XCTUnwrap(TimeZone(secondsFromGMT: 13 * 3600))), "2026-12-06")
        XCTAssertEqual(TelemetryBuckets.localDay(midnight, timeZone: try XCTUnwrap(TimeZone(secondsFromGMT: -10 * 3600))), "2026-12-05")
        // The evening UTC that is already tomorrow east of Greenwich, the reason day keys are never made with `toISOString`.
        let evening = midnight.advanced(by: -4 * 3600)
        XCTAssertEqual(TelemetryBuckets.localDay(evening, timeZone: try XCTUnwrap(TimeZone(secondsFromGMT: 3 * 3600))), "2026-12-05")
        XCTAssertEqual(TelemetryBuckets.localDay(evening, timeZone: try XCTUnwrap(TimeZone(secondsFromGMT: 4 * 3600))), "2026-12-06")
        XCTAssertEqual(TelemetryBuckets.localDay(Date(timeIntervalSince1970: 0), timeZone: try XCTUnwrap(TimeZone(secondsFromGMT: 0))), "1970-01-01")
    }

    // MARK: Usage counters

    func testTheInstallDateIsDecidedAsTheFixtureSays() throws {
        let cases = try fixture("telemetry-usage.json").field("resolveInstallDate").items
        XCTAssertFalse(cases.isEmpty)
        for row in cases {
            let stored = row.field("stored").text
            let keys = row.field("keys").items.compactMap(\.text)
            let resolved = TelemetryUsage.resolveInstallDate(storedText: stored, keys: keys, today: row.field("today").text ?? "")
            XCTAssertEqual(JSONValue.string(resolved.installDate), row.field("installDate"), "\(row)")
            XCTAssertEqual(resolved.write, row.field("write").flag, "\(row)")
        }
    }

    func testAnOpenIsCountedAsTheFixtureSays() throws {
        let cases = try fixture("telemetry-usage.json").field("recordOpen").items
        XCTAssertFalse(cases.isEmpty)
        for row in cases {
            let prev = row.field("prev")
            let state = UsageState(
                lastOpenAt: prev.field("lastOpenAt").number,
                day: prev.field("day").text,
                opensToday: Int(prev.field("opensToday").number ?? 0),
                activeDays: Int(prev.field("activeDays").number ?? 0)
            )
            let open = TelemetryUsage.recordOpen(prev: state, nowMs: row.field("nowMs").number ?? 0, today: row.field("today").text ?? "")
            let actual: JSONValue = try JSONValue.parse(StoredJSON.encode(open.next)) ?? .null
            XCTAssertEqual(actual, row.field("next"), "\(row)")
            XCTAssertEqual(JSONValue.number(Double(open.sessionIndex)), row.field("sessionIndex"), "\(row)")
            XCTAssertEqual(JSONValue.number(Double(open.activeDays)), row.field("activeDays"), "\(row)")
            XCTAssertEqual(open.sinceLastOpenMs.map(JSONValue.number) ?? .null, row.field("sinceLastOpenMs"), "\(row)")
        }
    }

    func testTheCohortPropertiesAreAsTheFixtureSays() throws {
        let cases = try fixture("telemetry-usage.json").field("installProps").items
        XCTAssertFalse(cases.isEmpty)
        for row in cases {
            let values = row.items.compactMap(\.text)
            XCTAssertEqual(values.count, 4, "\(row)")
            let props = TelemetryUsage.installProps(installDate: values[0], today: values[1])
            XCTAssertEqual(
                json(["install_week": .string(props.installWeek), "days_since_install": .string(props.daysSinceInstall)]),
                .object(["install_week": .string(values[2]), "days_since_install": .string(values[3])]),
                "\(values[0]) on \(values[1])"
            )
        }
    }

    // MARK: Properties

    func testPropertiesAreSanitizedAsTheFixtureSays() throws {
        let cases = try fixture("telemetry-props.json").items
        XCTAssertFalse(cases.isEmpty)
        for row in cases {
            XCTAssertEqual(
                json(sanitizeTelemetryProps(props(row.field("in")))),
                row.field("out"),
                row.field("name").text ?? ""
            )
        }
    }

    func testANumberThatIsNotFiniteAndAnAbsentValueAreDropped() {
        XCTAssertEqual(
            sanitizeTelemetryProps(["nan": .number(.nan), "inf": .number(.infinity), "gone": nil, "kept": "x"]),
            ["kept": .string("x")]
        )
    }

    func testLaterGroupsWinForTheSameKey() {
        XCTAssertEqual(
            mergedTelemetryProps([
                ["a": "event", "b": "event", "gone": nil],
                ["b": "cohort", "c": "cohort"],
                ["c": "plan", "d": "context"],
            ]),
            ["a": .string("event"), "b": .string("cohort"), "c": .string("plan"), "d": .string("context")]
        )
    }

    // MARK: PostHog's person properties

    func testTheAllowedPersonPropertiesAreTheOnesInTheFixture() throws {
        let actual = JSONValue.object(PostHogPersonProperties.allowedValues.mapValues { JSONValue.array($0.map(JSONValue.string)) })
        XCTAssertEqual(actual, try fixture("telemetry-person-properties.json").field("allowedValues"))
    }

    func testOnlyAllowedPersonPropertiesAreKeptAsTheFixtureSays() throws {
        let cases = try fixture("telemetry-person-properties.json").field("cases").items
        XCTAssertFalse(cases.isEmpty)
        for row in cases {
            let input = row.field("in").fields.compactMapValues(\.text)
            XCTAssertEqual(json(PostHogPersonProperties.sanitize(input).mapValues { TelemetryProp.string($0) }), row.field("out"), "\(row)")
        }
    }

    // MARK: Identity

    func testOnlyARevenueCatAnonymousIdIsAcceptedAsTheFixtureSays() throws {
        let fixture = try fixture("telemetry-identity.json")
        for id in fixture.field("revenueCatAnonymousIds").items.compactMap(\.text) {
            XCTAssertTrue(TelemetryIdentity.isRevenueCatAnonymousId(id), id)
        }
        let others = fixture.field("otherIds").items.compactMap(\.text)
        XCTAssertFalse(others.isEmpty)
        for id in others {
            XCTAssertFalse(TelemetryIdentity.isRevenueCatAnonymousId(id), "\(id.debugDescription)")
        }
        XCTAssertFalse(TelemetryIdentity.isRevenueCatAnonymousId(nil))
    }

    func testTheIdentityActAsTheFixtureSays() throws {
        let cases = try fixture("telemetry-identity.json").field("actions").items
        XCTAssertFalse(cases.isEmpty)
        for row in cases {
            let current = row.field("current")
            let action = TelemetryIdentity.action(
                currentDistinctId: current.field("distinctId").text ?? "",
                identified: current.field("identified").flag ?? false,
                revenueCatId: row.field("id").text
            )
            let id = row.field("id").text ?? ""
            switch row.field("action").text {
            case "none": XCTAssertEqual(action, .none, "\(row)")
            case "identify": XCTAssertEqual(action, .identify(id: id), "\(row)")
            case "switch": XCTAssertEqual(action, .switchPerson(id: id), "\(row)")
            case let other: XCTFail("Unknown action \(String(describing: other))")
            }
        }
    }

    func testACountThatIsAlreadyTheLargestDoesNotGrow() {
        let full = UsageState(lastOpenAt: 1, day: "2026-12-06", opensToday: Int.max, activeDays: Int.max)
        let sameDay = TelemetryUsage.recordOpen(prev: full, nowMs: 2, today: "2026-12-06")
        XCTAssertEqual(sameDay.next.opensToday, Int.max)
        XCTAssertEqual(sameDay.next.activeDays, Int.max)
        XCTAssertEqual(sameDay.sessionIndex, Int.max)
        let otherDay = TelemetryUsage.recordOpen(prev: full, nowMs: 2, today: "2026-12-07")
        XCTAssertEqual(otherDay.next.opensToday, 1)
        XCTAssertEqual(otherDay.next.activeDays, Int.max)
    }

    // MARK: Values from the bridge

    func testAValueFromJavaScriptBecomesThePropertyItIs() {
        XCTAssertEqual(TelemetryProp("goal" as Any), .string("goal"))
        XCTAssertEqual(TelemetryProp("" as Any), .string(""))
        XCTAssertEqual(TelemetryProp(2 as Any), .number(2))
        XCTAssertEqual(TelemetryProp(Int.max as Any), .number(Double(Int.max)))
        XCTAssertEqual(TelemetryProp(2.5 as Any), .number(2.5))
        XCTAssertEqual(TelemetryProp(-3 as Any), .number(-3))
        XCTAssertEqual(TelemetryProp(true as Any), .bool(true))
        XCTAssertEqual(TelemetryProp(false as Any), .bool(false))
        // A number that happens to be 0 or 1 is still a number.
        XCTAssertEqual(TelemetryProp(NSNumber(value: 0)), .number(0))
        XCTAssertEqual(TelemetryProp(NSNumber(value: 1)), .number(1))
        // Anything else is no property at all, so it is left out of the event.
        XCTAssertNil(TelemetryProp([1, 2] as Any))
        XCTAssertNil(TelemetryProp(["a": 1] as Any))
        XCTAssertNil(TelemetryProp(NSNull()))
        XCTAssertNil(TelemetryProp(Date(timeIntervalSince1970: 0) as Any))
    }
}

private extension JSONValue {
    var fields: [String: JSONValue] {
        if case .object(let members) = self { return members }
        return [:]
    }

    var items: [JSONValue] {
        if case .array(let values) = self { return values }
        return []
    }

    var text: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var number: Double? {
        if case .number(let value) = self { return value }
        return nil
    }

    var flag: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    var isNull: Bool { self == .null }

    func field(_ name: String) -> JSONValue { fields[name] ?? .null }
}
