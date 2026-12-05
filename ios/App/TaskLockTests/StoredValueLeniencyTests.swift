import XCTest
import TaskLockKit

/// How the models treat stored text: lenient exactly where the web layer is
/// lenient, and where it is not, nothing is invented. A value that does not
/// decode is nothing (`nil`); the stored text itself is never changed by a
/// read.
final class StoredValueLeniencyTests: XCTestCase {

    // MARK: Where the web layer tolerates, the model tolerates

    func testAMissingOptionalFieldReadsAsNothing() throws {
        // A routine as the 1.0 release stored it: no barcode and no frozen days.
        let text = #"[{"id":"d1","title":"Brush teeth","emoji":"🪥","targetDays":[0,1,2,3,4,5,6],"time":"21:30","isLocking":true,"completedDates":["2026-11-19"]}]"#
        let dailies = try XCTUnwrap(StoredJSON.decode([Daily].self, text))
        XCTAssertEqual(dailies.count, 1)
        XCTAssertNil(dailies[0].barcode)
        XCTAssertNil(dailies[0].frozenDates)
        XCTAssertEqual(dailies[0].completedDates, ["2026-11-19"])
        XCTAssertEqual(dailies[0].time, "21:30")

        // A routine for the whole day has no start time at all.
        let allDay = try XCTUnwrap(StoredJSON.decode([Daily].self, #"[{"id":"d2","title":"Read","emoji":"📚","targetDays":[0],"isLocking":false,"completedDates":[]}]"#))
        XCTAssertNil(allDay[0].time)

        // A written `null` is nothing too, not a crash.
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
        // Absent is the same thing.
        XCTAssertNil(StoredJSON.decode(FocusSession.self, nil))
        XCTAssertNil(StoredJSON.decode([ToDo].self, ""))
    }

    func testAnUnknownLocaleReadsAsEnglish() throws {
        XCTAssertEqual(StoredJSON.decode(AppLocale.self, #""xx""#), .en)
        XCTAssertEqual(StoredJSON.decode(AppLocale.self, "7"), .en)
        XCTAssertEqual(StoredJSON.decode(AppLocale.self, #""TR""#), .en)
        XCTAssertEqual(StoredJSON.decode(AppLocale.self, #""tr""#), .tr)
        XCTAssertEqual(AppLocale.allCases, [.en, .tr])
        // Written back, it is a locale the web layer knows.
        XCTAssertEqual(try StoredJSON.encode(AppLocale.en), #""en""#)
        XCTAssertEqual(try StoredJSON.encode(AppLocale.tr), #""tr""#)
    }

    func testAnUnknownThemeReadsAsTheDefaultOne() throws {
        XCTAssertEqual(StoredJSON.decode(ShieldThemeId.self, #""neon""#)?.rawValue, "ember")
        XCTAssertEqual(StoredJSON.decode(ShieldThemeId.self, "false")?.rawValue, "ember")
        XCTAssertEqual(StoredJSON.decode(ShieldThemeId.self, #""ocean""#)?.rawValue, "ocean")
        XCTAssertEqual(try StoredJSON.encode(ShieldThemeId.fallback), #""ember""#)
        // The ids are the block screen's themes, all of them and no others.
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

    // MARK: Where the web layer does not tolerate, nothing is invented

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
        // The routine that takes the web layer's Dailies tab down (an emoji
        // that is not text) is nothing here as well, instead of a guess.
        XCTAssertNil(StoredJSON.decode([Daily].self, ##"[{"id":"unrenderable","title":"Read","emoji":{},"color":"#FF6B35","targetDays":[0],"completedDates":[]}]"##))
        XCTAssertNil(StoredJSON.decode([ScheduledBlock].self, #"{"id":"b1"}"#))
        XCTAssertNil(StoredJSON.decode([ScheduledBlock].self, #"[{"id":"b1","startTime":"09:00","endTime":"17:00","days":[1,"2"],"enabled":true}]"#))
        XCTAssertNil(StoredJSON.decode(FocusSession.self, #"{"id":"f1"}"#))
        XCTAssertNil(StoredJSON.decode(EmergencyPass.self, #"{"date":"2026-12-05"}"#))

        // As a stored list, the key's model, each of those items is kept unread, not guessed at and not dropped.
        let kept = try? XCTUnwrap(StoredJSON.decode(StoredList<Daily>.self, ##"[{"id":"unrenderable","title":"Read","emoji":{},"color":"#FF6B35","targetDays":[0],"completedDates":[]}]"##))
        XCTAssertEqual(kept?.items, [])
        XCTAssertEqual(kept?.unreadableCount, 1)
        // Text that is not an array is still not a list.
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

    // MARK: Usage counters

    func testTheFirstLockingMarkerIsReadOnlyWhenItIsOne() throws {
        XCTAssertEqual(FirstLockingMarker.reading(#"{"user_set":false}"#), FirstLockingMarker(userSet: false))
        // Anything else is nothing: absent, as on an install whose first item is older than P1-14.
        for text in [nil, "", "corrupt", "{}", "[]", #"{"user_set":"yes"}"#, #"{"other":true}"#] as [String?] {
            XCTAssertNil(FirstLockingMarker.reading(text), String(describing: text))
        }
        // Written back, it has the one key the web layer reads.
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

        // A day that is not written as a day is nothing; a negative count is zero.
        let odd = try XCTUnwrap(StoredJSON.decode(UsageState.self, #"{"v":1,"day":"Dec 5","opensToday":-3,"activeDays":-1}"#))
        XCTAssertEqual(odd, UsageState(day: nil, opensToday: 0, activeDays: 0))
        // The shape is all the web layer asks of a day, so it is all this asks.
        XCTAssertEqual(UsageState.reading(#"{"v":1,"day":"2026-13-45"}"#).day, "2026-13-45")
        // 1.0 is 1, as JavaScript reads it.
        XCTAssertEqual(UsageState.reading(#"{"v":1.0,"day":"2026-12-05","opensToday":1.0}"#), UsageState(day: "2026-12-05", opensToday: 1))
    }

    func testUsageCountersWriteTheVersionAndStableText() throws {
        let usage = UsageState(lastOpenAt: 1_765_231_200_000, day: "2026-12-05", opensToday: 3, activeDays: 4)
        let written = try StoredJSON.encode(usage)
        XCTAssertTrue(TaskKitAssertions.meanTheSameJSON(written, #"{"v":1,"lastOpenAt":1765231200000,"day":"2026-12-05","opensToday":3,"activeDays":4}"#), written)
        XCTAssertTrue(written.hasPrefix(#"{"activeDays":4,"day":"2026-12-05","lastOpenAt":"#), written)
        XCTAssertTrue(written.hasSuffix(#""opensToday":3,"v":1}"#), written)
        XCTAssertEqual(try StoredJSON.encode(usage), written)
        // Slashes are not escaped, as in the web layer's own text.
        XCTAssertEqual(try StoredJSON.encode(FocusTelemetryMarker(id: "a/b", ended: true)), #"{"ended":true,"id":"a/b"}"#)
    }

    // MARK: The keys P1-17 added

    func testTheDismissReasonCountsAsAskedForAnyTextAtAll() {
        // As `parseAsked`: asking twice is worse than not asking, so even unreadable text counts.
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
        // `sent` as a list is an object to JavaScript, with nothing in it; `pending` that is not an object is nothing.
        XCTAssertEqual(
            RevenueAttributesState.reading(#"{"v":1,"sent":["tl_onboarding"],"pending":{"tl_try_now":"declined"}}"#),
            RevenueAttributesState(sent: [:], pending: ["tl_try_now": "declined"])
        )
        XCTAssertEqual(
            RevenueAttributesState.reading(#"{"v":1,"sent":{"tl_try_now":"declined"},"pending":"x"}"#),
            RevenueAttributesState(sent: ["tl_try_now": "declined"], pending: [:])
        )
        XCTAssertEqual(RevenueAttributesState.reading(#"{"v":1.0,"sent":{}}"#), .empty)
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

    // MARK: Numbers at the edges never crash a read

    func testIntegersBeyondIntsRangeReadAsNothingAndNeverTrap() {
        // 2^63 (as written in full, and as `JSON.stringify(2 ** 63)` writes it), just under -2^63, and past both.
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
        // A number JSON cannot hold as a double (an "infinity") is a read that fails or a zero, never a crash.
        XCTAssertEqual(UsageState.reading(#"{"v":1,"opensToday":1e400}"#).opensToday, 0)
        XCTAssertEqual(ReviewPromptState.reading(#"{"v":1,"unlockDays":-1e400}"#).unlockDays, 0)
        _ = PageSessionRecord.reading(#"{"v":1,"loadedAt":1e400,"aliveAt":1,"restoreCount":1e400}"#)
        // Not numbers at all.
        XCTAssertEqual(UsageState.reading(#"{"v":1,"opensToday":"NaN","activeDays":"Infinity"}"#), UsageState(opensToday: 0, activeDays: 0))
    }

    func testWholeNumbersPastDoublePrecisionStillReadExactly() {
        // 2^53 + 1 cannot be a double, but it is a whole number in `Int`'s range.
        XCTAssertEqual(UsageState.reading(#"{"v":1,"opensToday":9007199254740993}"#).opensToday, 9_007_199_254_740_993)
        XCTAssertEqual(ReviewPromptState.reading(#"{"v":1,"unlockDays":9007199254740993}"#).unlockDays, 9_007_199_254_740_993)
        XCTAssertEqual(UsageState.reading(#"{"v":1,"opensToday":9223372036854775807}"#).opensToday, Int.max)
    }

    func testPageCountsAreKeptLikeTheWebLayerKeepsThemAndNeverTrap() throws {
        // `Math.max(0, Math.floor(n))` keeps large counts: so does the model, up to `Int.max`, so the restore guard still holds.
        func counts(_ restore: String, _ chain: String) throws -> (Int, Int) {
            let record = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"restoreCount":\#(restore),"chain":\#(chain)}"#))
            return (record.restoreCount, record.chain)
        }
        // Read as JavaScript reads them, through a double: 2^53 + 1 is 2^53 there, and here.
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

    // MARK: What the web layer keeps, the models keep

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
        // Changing a known field leaves the unknown ones alone.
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
        // Written back: every element, in its place, the unreadable ones as they were.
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

    // MARK: The test helper itself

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
