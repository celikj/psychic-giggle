import XCTest
import TaskLockKit

/// The web view's page record (`src/lib/webviewReload.ts` wrote it, this
/// reads it): what the fixtures hold, what is refused, and what is dropped
/// rather than guessed. Nothing uses the record since the web view went with
/// P3-08: these tests hold the model of a key that stays (`tl_page_session`,
/// decision D16) to the format an install still has stored.
final class PageSessionRecordTests: XCTestCase {

    func testTheFixturesReadAsTheRecordsTheyHold() throws {
        let fresh = try XCTUnwrap(PageSessionRecord.reading(try TaskLockFixture.text("tl_page_session.fresh")))
        XCTAssertEqual(fresh, PageSessionRecord(loadedAt: 1_765_228_800_000, aliveAt: 1_765_228_800_000, visible: true))
        XCTAssertEqual(fresh, PageSessionRecord.fresh(now: 1_765_228_800_000))
        XCTAssertNil(fresh.screen)
        XCTAssertEqual(fresh.ui, UiSnapshot.none)

        let used = try XCTUnwrap(PageSessionRecord.reading(try TaskLockFixture.text("tl_page_session")))
        XCTAssertEqual(used.loadedAt, 1_765_230_000_000)
        XCTAssertEqual(used.aliveAt, 1_765_230_600_000)
        XCTAssertTrue(used.visible)
        XCTAssertEqual(used.screen, .dailies)
        XCTAssertEqual(used.lastAction, .tabChange)
        XCTAssertEqual(used.lastActionAt, 1_765_230_590_000)
        XCTAssertEqual(used.lastNative, .setShields)
        XCTAssertEqual(used.inFlight, [.updateWidget])
        XCTAssertEqual(used.ui, UiSnapshot(tab: .dailies))
        XCTAssertEqual(used.restoreCount, 1)
        XCTAssertEqual(used.chain, 0)
        XCTAssertEqual(used.reloadIntent, ReloadIntent(reason: .backupImport, at: 1_765_230_500_000))

        let firstRun = try XCTUnwrap(PageSessionRecord.reading(try TaskLockFixture.text("tl_page_session.firstrun")))
        XCTAssertEqual(firstRun.screen, .onboarding)
        XCTAssertEqual(firstRun.lastAction, .onboardingStep)
        XCTAssertNil(firstRun.lastNative)
        XCTAssertEqual(firstRun.inFlight, [])
        XCTAssertNil(firstRun.reloadIntent)
        XCTAssertNil(firstRun.ui.tab)
        XCTAssertEqual(firstRun.ui.onboardingStep, 3)
        XCTAssertNil(firstRun.ui.starterOpen)
        XCTAssertEqual(firstRun.ui.firstRun, FirstRunRecord(firstItem: .typed, firstItemKind: .task, tryNow: .declined))
    }

    func testWhatIsNotARecordReadsAsNothing() {
        let refused: [String?] = [
            nil, "", "corrupt", "[]", "{}",
            #"{"v":2,"loadedAt":1,"aliveAt":1}"#,
            #"{"v":"1","loadedAt":1,"aliveAt":1}"#,
            #"{"v":1,"loadedAt":"soon","aliveAt":1}"#,
            #"{"v":1,"aliveAt":1}"#,
            #"{"v":1,"loadedAt":1}"#,
        ]
        for text in refused {
            XCTAssertNil(PageSessionRecord.reading(text), "Read as a record: \(String(describing: text))")
        }
    }

