import XCTest
import TaskLockKit

final class StoredValueLeniencyTests: XCTestCase {

    func testAMissingOptionalFieldReadsAsNothing() throws {
        let text = #"[{"id":"d1","title":"Brush teeth","emoji":"🪥","targetDays":[0,1,2,3,4,5,6],"time":"21:30","isLocking":true,"completedDates":["2026-11-19"]}]"#
        let dailies = try XCTUnwrap(StoredJSON.decode([Daily].self, text))
        XCTAssertEqual(dailies.count, 1)
        XCTAssertNil(dailies[0].barcode)
        XCTAssertNil(dailies[0].frozenDates)
        XCTAssertEqual(dailies[0].completedDates, ["2026-11-19"])
        XCTAssertEqual(dailies[0].time, "21:30")

        let allDay = try XCTUnwrap(StoredJSON.decode([Daily].self, #"[{"id":"d2","title":"Read","emoji":"📚","targetDays":[0],"isLocking":false,"completedDates":[]}]"#))
        XCTAssertNil(allDay[0].time)

        let nulls = try XCTUnwrap(StoredJSON.decode([Daily].self, #"[{"id":"d3","title":"Walk","emoji":"","targetDays":[0],"time":null,"isLocking":false,"barcode":null,"completedDates":null}]"#))
        XCTAssertNil(nulls[0].time)
        XCTAssertNil(nulls[0].barcode)
        XCTAssertNil(nulls[0].completedDates)
    }

    func testNullIsReadAsNoValueForEveryKeyThatCanHoldIt() {
        XCTAssertNil(StoredJSON.decode(FocusSession.self, "null"))
        XCTAssertNil(StoredJSON.decode(FocusTelemetryMarker.self, "null"))
        XCTAssertNil(StoredJSON.decode(EmergencyPass.self, "null"))
        XCTAssertNil(StoredJSON.decode(String.self, "null"))
        XCTAssertNil(StoredJSON.decode(FocusSession.self, nil))
        XCTAssertNil(StoredJSON.decode([ToDo].self, ""))
    }

    func testAnUnknownLocaleReadsAsEnglish() throws {
        XCTAssertEqual(StoredJSON.decode(AppLocale.self, #""xx""#), .en)
        XCTAssertEqual(StoredJSON.decode(AppLocale.self, "7"), .en)
        XCTAssertEqual(StoredJSON.decode(AppLocale.self, #""TR""#), .en)
        XCTAssertEqual(StoredJSON.decode(AppLocale.self, #""tr""#), .tr)
        XCTAssertEqual(AppLocale.allCases, [.en, .tr])
        XCTAssertEqual(try StoredJSON.encode(AppLocale.en), #""en""#)
        XCTAssertEqual(try StoredJSON.encode(AppLocale.tr), #""tr""#)
    }

    func testAnUnknownThemeReadsAsTheDefaultOne() throws {
        XCTAssertEqual(StoredJSON.decode(ShieldThemeId.self, #""neon""#)?.rawValue, "ember")
        XCTAssertEqual(StoredJSON.decode(ShieldThemeId.self, "false")?.rawValue, "ember")
        XCTAssertEqual(StoredJSON.decode(ShieldThemeId.self, #""ocean""#)?.rawValue, "ocean")
        XCTAssertEqual(try StoredJSON.encode(ShieldThemeId.fallback), #""ember""#)
        XCTAssertEqual(ShieldThemeId.knownIds, ShieldTheme.all.map(\.id))
        XCTAssertEqual(ShieldThemeId.knownIds.count, 5)
    }

    func testAPriorityThisBuildDoesNotKnowIsKeptAsItIs() throws {
        let task = try XCTUnwrap(StoredJSON.decode(ToDo.self, #"{"id":"t1","title":"T","completed":false,"date":"2026-12-05","priority":"urgent","isLocking":false}"#))
        XCTAssertEqual(task.priority, .other("urgent"))
        XCTAssertEqual(task.priority.rawValue, "urgent")
        XCTAssertEqual(try StoredJSON.encode(task.priority), #""urgent""#)
        XCTAssertEqual(try StoredJSON.encode(Priority.medium), #""medium""#)
        XCTAssertEqual(Priority("high"), .high)
    }

    func testAScheduledBlockMayHaveNoName() throws {
        let blocks = try XCTUnwrap(StoredJSON.decode([ScheduledBlock].self, #"[{"id":"b1","startTime":"09:00","endTime":"17:00","days":[1],"enabled":true}]"#))
        XCTAssertNil(blocks[0].label)
    }

    func testTextThatIsNotTheShapeReadsAsNothing() {
        let notTasks = [
            "", "not json", "[", "null", "{}", "[]]", #"[{"id":"t1"}]"#,
            #"{"id":"t1","title":"T","completed":false,"date":"2026-12-05","priority":"low","isLocking":false}"#,
            #"[{"id":"t1","title":"T","completed":"no","date":"2026-12-05","priority":"low","isLocking":false}]"#,
            #"[{"id":"t1","title":"T","completed":false,"date":7,"priority":"low","isLocking":false}]"#,
            #"[{"id":null,"title":"T","completed":false,"date":"2026-12-05","priority":"low","isLocking":false}]"#,
        ]
        for text in notTasks {
            XCTAssertNil(StoredJSON.decode([ToDo].self, text), "Read as to-dos: \(text)")
        }
        XCTAssertNil(StoredJSON.decode([Daily].self, ##"[{"id":"unrenderable","title":"Read","emoji":{},"color":"#FF6B35","targetDays":[0],"completedDates":[]}]"##))
        XCTAssertNil(StoredJSON.decode([ScheduledBlock].self, #"{"id":"b1"}"#))
        XCTAssertNil(StoredJSON.decode([ScheduledBlock].self, #"[{"id":"b1","startTime":"09:00","endTime":"17:00","days":[1,"2"],"enabled":true}]"#))
        XCTAssertNil(StoredJSON.decode(FocusSession.self, #"{"id":"f1"}"#))
        XCTAssertNil(StoredJSON.decode(EmergencyPass.self, #"{"date":"2026-12-05"}"#))

        let kept = try? XCTUnwrap(StoredJSON.decode(StoredList<Daily>.self, ##"[{"id":"unrenderable","title":"Read","emoji":{},"color":"#FF6B35","targetDays":[0],"completedDates":[]}]"##))
        XCTAssertEqual(kept?.items, [])
        XCTAssertEqual(kept?.unreadableCount, 1)
        XCTAssertNil(StoredJSON.decode(StoredList<ScheduledBlock>.self, #"{"id":"b1"}"#))
        XCTAssertNil(StoredJSON.decode(StoredList<ToDo>.self, "null"))
        XCTAssertNil(StoredJSON.decode(StoredList<ToDo>.self, "not json"))
    }

    func testAFlagIsOnlyReadFromABoolean() {
        XCTAssertEqual(StoredJSON.decode(Bool.self, "true"), true)
        XCTAssertEqual(StoredJSON.decode(Bool.self, "false"), false)
        XCTAssertNil(StoredJSON.decode(Bool.self, #""true""#))
        XCTAssertNil(StoredJSON.decode(Bool.self, "1"))
        XCTAssertNil(StoredJSON.decode(Bool.self, "{}"))
    }

    func testACountIsOnlyReadFromAWholeNumber() {
        XCTAssertEqual(StoredJSON.decode(Int.self, "1"), 1)
        XCTAssertNil(StoredJSON.decode(Int.self, "1.5"))
        XCTAssertNil(StoredJSON.decode(Int.self, #""1""#))
    }

    func testTheFirstLockingMarkerIsReadOnlyWhenItIsOne() throws {
        XCTAssertEqual(FirstLockingMarker.reading(#"{"user_set":false}"#), FirstLockingMarker(userSet: false))
        for text in [nil, "", "corrupt", "{}", "[]", #"{"user_set":"yes"}"#, #"{"other":true}"#] as [String?] {
            XCTAssertNil(FirstLockingMarker.reading(text), String(describing: text))
        }
        XCTAssertEqual(try StoredJSON.encode(FirstLockingMarker(userSet: true)), #"{"user_set":true}"#)
    }

    func testUsageCountersStartOverOnAnythingUnusable() {
        XCTAssertEqual(UsageState.reading(nil), UsageState.empty)
        XCTAssertEqual(UsageState.reading(""), UsageState.empty)
        XCTAssertEqual(UsageState.reading("corrupt"), UsageState.empty)
        XCTAssertEqual(UsageState.reading("[]"), UsageState.empty)
        XCTAssertEqual(UsageState.reading("{}"), UsageState.empty)
        XCTAssertEqual(UsageState.reading(#"{"v":2,"opensToday":5}"#), UsageState.empty)
        XCTAssertEqual(UsageState.reading(#"{"v":"1","opensToday":5}"#), UsageState.empty)
        XCTAssertEqual(UsageState.reading(#"{"v":1}"#), UsageState.empty)
        XCTAssertEqual(UsageState.empty, UsageState(lastOpenAt: nil, day: nil, opensToday: 0, activeDays: 0))
    }

    func testUsageFieldsOfTheWrongKindReadAsNothingAndTheOthersSurvive() throws {
        let partial = try XCTUnwrap(StoredJSON.decode(UsageState.self, #"{"v":1,"lastOpenAt":"soon","day":"yesterday","opensToday":2.5,"activeDays":4}"#))
        XCTAssertEqual(partial, UsageState(lastOpenAt: nil, day: nil, opensToday: 0, activeDays: 4))

        let odd = try XCTUnwrap(StoredJSON.decode(UsageState.self, #"{"v":1,"day":"Dec 5","opensToday":-3,"activeDays":-1}"#))
        XCTAssertEqual(odd, UsageState(day: nil, opensToday: 0, activeDays: 0))
        XCTAssertEqual(UsageState.reading(#"{"v":1,"day":"2026-13-45"}"#).day, "2026-13-45")
        XCTAssertEqual(UsageState.reading(#"{"v":1.0,"day":"2026-12-05","opensToday":1.0}"#), UsageState(day: "2026-12-05", opensToday: 1))
    }

    func testUsageCountersWriteTheVersionAndStableText() throws {
        let usage = UsageState(lastOpenAt: 1_765_231_200_000, day: "2026-12-05", opensToday: 3, activeDays: 4)
        let written = try StoredJSON.encode(usage)
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(written, #"{"v":1,"lastOpenAt":1765231200000,"day":"2026-12-05","opensToday":3,"activeDays":4}"#), written)
        XCTAssertTrue(written.hasPrefix(#"{"activeDays":4,"day":"2026-12-05","lastOpenAt":"#), written)
        XCTAssertTrue(written.hasSuffix(#""opensToday":3,"v":1}"#), written)
        XCTAssertEqual(try StoredJSON.encode(usage), written)
        XCTAssertEqual(try StoredJSON.encode(FocusTelemetryMarker(id: "a/b", ended: true)), #"{"ended":true,"id":"a/b"}"#)
    }

    func testTheDismissReasonCountsAsAskedForAnyTextAtAll() {
        XCTAssertFalse(DismissReasonAsked.isAsked(nil))
        XCTAssertTrue(DismissReasonAsked.isAsked(#"{"v":1}"#))
        XCTAssertTrue(DismissReasonAsked.isAsked(""))
        XCTAssertTrue(DismissReasonAsked.isAsked("not json"))
        XCTAssertTrue(DismissReasonAsked.isAsked("null"))
    }

    func testRevenueAttributesStartOverOnAnythingUnusable() {
        for text in [nil, "", "not json", "null", "[]", "7", #""x""#, #"{}"#, #"{"v":2,"sent":{"tl_onboarding":"completed"}}"#,
                     #"{"v":"1","sent":{}}"#, #"{"v":1}"#, #"{"v":1,"sent":null}"#, #"{"v":1,"sent":"x"}"#] {
            XCTAssertEqual(RevenueAttributesState.reading(text), .empty, text ?? "nil")
        }
    }

    func testRevenueAttributesKeepOnlyKnownKeysWithAllowedValues() throws {
        let text = #"{"v":1,"sent":{"tl_onboarding":"completed","tl_onboarding_x":"completed","tl_first_item":"typo","tl_try_now":3,"tl_install_week":"2026-W5","tl_first_shield":null},"pending":{"tl_install_week":"2026-W49","tl_paywall_dismiss":"skipped","extra":"x"},"future":true}"#
        XCTAssertEqual(
            RevenueAttributesState.reading(text),
            RevenueAttributesState(sent: ["tl_onboarding": "completed"], pending: ["tl_install_week": "2026-W49", "tl_paywall_dismiss": "skipped"])
        )
        XCTAssertEqual(
            RevenueAttributesState.reading(#"{"v":1,"sent":["tl_onboarding"],"pending":{"tl_try_now":"declined"}}"#),
            RevenueAttributesState(sent: [:], pending: ["tl_try_now": "declined"])
        )
        XCTAssertEqual(
            RevenueAttributesState.reading(#"{"v":1,"sent":{"tl_try_now":"declined"},"pending":"x"}"#),
            RevenueAttributesState(sent: ["tl_try_now": "declined"], pending: [:])
        )
        XCTAssertEqual(RevenueAttributesState.reading(#"{"v":1.0,"sent":{}}"#), .empty)
        XCTAssertEqual(
            RevenueAttributesState.reading(#"{"v":1,"sent":{"tl_onboarding":"completed"},"pending":{"tl_acquisition_channel":"social"}}"#),
            RevenueAttributesState(sent: ["tl_onboarding": "completed"], pending: ["tl_acquisition_channel": "social"])
        )
        XCTAssertFalse(RevenueAttributesState.isAllowed(key: "tl_acquisition_channel", value: "a podcast"))
        XCTAssertTrue(RevenueAttributesState.isAllowed(key: "tl_install_week", value: "pre"))
        XCTAssertFalse(RevenueAttributesState.isAllowed(key: "tl_install_week", value: "2026-w49"))
        XCTAssertFalse(RevenueAttributesState.isAllowed(key: "tl_install_week", value: "2026-W٤٩"))
        XCTAssertEqual(try StoredJSON.encode(RevenueAttributesState.empty), #"{"pending":{},"sent":{},"v":1}"#)
    }

    func testTheReviewStateStartsOverOnAnythingUnusable() {
        for text in [nil, "", "not json", "null", "[]", "1", #"{}"#, #"{"v":2,"unlockDays":5}"#, #"{"v":"1","unlockDays":5}"#] {
            XCTAssertEqual(ReviewPromptState.reading(text), .empty, text ?? "nil")
        }
    }

    func testReviewFieldsOfTheWrongKindReadAsNothingAndTheOthersSurvive() {
        XCTAssertEqual(
            ReviewPromptState.reading(#"{"v":1,"unlockDays":-2,"lastUnlockDay":"4 Dec","lastRequestedAt":"yesterday","lastRequestedVersion":110,"extra":[1]}"#),
            ReviewPromptState.empty
        )
        XCTAssertEqual(
            ReviewPromptState.reading(#"{"v":1,"unlockDays":2.5,"lastUnlockDay":"2026-12-04","lastRequestedAt":1765231200000.5,"lastRequestedVersion":"1.1.0"}"#),
            ReviewPromptState(unlockDays: 0, lastUnlockDay: "2026-12-04", lastRequestedAt: 1_765_231_200_000.5, lastRequestedVersion: "1.1.0")
        )
        XCTAssertEqual(ReviewPromptState.reading(#"{"v":1,"unlockDays":3.0}"#), ReviewPromptState(unlockDays: 3))
    }

    func testIntegersBeyondIntsRangeReadAsNothingAndNeverTrap() {
        let outOfRange = ["9223372036854775808", "9223372036854776000", "-9223372036854777856", "1e19", "-1e19", "1e300", "-1e300"]
        for number in outOfRange {
            XCTAssertEqual(UsageState.reading(#"{"v":\#(number)}"#), .empty, number)
            XCTAssertEqual(ReviewPromptState.reading(#"{"v":\#(number),"unlockDays":3}"#), .empty, number)
            XCTAssertEqual(RevenueAttributesState.reading(#"{"v":\#(number),"sent":{}}"#), .empty, number)
            XCTAssertNil(PageSessionRecord.reading(#"{"v":\#(number),"loadedAt":1,"aliveAt":1}"#), number)

            let usage = UsageState.reading(#"{"v":1,"opensToday":\#(number),"activeDays":\#(number)}"#)
            XCTAssertEqual(usage.opensToday, 0, number)
            XCTAssertEqual(usage.activeDays, 0, number)
            XCTAssertEqual(ReviewPromptState.reading(#"{"v":1,"unlockDays":\#(number)}"#).unlockDays, 0, number)
            let page = PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"ui":{"onboardingStep":\#(number)}}"#)
            XCTAssertNotNil(page, number)
            XCTAssertNil(page?.ui.onboardingStep, number)
        }
        XCTAssertEqual(UsageState.reading(#"{"v":1,"opensToday":1e400}"#).opensToday, 0)
        XCTAssertEqual(ReviewPromptState.reading(#"{"v":1,"unlockDays":-1e400}"#).unlockDays, 0)
        _ = PageSessionRecord.reading(#"{"v":1,"loadedAt":1e400,"aliveAt":1,"restoreCount":1e400}"#)
        XCTAssertEqual(UsageState.reading(#"{"v":1,"opensToday":"NaN","activeDays":"Infinity"}"#), UsageState(opensToday: 0, activeDays: 0))
    }

    func testWholeNumbersPastDoublePrecisionStillReadExactly() {
        XCTAssertEqual(UsageState.reading(#"{"v":1,"opensToday":9007199254740993}"#).opensToday, 9_007_199_254_740_993)
        XCTAssertEqual(ReviewPromptState.reading(#"{"v":1,"unlockDays":9007199254740993}"#).unlockDays, 9_007_199_254_740_993)
        XCTAssertEqual(UsageState.reading(#"{"v":1,"opensToday":9223372036854775807}"#).opensToday, Int.max)
    }

    func testPageCountsAreKeptLikeTheWebLayerKeepsThemAndNeverTrap() throws {
        func counts(_ restore: String, _ chain: String) throws -> (Int, Int) {
            let record = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"restoreCount":\#(restore),"chain":\#(chain)}"#))
            return (record.restoreCount, record.chain)
        }
        XCTAssertTrue(try counts("9007199254740992", "9007199254740993") == (9_007_199_254_740_992, 9_007_199_254_740_992))
        XCTAssertTrue(try counts("123456789012345", "9007199254740994") == (123_456_789_012_345, 9_007_199_254_740_994))
        XCTAssertTrue(try counts("9223372036854775808", "1e300") == (Int.max, Int.max))
        XCTAssertTrue(try counts("-1e300", "-9223372036854775809") == (0, 0))
        XCTAssertTrue(try counts("3.7", "0.2") == (3, 0))
    }

    func testTheTimeOfAnActionIsKeptOnlyWithAnActionThisBuildKnows() throws {
        let unknown = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":2,"lastAction":"mystery","lastActionAt":5}"#))
        XCTAssertNil(unknown.lastAction)
        XCTAssertNil(unknown.lastActionAt)
        let missing = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":2,"lastActionAt":5}"#))
        XCTAssertNil(missing.lastActionAt)
        let known = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":2,"lastAction":"tab_change","lastActionAt":5}"#))
        XCTAssertEqual(known.lastActionAt, 5)
    }

    func testFieldsThisBuildDoesNotKnowAreWrittenBackUnchanged() throws {
        let extra = #""note":"from a newer build","tags":[1,true,null,"x",{"k":[]}],"weight":2.5,"flag":false"#
        try TaskKitAssertions.roundTrips(
            #"[{"id":"t1","title":"T","completed":false,"date":"2026-12-05","priority":"medium","isLocking":true,\#(extra)}]"#,
            as: StoredList<ToDo>.self
        )
        try TaskKitAssertions.roundTrips(
            #"[{"id":"d1","title":"Walk","emoji":"🚶","targetDays":[1],"isLocking":false,"completedDates":[],\#(extra)}]"#,
            as: StoredList<Daily>.self
        )
        try TaskKitAssertions.roundTrips(
            ##"[{"id":"h1","title":"Read","emoji":"📖","completedDates":[],"color":"#FF6B35","targetDays":[1],\##(extra)}]"##,
            as: StoredList<Habit>.self
        )
        try TaskKitAssertions.roundTrips(
            #"[{"id":"b1","label":"Work","startTime":"09:00","endTime":"17:00","days":[1],"enabled":true,\#(extra)}]"#,
            as: StoredList<ScheduledBlock>.self
        )
        try TaskKitAssertions.roundTrips(
            #"{"id":"f1","duration":25,"startedAt":"a","endsAt":"b","completed":false,\#(extra)}"#,
            as: FocusSession.self
        )
        try TaskKitAssertions.roundTrips(#"{"date":"2026-12-05","expiresAt":1765231800000,\#(extra)}"#, as: EmergencyPass.self)

        let task = try XCTUnwrap(StoredJSON.decode(ToDo.self, #"{"id":"t1","title":"T","completed":false,"date":"2026-12-05","priority":"low","isLocking":true,"note":"n"}"#))
        XCTAssertEqual(task.unknownFields, ["note": .string("n")])
        var done = task
        done.completed = true
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(
            try StoredJSON.encode(done),
            #"{"id":"t1","title":"T","completed":true,"date":"2026-12-05","priority":"low","isLocking":true,"note":"n"}"#
        ))
    }

    func testAKnownFieldStoredAsNullIsWrittenBackAsNullUntilItHasAValue() throws {
        let text = #"[{"id":"d3","title":"Walk","emoji":"","targetDays":[0],"time":null,"isLocking":false,"barcode":null,"completedDates":null}]"#
        try TaskKitAssertions.roundTrips(text, as: StoredList<Daily>.self)
        try TaskKitAssertions.roundTrips(#"[{"id":"b1","label":null,"startTime":"09:00","endTime":"17:00","days":[1],"enabled":true}]"#, as: StoredList<ScheduledBlock>.self)

        var daily = try XCTUnwrap(StoredJSON.decode(StoredList<Daily>.self, text)?.items.first)
        XCTAssertNil(daily.time)
        daily.time = "07:00"
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(
            try StoredJSON.encode(daily),
            #"{"id":"d3","title":"Walk","emoji":"","targetDays":[0],"time":"07:00","isLocking":false,"barcode":null,"completedDates":null}"#
        ))
    }

    func testOneUnreadableItemNeverHidesOrDropsTheOthers() throws {
        let good1 = #"{"id":"t1","title":"First","completed":false,"date":"2026-12-05","priority":"medium","isLocking":true}"#
        let good2 = #"{"id":"t2","title":"Second","completed":true,"date":"2026-12-05","priority":"high","isLocking":false}"#
        let bad = [#"{"id":5,"title":"Bad id"}"#, #""a string""#, "null", "7", #"{"id":"t3","title":"T","completed":"no","date":"2026-12-05","priority":"low","isLocking":false}"#]
        let text = "[\(good1),\(bad.joined(separator: ",")),\(good2)]"

        let list = try XCTUnwrap(StoredJSON.decode(StoredList<ToDo>.self, text))
        XCTAssertEqual(list.items.map(\.id), ["t1", "t2"])
        XCTAssertEqual(list.unreadableCount, 5)
        XCTAssertFalse(list.isFullyReadable)
        XCTAssertEqual(list.entries.count, 7)
        if case .unreadable = list.entries[1] {} else { XCTFail("The second element should be kept unread") }
        try TaskKitAssertions.roundTrips(text, as: StoredList<ToDo>.self)

        for (key, type) in [("dailies", "Daily"), ("habits", "Habit"), ("schedules", "ScheduledBlock")] {
            let mixed = #"[{"id":"x"},1]"#
            switch type {
            case "Daily": XCTAssertEqual(StoredJSON.decode(StoredList<Daily>.self, mixed)?.unreadableCount, 2, key)
            case "Habit": XCTAssertEqual(StoredJSON.decode(StoredList<Habit>.self, mixed)?.unreadableCount, 2, key)
            default: XCTAssertEqual(StoredJSON.decode(StoredList<ScheduledBlock>.self, mixed)?.unreadableCount, 2, key)
            }
        }
        XCTAssertEqual(StoredJSON.decode(StoredList<ToDo>.self, "[]"), StoredList<ToDo>([]))
        XCTAssertTrue(StoredList<ToDo>([]).isFullyReadable)
    }

    func testSameJSONTellsTheKindsOfValuesApart() {
        XCTAssertFalse(TaskKitAssertions.meanTheSameJSON("true", "1"))
        XCTAssertFalse(TaskKitAssertions.meanTheSameJSON("false", "0"))
        XCTAssertFalse(TaskKitAssertions.meanTheSameJSON(#"{"a":true}"#, #"{"a":1}"#))
        XCTAssertFalse(TaskKitAssertions.meanTheSameJSON(#"{"a":"1"}"#, #"{"a":1}"#))
        XCTAssertFalse(TaskKitAssertions.meanTheSameJSON(#"{"a":null}"#, "{}"))
        XCTAssertFalse(TaskKitAssertions.meanTheSameJSON("[1,2]", "[2,1]"))
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(#"{"a":1,"b":[true,null]}"#, #"{"b":[true,null],"a":1.0}"#))
        XCTAssertFalse(TaskKitAssertions.meanTheSameJSON("not json", "not json"))
    }
}

private enum BackupFixture {
    static func rows() throws -> [(name: String, text: String, valid: Bool)] {
        try SharedJSON.array(SharedJSON.fixture(named: "settings.json")["backupValidity"]).map { value in
            let row = SharedJSON.object(value)
            return (SharedJSON.string(row["name"]) ?? "?", SharedJSON.string(row["text"]) ?? "", SharedJSON.bool(row["expect"]) ?? false)
        }
    }

    static func aFullBackup() throws -> String {
        try XCTUnwrap(rows().first { $0.name == "a full backup" }?.text)
    }
}

final class BackupArchiveTests: XCTestCase {
    private let suite = "test.tasklock.backup.archive"
    private var defaults: UserDefaults!
    private var store: PersistedStore!

    override func setUpWithError() throws {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testABackupIsValidWhenItsThreeListsAreArraysAndNothingElseIsChecked() throws {
        let rows = try BackupFixture.rows()
        XCTAssertEqual(rows.count, 15)
        XCTAssertEqual(rows.filter(\.valid).count, 6)
        for row in rows {
            XCTAssertEqual(BackupArchive.parse(row.text) != nil, row.valid, row.name)
        }
        XCTAssertNotNil(BackupArchive.parse(#"{"tasks":[],"habits":[],"dailies":[]}"#))
        XCTAssertNotNil(BackupArchive.parse(#"{"version":2,"tasks":[],"habits":[],"dailies":[]}"#))
        XCTAssertEqual(BackupArchive.version, 1)
        XCTAssertEqual(BackupArchive.automaticFileName, "tasklock_auto_backup.json")
    }

    func testParseKeepsWhatTheFileHolds() throws {
        let text = try BackupFixture.aFullBackup()
        let backup = try XCTUnwrap(BackupArchive.parse(text))
        XCTAssertEqual(backup.exportedAt, "2026-11-19T20:00:00.000Z")
        XCTAssertEqual(backup.fileName(appName: "Name"), "Name-backup-2026-11-19.json")
        let file = SharedJSON.object(try XCTUnwrap(JSONValue.parse(text)))
        XCTAssertEqual(JSONValue.array(backup.tasks), file["tasks"])
        XCTAssertEqual(JSONValue.array(backup.habits), file["habits"])
        XCTAssertEqual(JSONValue.array(backup.dailies), file["dailies"])
        XCTAssertEqual(backup.dailies.count, 1)
        XCTAssertEqual(SharedJSON.object(backup.dailies[0])["extra"], .string("kept"))
        let bare = try XCTUnwrap(BackupArchive.parse(#"{"tasks":[1],"habits":[],"dailies":[]}"#))
        XCTAssertNil(bare.exportedAt)
        XCTAssertEqual(bare.fileName(appName: "Name"), "Name-backup-.json")
        XCTAssertEqual(bare.tasks, [.number(1)])
        XCTAssertEqual(BackupArchive.fileName(exportedAt: "2026-11-19T20:00:00.000Z", appName: "Name"), "Name-backup-2026-11-19.json")
        XCTAssertEqual(BackupArchive.Backup(exportedAt: "2026-12-07T00:00:00.000Z", tasks: [], habits: [], dailies: []).fileName(appName: "Name"), "Name-backup-2026-12-07.json")
        XCTAssertEqual(BackupArchive.fileName(exportedAt: "2026-11-19T20:00:00.000Z", appName: "App"), "App-backup-2026-11-19.json")
    }

    func testTheFileIsBuiltFromTheThreeKeysAsTheyAreStored() throws {
        let tasks = #"[{"id":"t1","title":"T","completed":false,"date":"2026-12-06","priority":"medium","isLocking":true}]"#
        try store.setText(tasks, forKey: StoredKey.tasks.rawKey, origin: .web)
        try store.setText("[]", forKey: StoredKey.dailies.rawKey, origin: .web)
        try store.setText(#"{"id":"f1"}"#, forKey: StoredKey.focus.rawKey, origin: .web)

        let text = try BackupArchive.text(from: store, exportedAt: "2026-11-19T20:00:00.000Z")
        let file = SharedJSON.object(try XCTUnwrap(JSONValue.parse(text)))
        XCTAssertEqual(file.count, 5)
        XCTAssertEqual(file["version"], .number(1))
        XCTAssertEqual(file["exportedAt"], .string("2026-11-19T20:00:00.000Z"))
        XCTAssertEqual(file["tasks"], JSONValue.parse(tasks))
        XCTAssertEqual(file["habits"], .array([]), "a missing key is an empty list")
        XCTAssertEqual(file["dailies"], .array([]))
        XCTAssertNil(file["focus"])
        for unreadable in [#""not a list""#, "[{", ""] {
            try store.setText(unreadable, forKey: StoredKey.habits.rawKey, origin: .web)
            XCTAssertThrowsError(try BackupArchive.text(from: store, exportedAt: "x"), "a list that can't be read is never saved as an empty one")
        }
        XCTAssertEqual(BackupArchive.array("not json"), [])
        XCTAssertEqual(BackupArchive.array(nil), [])
        XCTAssertEqual(BackupArchive.array(#"{"a":1}"#), [])
    }

    func testRestoreWritesTheThreeKeysAndNothingElse() throws {
        try store.setText(#"[{"id":"old","title":"Old","completed":true,"date":"2026-12-01","priority":"low","isLocking":false}]"#, forKey: StoredKey.tasks.rawKey, origin: .web)
        try store.setText(#"[{"id":"h9"}]"#, forKey: StoredKey.habits.rawKey, origin: .web)
        try store.setText("null", forKey: StoredKey.dailies.rawKey, origin: .web)
        try store.setText("true", forKey: StoredKey.onboarded.rawKey, origin: .web)
        try store.setText(#"{"id":"f1","completed":false}"#, forKey: StoredKey.focus.rawKey, origin: .web)
        var changes: [PersistedStore.Change] = []
        let observation = store.observe { changes.append($0) }
        defer { observation.cancel() }
        let text = try BackupFixture.aFullBackup()
        let file = SharedJSON.object(try XCTUnwrap(JSONValue.parse(text)))

        try BackupArchive.restore(try XCTUnwrap(BackupArchive.parse(text)), in: store)

        XCTAssertEqual(changes.map(\.key), [StoredKey.tasks.rawKey, StoredKey.habits.rawKey, StoredKey.dailies.rawKey])
        XCTAssertTrue(changes.allSatisfy { $0.origin == .native })
        XCTAssertEqual(BackupArchive.writtenKeys, [.tasks, .habits, .dailies])
        for (key, list) in [(StoredKey.tasks, "tasks"), (.habits, "habits"), (.dailies, "dailies")] {
            let written = try XCTUnwrap(store.text(forKey: key.rawKey), key.rawValue)
            let expected = try StoredJSON.encode(file[list] ?? .array([]))
            XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(written, expected), "\(key) is the file's list")
            XCTAssertEqual(changes.first { $0.key == key.rawKey }?.text, written)
        }
        XCTAssertEqual(store.list(ToDo.self, for: .tasks)?.items.map(\.id), ["t1"])
        XCTAssertEqual(store.list(Habit.self, for: .habits)?.items.count, 0)
        XCTAssertEqual(store.list(Daily.self, for: .dailies)?.items.map(\.id), ["d1"])
        XCTAssertEqual(store.list(Daily.self, for: .dailies)?.unreadableCount, 0)
        let dailies = try SharedJSON.array(XCTUnwrap(JSONValue.parse(XCTUnwrap(store.text(forKey: StoredKey.dailies.rawKey)))))
        XCTAssertEqual(SharedJSON.object(dailies[0])["extra"], .string("kept"))
        XCTAssertEqual(try store.text(forKey: StoredKey.onboarded.rawKey), "true")
        XCTAssertEqual(try store.text(forKey: StoredKey.focus.rawKey), #"{"id":"f1","completed":false}"#)
        XCTAssertEqual(store.keys().count, 5)
    }

    func testRestoreBringsBackEvenWhatThisBuildCannotRead() throws {
        try store.setText(#"[{"id":"old"}]"#, forKey: StoredKey.dailies.rawKey, origin: .web)
        let text = try XCTUnwrap(try BackupFixture.rows().first { $0.name == "dailies is a list of anything" }?.text)
        let backup = try XCTUnwrap(BackupArchive.parse(text))
        XCTAssertEqual(backup.dailies.count, 5)

        try BackupArchive.restore(backup, in: store)

        let list = try XCTUnwrap(store.list(Daily.self, for: .dailies))
        XCTAssertTrue(list.items.isEmpty)
        XCTAssertEqual(list.unreadableCount, 5)
        let exported = SharedJSON.object(try XCTUnwrap(JSONValue.parse(try BackupArchive.text(from: store, exportedAt: "2026-12-07T00:00:00.000Z"))))
        XCTAssertEqual(exported["dailies"], JSONValue.array(backup.dailies))
    }

    func testAFailureBetweenTwoWritesStopsThereAndIsReported() throws {
        try store.setText(#"[{"id":"old"}]"#, forKey: StoredKey.tasks.rawKey, origin: .web)
        let habitsBefore = #"[{"id":"h1"}]"#
        try store.setText(habitsBefore, forKey: StoredKey.habits.rawKey, origin: .web)
        try store.setText("[]", forKey: StoredKey.dailies.rawKey, origin: .web)
        let backup = BackupArchive.Backup(exportedAt: nil, tasks: [.object(["id": .string("t1")])], habits: [.number(.infinity)], dailies: [])

        XCTAssertThrowsError(try BackupArchive.restore(backup, in: store))
        XCTAssertEqual(try store.text(forKey: StoredKey.tasks.rawKey), #"[{"id":"t1"}]"#)
        XCTAssertEqual(try store.text(forKey: StoredKey.habits.rawKey), habitsBefore)
        XCTAssertEqual(try store.text(forKey: StoredKey.dailies.rawKey), "[]")
    }
}

private struct BackupFilesFailure: Error {
    let what: String
}

private final class FakeBackupFiles: BackupFiles {
    var text: String?
    var failTemporaryWrite = false
    var failInstall = false
    var temporaryWrites: [String] = []
    var installs = 0
    private var temporary: String?

    func readAutomaticBackup() -> String? { text }

    func writeAutomaticBackupTemporarily(_ text: String) throws {
        if failTemporaryWrite {
            failTemporaryWrite = false
            throw BackupFilesFailure(what: "the temporary file")
        }
        temporaryWrites.append(text)
        temporary = text
    }

    func installAutomaticBackup() throws {
        let written = temporary
        temporary = nil
        guard let written else { throw BackupFilesFailure(what: "nothing to install") }
        if failInstall {
            failInstall = false
            throw BackupFilesFailure(what: "the move")
        }
        text = written
        installs += 1
    }
}

@MainActor
final class AutoBackupTests: XCTestCase {
    private let suite = "test.tasklock.backup.auto"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var files: FakeBackupFiles!
    private var clock: ManualClock!
    private var waiting: [(delay: TimeInterval, work: @MainActor () -> Void)] = []
    private var autoBackup: AutoBackup!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        files = FakeBackupFiles()
        clock = ManualClock()
        waiting = []
        autoBackup = makeAutoBackup()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func makeAutoBackup() -> AutoBackup {
        let clock = self.clock!
        return AutoBackup(store: store, files: files, now: { clock.now }) { [unowned self] delay, work in
            waiting.append((delay, work))
        }
    }

    private func runWaiting() {
        let due = waiting
        waiting = []
        for item in due { item.work() }
    }

    private func storedTime() throws -> String? { try store.text(forKey: StoredKey.lastBackup.rawKey) }

    private func installed() throws -> [String: JSONValue] {
        SharedJSON.object(try XCTUnwrap(JSONValue.parse(try XCTUnwrap(files.text))))
    }

    func testNothingIsWrittenBeforeTheDriverIsArmed() throws {
        XCTAssertFalse(autoBackup.armed)
        XCTAssertFalse(autoBackup.scheduled)
        try store.setText(#"[{"id":"t1"}]"#, forKey: StoredKey.tasks.rawKey, origin: .web)
        XCTAssertTrue(waiting.isEmpty)
        XCTAssertTrue(files.temporaryWrites.isEmpty)
        XCTAssertNil(files.text)
        XCTAssertNil(try storedTime())
        autoBackup.schedule()
        XCTAssertTrue(waiting.isEmpty)
        autoBackup.arm()
        autoBackup.arm()
        XCTAssertEqual(waiting.count, 1)
        XCTAssertTrue(autoBackup.armed)
    }

    func testTheFirstWriteComesFiveSecondsAfterArming() throws {
        let tasks = #"[{"id":"t1","title":"T","completed":false,"date":"2026-12-06","priority":"medium","isLocking":true}]"#
        try store.setText(tasks, forKey: StoredKey.tasks.rawKey, origin: .web)
        autoBackup.arm()
        XCTAssertTrue(autoBackup.scheduled)
        XCTAssertEqual(waiting.map(\.delay), [5])
        XCTAssertEqual(AutoBackup.delaySeconds, 5)
        XCTAssertNil(files.text, "nothing is written at once")
        XCTAssertNil(try storedTime())

        runWaiting()

        XCTAssertFalse(autoBackup.scheduled)
        let file = try installed()
        XCTAssertEqual(file["version"], .number(1))
        XCTAssertEqual(file["tasks"], JSONValue.parse(tasks))
        XCTAssertEqual(file["habits"], .array([]))
        XCTAssertEqual(file["dailies"], .array([]))
        XCTAssertEqual(SharedJSON.string(file["exportedAt"]), BlockerRules.isoString(clock.now))
        XCTAssertEqual(try storedTime(), try StoredJSON.encode(BlockerRules.isoString(clock.now)), "the JSON text of the ISO string")
        XCTAssertEqual(store.value(String.self, for: .lastBackup), BlockerRules.isoString(clock.now))
        XCTAssertEqual(autoBackup.lastBackup, clock.now)
        XCTAssertEqual(files.installs, 1)
    }

    func testQuickChangesMakeOneWriteWithTheNewestState() throws {
        autoBackup.arm()
        runWaiting()
        XCTAssertEqual(files.installs, 1)
        clock.advance(minutes: 1)
        try store.setText("[1]", forKey: StoredKey.tasks.rawKey, origin: .web)
        try store.setText("[2]", forKey: StoredKey.habits.rawKey, origin: .web)
        try store.setText("[3]", forKey: StoredKey.dailies.rawKey, origin: .web)
        XCTAssertEqual(waiting.count, 3, "each change asked for a delay")
        XCTAssertTrue(autoBackup.scheduled)

        runWaiting()

        XCTAssertEqual(files.installs, 2)
        XCTAssertEqual(files.temporaryWrites.count, 2)
        let file = try installed()
        XCTAssertEqual(file["tasks"], JSONValue.parse("[1]"))
        XCTAssertEqual(file["habits"], JSONValue.parse("[2]"))
        XCTAssertEqual(file["dailies"], JSONValue.parse("[3]"))
        XCTAssertEqual(store.value(String.self, for: .lastBackup), BlockerRules.isoString(clock.now))
        XCTAssertEqual(autoBackup.lastBackup, clock.now)
        XCTAssertFalse(autoBackup.scheduled)
    }

    func testOnlyTheThreeKeysScheduleAWrite() throws {
        XCTAssertEqual(AutoBackup.keysRead, Set([StoredKey.tasks, .habits, .dailies].map(\.rawKey)))
        XCTAssertEqual(AutoBackup.writtenKeys, [.lastBackup])
        autoBackup.arm()
        runWaiting()
        for key in [StoredKey.focus, .onboarded, .notificationsEnabled, .shieldTheme, .lastBackup, .strict] {
            try store.setText("true", forKey: key.rawKey, origin: .web)
        }
        XCTAssertTrue(waiting.isEmpty, "no other key starts a backup")
        try store.setText("[]", forKey: StoredKey.habits.rawKey, origin: .native)
        XCTAssertEqual(waiting.count, 1)
        runWaiting()
        try store.setText("[]", forKey: StoredKey.tasks.rawKey, origin: .web)
        try store.setText("[]", forKey: StoredKey.dailies.rawKey, origin: .web)
        runWaiting()
        XCTAssertEqual(files.installs, 3)
    }

    func testAnUnreadableListLeavesTheLastGoodFile() throws {
        try store.setText("[1]", forKey: StoredKey.tasks.rawKey, origin: .web)
        autoBackup.arm()
        runWaiting()
        let goodFile = files.text
        try store.setText("{", forKey: StoredKey.tasks.rawKey, origin: .web)
        runWaiting()
        XCTAssertEqual(files.text, goodFile)
        XCTAssertEqual(files.installs, 1)
    }

    func testAFailedWriteLeavesTheLastGoodFileAndStoresNoTime() throws {
        try store.setText("[1]", forKey: StoredKey.tasks.rawKey, origin: .web)
        autoBackup.arm()
        runWaiting()
        let goodFile = files.text
        let goodTime = try storedTime()
        let goodDate = autoBackup.lastBackup
        XCTAssertEqual(files.installs, 1)

        clock.advance(minutes: 1)
        files.failTemporaryWrite = true
        try store.setText("[2]", forKey: StoredKey.tasks.rawKey, origin: .web)
        runWaiting()
        XCTAssertEqual(files.text, goodFile)
        XCTAssertEqual(files.installs, 1)
        XCTAssertEqual(try storedTime(), goodTime)
        XCTAssertEqual(autoBackup.lastBackup, goodDate)
        XCTAssertFalse(autoBackup.scheduled, "the failed write is over; the next change asks for a new one")

        files.failInstall = true
        try store.setText("[3]", forKey: StoredKey.tasks.rawKey, origin: .web)
        runWaiting()
        XCTAssertEqual(files.text, goodFile)
        XCTAssertEqual(files.installs, 1)
        XCTAssertEqual(try storedTime(), goodTime)

        try store.setText("[4]", forKey: StoredKey.tasks.rawKey, origin: .web)
        runWaiting()
        XCTAssertEqual(files.installs, 2)
        XCTAssertNotEqual(files.text, goodFile)
        XCTAssertEqual(try installed()["tasks"], JSONValue.parse("[4]"))
        XCTAssertEqual(store.value(String.self, for: .lastBackup), BlockerRules.isoString(clock.now))
        XCTAssertEqual(autoBackup.lastBackup, clock.now)
    }

    func testTheStoredTimeIsReadInTheWebLayerSFormat() throws {
        XCTAssertNil(autoBackup.lastBackup, "absent")
        try store.setText("null", forKey: StoredKey.lastBackup.rawKey, origin: .web)
        XCTAssertNil(AutoBackup.storedLastBackup(in: store), "null")
        try store.setText("5", forKey: StoredKey.lastBackup.rawKey, origin: .web)
        XCTAssertNil(AutoBackup.storedLastBackup(in: store), "not text")
        try store.setText(#""yesterday""#, forKey: StoredKey.lastBackup.rawKey, origin: .web)
        XCTAssertNil(AutoBackup.storedLastBackup(in: store), "not a date")

        let stored = try TaskLockFixture.text("tl_last_backup")
        let iso = try XCTUnwrap(StoredJSON.decode(String.self, stored))
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let expected = try XCTUnwrap(formatter.date(from: iso))
        try store.setText(stored, forKey: StoredKey.lastBackup.rawKey, origin: .web)
        XCTAssertEqual(AutoBackup.storedLastBackup(in: store), expected)
        XCTAssertNil(autoBackup.lastBackup, "read at the start, before the key was there")
        autoBackup.refresh()
        XCTAssertEqual(autoBackup.lastBackup, expected)
        XCTAssertEqual(makeAutoBackup().lastBackup, expected)
    }
}

@MainActor
final class FirstRunBackupCheckTests: XCTestCase {
    private let suite = "test.tasklock.firstrun.backup"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var files: FakeBackupFiles!
    private var clock: ManualClock!
    private var waiting: [(delay: TimeInterval, work: @MainActor () -> Void)] = []
    private var autoBackup: AutoBackup!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        files = FakeBackupFiles()
        clock = ManualClock()
        waiting = []
        let clock = self.clock!
        autoBackup = AutoBackup(store: store, files: files, now: { clock.now }) { [unowned self] delay, work in
            waiting.append((delay, work))
        }
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func makeCheck(restore: ((BackupArchive.Backup) throws -> Void)? = nil) -> FirstRunBackupCheck {
        FirstRunBackupCheck(store: store, files: files, autoBackup: autoBackup, restore: restore)
    }

    private func runWaiting() {
        let due = waiting
        waiting = []
        for item in due { item.work() }
    }

    func testAnInstallOnboardedAlreadyIsHomeAndNothingIsLookedFor() throws {
        try FirstRunFlags.set(.onboarded, in: store)
        files.text = try BackupFixture.aFullBackup()
        let check = makeCheck()
        XCTAssertEqual(check.outcome, FirstRunOutcome(entry: .wait, backup: .pending), "until the check runs")

        let outcome = try XCTUnwrap(check.start())
        XCTAssertEqual(outcome, FirstRunOutcome(entry: .home, backup: BackupCheck.none))
        XCTAssertEqual(check.outcome, outcome)
        XCTAssertNil(check.start())
        XCTAssertEqual(check.outcome, outcome)
        XCTAssertTrue(autoBackup.armed)
        XCTAssertEqual(waiting.map(\.delay), [5])
        XCTAssertEqual(check.restore(), outcome)
        XCTAssertEqual(check.decline(), outcome)
        XCTAssertEqual(waiting.count, 1, "armed once")
        XCTAssertTrue(files.temporaryWrites.isEmpty)
        XCTAssertNil(try store.text(forKey: StoredKey.tasks.rawKey))
    }

    func testAFreshInstallWithNoBackupOrAnUnreadableOneGoesToTheOnboarding() throws {
        let check = makeCheck()
        let outcome = try XCTUnwrap(check.start())
        XCTAssertEqual(outcome, FirstRunOutcome(entry: .onboarding, backup: BackupCheck.none))
        XCTAssertTrue(autoBackup.armed, "the entry has left .wait")
        XCTAssertEqual(waiting.count, 1)
        XCTAssertNil(check.start())
        XCTAssertEqual(FirstRunFlags.read(.onboarded, in: store), false)
        files.text = #"{"version":1,"tasks":[],"dailies":[]}"#
        let noHabits = try XCTUnwrap(FirstRunBackupCheck(store: store, files: files).start())
        XCTAssertEqual(noHabits, FirstRunOutcome(entry: .onboarding, backup: BackupCheck.none))
        files.text = #"{"version":1,"exportedAt":"2026-12-07T00:00:00.000Z","tasks":[],"habits":[],"dailies":[]}"#
        let empty = try XCTUnwrap(FirstRunBackupCheck(store: store, files: files).start())
        XCTAssertEqual(empty, FirstRunOutcome(entry: .onboarding, backup: BackupCheck.none), "an empty backup has nothing to restore")
        files.text = "not json"
        let notJson = try XCTUnwrap(FirstRunBackupCheck(store: store, files: files).start())
        XCTAssertEqual(notJson.entry, .onboarding)
        XCTAssertEqual(notJson.backup, BackupCheck.none)
    }

    func testAFreshInstallWithABackupWaitsForTheAnswerAndNothingStarts() throws {
        files.text = try BackupFixture.aFullBackup()
        let check = makeCheck()
        let outcome = try XCTUnwrap(check.start())
        XCTAssertEqual(outcome, FirstRunOutcome(entry: .wait, backup: .pending))
        XCTAssertEqual(check.outcome, outcome)
        XCTAssertFalse(autoBackup.armed)
        XCTAssertTrue(waiting.isEmpty)
        XCTAssertTrue(files.temporaryWrites.isEmpty)
        XCTAssertEqual(store.keys(), [])
        XCTAssertNil(check.start(), "still once per process")
        XCTAssertEqual(check.outcome, outcome)
    }

    func testNotNowIsTheOnboardingAndNothingIsWritten() throws {
        files.text = try BackupFixture.aFullBackup()
        let check = makeCheck()
        _ = check.start()
        XCTAssertEqual(check.decline(), FirstRunOutcome(entry: .onboarding, backup: .declined))
        XCTAssertEqual(check.outcome, FirstRunOutcome(entry: .onboarding, backup: .declined))
        XCTAssertEqual(store.keys(), [])
        XCTAssertEqual(FirstRunFlags.read(.onboarded, in: store), false, "the onboarding's end sets the flag, not this")
        XCTAssertTrue(autoBackup.armed, "the entry has left .wait: the backup may start")
        XCTAssertEqual(waiting.count, 1)
        XCTAssertEqual(check.restore(), FirstRunOutcome(entry: .onboarding, backup: .declined))
        XCTAssertEqual(waiting.count, 1, "armed once")
        XCTAssertEqual(store.keys(), [])
    }

    func testRestoreWritesTheThreeKeysAsTheFileHoldsThemThenTheFlagAndIsHome() throws {
        try store.setText(#"[{"id":"first","title":"First","completed":false,"date":"2026-12-07","priority":"medium","isLocking":false}]"#, forKey: StoredKey.tasks.rawKey, origin: .web)
        files.text = try BackupFixture.aFullBackup()
        let check = makeCheck()
        _ = check.start()
        var changes: [PersistedStore.Change] = []
        let observation = store.observe { changes.append($0) }
        defer { observation.cancel() }
        let file = SharedJSON.object(try XCTUnwrap(JSONValue.parse(try BackupFixture.aFullBackup())))

        XCTAssertEqual(check.restore(), FirstRunOutcome(entry: .home, backup: .restored))
        XCTAssertEqual(check.outcome.entry, .home)

        XCTAssertEqual(changes.map(\.key), [StoredKey.tasks.rawKey, StoredKey.habits.rawKey, StoredKey.dailies.rawKey, StoredKey.onboarded.rawKey])
        XCTAssertTrue(changes.allSatisfy { $0.origin == .native })
        for (key, list) in [(StoredKey.tasks, "tasks"), (.habits, "habits"), (.dailies, "dailies")] {
            let written = try XCTUnwrap(store.text(forKey: key.rawKey), key.rawValue)
            let expected = try StoredJSON.encode(file[list] ?? .array([]))
            XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(written, expected), "\(key) is the file's list")
            XCTAssertEqual(changes.first { $0.key == key.rawKey }?.text, written)
        }
        XCTAssertEqual(store.list(ToDo.self, for: .tasks)?.items.map(\.id), ["t1"], "the install's own item is gone: the backup is whole")
        XCTAssertEqual(store.list(Daily.self, for: .dailies)?.items.map(\.id), ["d1"])
        XCTAssertEqual(try store.text(forKey: StoredKey.onboarded.rawKey), "true")
        XCTAssertEqual(FirstRunFlags.read(.onboarded, in: store), true)
        XCTAssertEqual(store.keys().count, 4, "nothing else was written")
        XCTAssertTrue(autoBackup.armed)
        XCTAssertEqual(waiting.count, 1)
        XCTAssertTrue(files.temporaryWrites.isEmpty)
        XCTAssertEqual(check.restore(), FirstRunOutcome(entry: .home, backup: .restored))
        XCTAssertEqual(changes.count, 4)
        runWaiting()
        let backedUp = SharedJSON.object(try XCTUnwrap(JSONValue.parse(try XCTUnwrap(files.text))))
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(try StoredJSON.encode(backedUp["tasks"] ?? .null), try StoredJSON.encode(file["tasks"] ?? .null)))
        XCTAssertEqual(files.installs, 1)
        let again = try XCTUnwrap(FirstRunBackupCheck(store: store, files: files).start())
        XCTAssertEqual(again, FirstRunOutcome(entry: .home, backup: BackupCheck.none))
    }

    func testAFailedRestoreIsReportedAndTheOnboardingFollows() throws {
        files.text = try BackupFixture.aFullBackup()
        let check = makeCheck(restore: { _ in throw BackupFilesFailure(what: "the restore") })
        _ = check.start()
        XCTAssertEqual(check.restore(), FirstRunOutcome(entry: .onboarding, backup: .restoreFailed))
        XCTAssertEqual(store.keys(), [], "the stand-in wrote nothing")
        XCTAssertEqual(FirstRunFlags.read(.onboarded, in: store), false, "the flag follows the restore, and is not set when it failed")
        XCTAssertTrue(autoBackup.armed, "the onboarding may start the backup")
        XCTAssertEqual(waiting.count, 1)
        XCTAssertEqual(check.decline(), FirstRunOutcome(entry: .onboarding, backup: .restoreFailed))
        var restored: [StoredKey] = []
        let store = self.store!
        let partial = makeCheck(restore: { backup in
            restored = [StoredKey.tasks]
            try BackupArchive.restore(BackupArchive.Backup(exportedAt: nil, tasks: backup.tasks, habits: [.number(.infinity)], dailies: backup.dailies), in: store)
        })
        _ = partial.start()
        XCTAssertEqual(partial.restore(), FirstRunOutcome(entry: .onboarding, backup: .restoreFailed))
        XCTAssertEqual(restored, [StoredKey.tasks])
        XCTAssertEqual(FirstRunFlags.read(.onboarded, in: store), false)
        XCTAssertNotNil(try store.text(forKey: StoredKey.tasks.rawKey), "the first write stayed, as the web layer's would have")
    }
}

final class ShieldSettingsRulesTests: XCTestCase {
    private let suite = "test.tasklock.shield.settings"
    private var defaults: UserDefaults!
    private var store: PersistedStore!
    private var fixture: [String: JSONValue] = [:]

    override func setUpWithError() throws {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = PersistedStore(preferences: PreferencesStore(defaults: defaults))
        fixture = try SharedJSON.fixture(named: "settings.json")
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private var themes: [String: JSONValue] { SharedJSON.object(fixture["themes"]) }
    private var themeKey: String { StoredKey.shieldTheme.rawKey }
    private var messageKey: String { StoredKey.shieldMessage.rawKey }

    func testTheThemesAreTheWebLayerS() {
        let rows = SharedJSON.array(themes["themes"]).map(SharedJSON.object)
        XCTAssertEqual(rows.count, 5)
        XCTAssertEqual(rows.count, ShieldSettingsRules.themes.count)
        for (row, theme) in zip(rows, ShieldSettingsRules.themes) {
            XCTAssertEqual(theme.id, SharedJSON.string(row["id"]))
            XCTAssertEqual(theme.accent, SharedJSON.string(row["accent"]))
            XCTAssertEqual(theme.background, SharedJSON.string(row["background"]))
            XCTAssertEqual(theme.buttonText, SharedJSON.string(row["buttonText"]))
        }
        XCTAssertEqual(ShieldSettingsRules.themes.map(\.id), ["ember", "ocean", "forest", "dusk", "mono"])
        XCTAssertEqual(ShieldSettingsRules.defaultThemeId, "ember")
        XCTAssertEqual(ShieldSettingsRules.messageMax, 100)
        XCTAssertEqual(ShieldThemeId.knownIds, ShieldSettingsRules.themes.map(\.id))
        XCTAssertEqual(ShieldTheme.all.map(\.id), ShieldSettingsRules.themes.map(\.id))
    }

    func testTheGatesMatchTheReference() {
        for value in SharedJSON.array(themes["premiumTheme"]) {
            let row = SharedJSON.object(value)
            let id = SharedJSON.string(row["id"]) ?? ""
            XCTAssertEqual(ShieldSettingsRules.isPremiumTheme(id), SharedJSON.bool(row["expect"]) ?? false, id)
        }
        for value in SharedJSON.array(themes["byId"]) {
            let row = SharedJSON.object(value)
            let id = SharedJSON.string(row["id"]) ?? ""
            let expect = SharedJSON.string(row["expect"]) ?? ""
            if let theme = ShieldSettingsRules.theme(id: id) {
                XCTAssertEqual(theme.id, expect)
            } else {
                XCTAssertEqual(expect, ShieldSettingsRules.defaultThemeId, "an unknown id reads as the default there")
            }
        }
        for value in SharedJSON.array(themes["use"]) {
            let row = SharedJSON.object(value)
            let id = SharedJSON.string(row["id"]) ?? ""
            let isPremium = SharedJSON.bool(row["isPremium"]) ?? false
            XCTAssertEqual(ShieldSettingsRules.canUseTheme(id, isPremium: isPremium), SharedJSON.bool(row["expect"]) ?? false, "\(id), premium \(isPremium)")
        }
        for value in SharedJSON.array(themes["canMessage"]) {
            let row = SharedJSON.object(value)
            let isPremium = SharedJSON.bool(row["isPremium"]) ?? false
            XCTAssertEqual(ShieldSettingsRules.canSetMessage(isPremium: isPremium), SharedJSON.bool(row["expect"]) ?? false, "premium \(isPremium)")
        }
        XCTAssertEqual(ShieldSettingsRules.theme(id: "ember"), ShieldSettingsRules.themes[0])
        XCTAssertNil(ShieldSettingsRules.theme(id: "nope"))
        XCTAssertNil(ShieldSettingsRules.theme(id: ""))
        XCTAssertTrue(ShieldSettingsRules.canUseTheme("ember", isPremium: false))
        XCTAssertFalse(ShieldSettingsRules.canUseTheme("ocean", isPremium: false))
        XCTAssertTrue(ShieldSettingsRules.canUseTheme("ocean", isPremium: true))
        XCTAssertFalse(ShieldSettingsRules.canUseTheme("nope", isPremium: true))
        XCTAssertFalse(ShieldSettingsRules.canSetMessage(isPremium: false))
        XCTAssertTrue(ShieldSettingsRules.canSetMessage(isPremium: true))
    }

    func testTheSavedChoicesAreReadLeniently() throws {
        XCTAssertEqual(ShieldSettingsRules.readPrefs(in: store), ShieldSettingsRules.defaultPrefs)
        XCTAssertEqual(ShieldSettingsRules.defaultPrefs, ShieldSettingsRules.Prefs(theme: "ember", message: ""))
        try store.setText(#""ocean""#, forKey: themeKey, origin: .web)
        try store.setText(#""Hi""#, forKey: messageKey, origin: .web)
        XCTAssertEqual(ShieldSettingsRules.readPrefs(in: store), ShieldSettingsRules.Prefs(theme: "ocean", message: "Hi"))
        try store.setText("5", forKey: themeKey, origin: .web)
        try store.setText("null", forKey: messageKey, origin: .web)
        XCTAssertEqual(ShieldSettingsRules.readPrefs(in: store), ShieldSettingsRules.Prefs(theme: "ember", message: ""))
        XCTAssertEqual(try store.text(forKey: themeKey), "5")
        try store.setText(#"{"a":1}"#, forKey: messageKey, origin: .web)
        XCTAssertEqual(ShieldSettingsRules.readPrefs(in: store).message, "")
        try store.setText("false", forKey: themeKey, origin: .web)
        XCTAssertEqual(ShieldSettingsRules.readPrefs(in: store).theme, "ember")
        let saved = ShieldSettingsRules.Prefs(theme: "ocean", message: "Hi")
        XCTAssertEqual(ShieldSettingsRules.shownTheme(saved, isPremium: true), "ocean")
        XCTAssertEqual(ShieldSettingsRules.shownTheme(saved, isPremium: false), "ember")
        XCTAssertEqual(ShieldSettingsRules.shownMessage(saved, isPremium: true), "Hi")
        XCTAssertEqual(ShieldSettingsRules.shownMessage(saved, isPremium: false), "")
        XCTAssertEqual(ShieldSettingsRules.shownTheme(ShieldSettingsRules.Prefs(theme: "neon", message: ""), isPremium: true), "ember", "an id that is not a theme")
    }

    func testSetThemeWritesTheIdAndAnswersTheEvent() throws {
        let event = try ShieldSettingsRules.setTheme("ocean", in: store)
        XCTAssertEqual(try store.text(forKey: themeKey), #""ocean""#)
        XCTAssertEqual(store.value(ShieldThemeId.self, for: .shieldTheme)?.rawValue, "ocean", "the block screen reads it")
        XCTAssertEqual(event, ShieldSettingsRules.Event(event: .shieldCustomized, props: ["setting": .string("theme"), "theme": .string("ocean")]))
        XCTAssertEqual(event.event.rawValue, "shield_customized")
        XCTAssertNotNil(try ShieldSettingsRules.setTheme("ocean", in: store))
        XCTAssertEqual(ShieldSettingsRules.writtenKeys, [.shieldTheme, .shieldMessage])
    }

    func testSetMessageNormalizesSkipsTheUnchangedAndNeverCarriesTheText() throws {
        var changes: [PersistedStore.Change] = []
        let observation = store.observe { changes.append($0) }
        defer { observation.cancel() }

        let set = try XCTUnwrap(ShieldSettingsRules.setMessage("  Hi" + "\n" + "  there  ", in: store))
        XCTAssertEqual(try store.text(forKey: messageKey), #""Hi there""#)
        XCTAssertEqual(set.event, .shieldCustomized)
        XCTAssertEqual(set.props, ["setting": .string("message"), "has_message": .bool(true)])
        XCTAssertEqual(changes.map(\.key), [messageKey])
        XCTAssertTrue(changes.allSatisfy { $0.origin == .native })
        XCTAssertNil(try ShieldSettingsRules.setMessage("Hi   there", in: store))
        XCTAssertEqual(changes.count, 1)
        let cleared = try XCTUnwrap(ShieldSettingsRules.setMessage("   ", in: store))
        XCTAssertEqual(try store.text(forKey: messageKey), #""""#)
        XCTAssertEqual(cleared.props, ["setting": .string("message"), "has_message": .bool(false)])
        let long = try XCTUnwrap(ShieldSettingsRules.setMessage(String(repeating: "a", count: 120), in: store))
        XCTAssertEqual(store.value(String.self, for: .shieldMessage)?.count, 100)
        XCTAssertEqual(long.props["has_message"], .bool(true))
        XCTAssertEqual(Set(long.props.keys), ["setting", "has_message"])
        try store.setText("5", forKey: messageKey, origin: .web)
        XCTAssertNotNil(try ShieldSettingsRules.setMessage("Hi", in: store))
        XCTAssertEqual(try store.text(forKey: messageKey), #""Hi""#)
        try store.setText("null", forKey: messageKey, origin: .web)
        XCTAssertNil(try ShieldSettingsRules.setMessage("", in: store))
        XCTAssertEqual(try store.text(forKey: messageKey), "null")
    }

    func testTheEventIsSentOnceThroughTelemetry() throws {
        let clock = ManualClock()
        let transport = FakeCaptureTransport()
        let sink = RecordingTelemetrySink()
        let telemetry = SharedJSON.telemetry(store: store, clock: clock, transport: transport, sink: sink)

        telemetry.track(try ShieldSettingsRules.setTheme("ocean", in: store))
        telemetry.track(try ShieldSettingsRules.setMessage("Hi", in: store))
        telemetry.track(try ShieldSettingsRules.setMessage("Hi", in: store))
        telemetry.track(ShieldSettingsRules.Event?.none)

        XCTAssertEqual(sink.events.map(\.event), ["shield_customized", "shield_customized"])
        XCTAssertEqual(sink.events[0].props["setting"], .string("theme"))
        XCTAssertEqual(sink.events[0].props["theme"], .string("ocean"))
        XCTAssertEqual(sink.events[1].props["setting"], .string("message"))
        XCTAssertEqual(sink.events[1].props["has_message"], .bool(true))
        XCTAssertNil(sink.events[1].props["message"], "never the text")
    }
}

final class RevenueAttributesRulesTests: XCTestCase {
    func testSanitizeKeepsOnlyTheListedKeysWithTheirAllowedValues() {
        XCTAssertEqual(
            RevenueAttributesRules.sanitize([
                "tl_onboarding": "completed",
                "tl_first_item": "typed",
                "tl_try_now": "locked_by_item",
                "tl_first_shield": "focus",
                "tl_paywall_dismiss": "too_expensive",
                "tl_install_week": "2026-W49",
            ]),
            [
                "tl_onboarding": "completed",
                "tl_first_item": "typed",
                "tl_try_now": "locked_by_item",
                "tl_first_shield": "focus",
                "tl_paywall_dismiss": "too_expensive",
                "tl_install_week": "2026-W49",
            ]
        )
    }

    func testSanitizeDropsFreeTextUnknownKeysReservedKeysAndUnknownInstallWeeks() {
        XCTAssertEqual(
            RevenueAttributesRules.sanitize([
                "tl_first_item": "Send the invoice",
                "$email": "someone@example.com",
                "tl_app": "Instagram",
                "tl_install_week": "unknown",
            ]),
            [:]
        )
        XCTAssertEqual(RevenueAttributesRules.sanitize(["tl_install_week": "pre"]), ["tl_install_week": "pre"])
        XCTAssertEqual(RevenueAttributesRules.sanitize(["tl_install_week": "2026-12-04"]), [:])
    }

    func testAllowsOnlyShortEnumValuesSoNoPIICanFitTheList() {
        for values in RevenueAttributesState.allowedValues.values {
            for value in values {
                XCTAssertEqual(value.range(of: "^[a-z_]{2,20}$", options: .regularExpression) != nil, true, value)
            }
        }
    }

    func testUpdateWritesOnlyWhatChanged() {
        XCTAssertNil(RevenueAttributesRules.update(wanted: ["tl_onboarding": "completed"], sent: ["tl_onboarding": "completed"]))
        XCTAssertEqual(
            RevenueAttributesRules.update(wanted: ["tl_onboarding": "completed", "tl_try_now": "started"], sent: ["tl_onboarding": "completed"]),
            ["tl_try_now": "started"]
        )
    }

    func testSetOnceKeepsTheFirstValueOfAMilestone() {
        let known = RevenueAttributesRules.known(in: RevenueAttributesState(sent: [:], pending: ["tl_onboarding": "skipped"]))
        XCTAssertEqual(RevenueAttributesRules.freshOnce(["tl_onboarding": "completed", "tl_first_item": "none"], known: known), ["tl_first_item": "none"])
        let confirmed = RevenueAttributesRules.known(in: RevenueAttributesState(sent: ["tl_first_item": "typed"], pending: [:]))
        XCTAssertEqual(RevenueAttributesRules.freshOnce(["tl_first_item": "none"], known: confirmed), [:])
    }

    func testThePersonPropertiesAreTheAttributesWithoutTheirPrefix() {
        XCTAssertEqual(
            RevenueAttributesRules.personProperties(from: ["tl_onboarding": "completed", "tl_try_now": "declined"]),
            ["onboarding": "completed", "try_now": "declined"]
        )
        XCTAssertEqual(RevenueAttributesRules.personProperties(from: ["plan": "free", "tl": "x", "other": "y"]), [:])
        XCTAssertEqual(RevenueAttributesRules.personProperties(from: [:]), [:])
        XCTAssertEqual(
            RevenueAttributesRules.personProperties(from: RevenueAttributesRules.sanitize(["tl_first_item": "Send the invoice", "tl_try_now": "started"])),
            ["try_now": "started"]
        )
    }
}