    func testARecordIsWrittenWithEveryKeyAndNullForWhatItLacks() throws {
        let written = try StoredJSON.encode(PageSessionRecord.fresh(now: 1000, visible: false))
        XCTAssertTrue(
            TaskKitAssertions.meanTheSameJSON(
                written,
                #"{"v":1,"loadedAt":1000,"aliveAt":1000,"visible":false,"screen":null,"lastAction":null,"lastActionAt":null,"lastNative":null,"inFlight":[],"ui":{},"restoreCount":0,"chain":0,"reloadIntent":null}"#
            ),
            written
        )
        // Thirteen keys, as the web layer writes them, and the keys in alphabetical order.
        XCTAssertEqual(written.components(separatedBy: ",").count, 13)
        XCTAssertTrue(written.hasPrefix(#"{"aliveAt":"#), written)
        XCTAssertTrue(written.contains(#"chain":0,"inFlight":[],"lastAction":"#), written)
    }

    func testValuesTheWebLayerDropsAreDroppedHereToo() throws {
        let record = try XCTUnwrap(PageSessionRecord.reading(
            #"{"v":1,"loadedAt":1000,"aliveAt":2000,"visible":"yes","screen":"somewhere","lastAction":7,"lastActionAt":"soon","lastNative":"set_shields","inFlight":["update_widget","mystery",4,null],"ui":{"tab":"nowhere","onboardingStep":2,"starterOpen":true,"firstRun":{"firstItem":"suggestion","firstItemKind":"daily","tryNow":"maybe"}},"restoreCount":2.9,"chain":-4,"reloadIntent":{"reason":"backup_import","at":500}}"#
        ))
        // Anything but `false` means visible, as in the web layer.
        XCTAssertEqual(record.visible, true)
        XCTAssertNil(record.screen)
        XCTAssertNil(record.lastAction)
        XCTAssertNil(record.lastActionAt)
        XCTAssertEqual(record.lastNative, .setShields)
        XCTAssertEqual(record.inFlight, [.updateWidget])
        XCTAssertNil(record.ui.tab)
        XCTAssertEqual(record.ui.onboardingStep, 2)
        XCTAssertEqual(record.ui.starterOpen, true)
        XCTAssertEqual(record.ui.firstRun, FirstRunRecord(firstItem: .suggestion, firstItemKind: .daily))
        XCTAssertEqual(record.restoreCount, 2)
        XCTAssertEqual(record.chain, 0)
        XCTAssertEqual(record.reloadIntent, ReloadIntent(reason: .backupImport, at: 500))

        // Calls that are not text at all are dropped as well.
        let calls = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"inFlight":[{},"focus_start",[],true]}"#))
        XCTAssertEqual(calls.inFlight, [.focusStart])
        // And a slot that is not a list holds no calls.
        let notAList = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"inFlight":"focus_start"}"#))
        XCTAssertEqual(notAList.inFlight, [])
    }

    func testStepsTheWebLayerLeavesOutAreLeftOutHereToo() throws {
        // The intro's step is kept only as a small whole number.
        for step in [#"20"#, #"-1"#, #"1.5"#, #""3""#] {
            let record = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"ui":{"onboardingStep":\#(step)}}"#))
            XCTAssertNil(record.ui.onboardingStep, step)
        }
        // The routine questions count as open only when it says exactly `true`.
        let notOpen = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"ui":{"starterOpen":"yes"}}"#))
        XCTAssertNil(notOpen.ui.starterOpen)

        // A kind is only read for a first item that has one; an unknown try-now outcome is nothing.
        let none = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"ui":{"firstRun":{"firstItem":"none","firstItemKind":"task"}}}"#))
        XCTAssertEqual(none.ui.firstRun, FirstRunRecord(firstItem: .none))
        // A first-run record without a first item is not one.
        let broken = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"ui":{"firstRun":{"firstItem":"later"}}}"#))
        XCTAssertNil(broken.ui.firstRun)
        let later = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"ui":{"firstRun":"typed"}}"#))
        XCTAssertNil(later.ui.firstRun)

        // UI state that is not an object puts nothing back; absent is the same.
        let flat = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"ui":"dailies"}"#))
        XCTAssertEqual(flat.ui, UiSnapshot.none)
        let absent = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1}"#))
        XCTAssertEqual(absent.ui, UiSnapshot.none)

        // A reload intent needs a reason this build knows, and a time.
        let intent = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"reloadIntent":{"reason":"later","at":5}}"#))
        XCTAssertNil(intent.reloadIntent)
        let undated = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"reloadIntent":{"reason":"error_reload"}}"#))
        XCTAssertNil(undated.reloadIntent)
    }

    func testCountsAreRoundedDownAndNeverNegative() throws {
        let record = try XCTUnwrap(PageSessionRecord.reading(#"{"v":1,"loadedAt":1,"aliveAt":1,"restoreCount":9.99,"chain":"two"}"#))
        XCTAssertEqual(record.restoreCount, 9)
        XCTAssertEqual(record.chain, 0)
    }

    func testEveryTabScreenStepCallAndReasonIsSpelledAsTheWebLayerSpellsIt() {
        XCTAssertEqual(PageTab.allCases.map(\.rawValue), ["tasks", "dailies", "habits", "blocker", "settings"])
        XCTAssertEqual(PageScreen.allCases.map(\.rawValue), ["tasks", "dailies", "habits", "blocker", "settings", "onboarding", "starter"])
        XCTAssertEqual(Breadcrumb.allCases.map(\.rawValue), ["locking_tick", "unlock", "locking_added", "tab_change", "onboarding_step", "starter_open", "starter_closed", "background", "foreground"])
        XCTAssertEqual(NativeCall.allCases.map(\.rawValue), ["screen_time_auth", "app_picker", "set_shields", "stop_blocking", "update_schedule", "update_widget", "update_shield_state", "focus_start", "focus_cancel", "scheduled_blocks", "emergency_pass"])
        XCTAssertEqual(ReloadReason.allCases.map(\.rawValue), ["backup_restore", "backup_import", "error_reload", "error_reset"])
        XCTAssertEqual(FirstRunRecord.FirstItem.allCases.map(\.rawValue), ["typed", "suggestion", "none"])
        XCTAssertEqual(FirstRunRecord.ItemKind.allCases.map(\.rawValue), ["task", "daily"])
        XCTAssertEqual(FirstRunRecord.TryNow.allCases.map(\.rawValue), ["started", "declined", "locked_by_item", "unavailable"])
    }
}
