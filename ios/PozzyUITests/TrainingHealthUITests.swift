import XCTest

/// The Apple Health import against the local stack seeded with SEED_LOCKED_IN=1
/// (`api/scripts/local_ios_stack.py`), with the fake Health source (`POZZY_FAKE_HEALTH_RUNS`)
/// in place of HealthKit, so there is no permission sheet: connect from the card on Locked In,
/// the import's toast, counting the extra run for Sunday's long run from its session sheet, the
/// Rate your run card on Today and rating until it goes, and Import now in Settings. The
/// imported runs stay in the database, so re-seed before running it again. Skipped unless the
/// test runner gets the local API and a dev token:
///   TEST_RUNNER_POZZY_API_BASE=http://127.0.0.1:5055 TEST_RUNNER_POZZY_DEV_TOKEN=<token> xcodebuild test ...
final class TrainingHealthUITests: XCTestCase {
    /// A run a couple of hours ago (today's run session takes it) and one about a day earlier
    /// (an extra run when that day has no run session, as on a Wednesday).
    private static let runs = #"[{"id":"health-ui-recent","minutes_ago":150,"distance_m":5100,"duration_s":1830,"avg_hr":151},{"id":"health-ui-earlier","minutes_ago":1560,"distance_m":4000,"duration_s":1500}]"#

    @MainActor
    private func launch(runs: String, arguments: [String] = []) throws -> XCUIApplication {
        let env = ProcessInfo.processInfo.environment
        guard let token = env["POZZY_DEV_TOKEN"], let base = env["POZZY_API_BASE"] else {
            throw XCTSkip("Needs the local stack: TEST_RUNNER_POZZY_API_BASE and TEST_RUNNER_POZZY_DEV_TOKEN")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["POZZY_API_BASE": base, "POZZY_DEV_TOKEN": token, "POZZY_FAKE_HEALTH_RUNS": runs]
        app.launchArguments = arguments
        app.launch()
        return app
    }

    @MainActor
    func testImportAttachAndRate() throws {
        let app = try launch(runs: Self.runs)
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 15))
        // Switched off: no import and no card on Today yet.
        XCTAssertFalse(rateRows(app).firstMatch.waitForExistence(timeout: 2))

        // Locked In offers the import once.
        openLockedIn(app)
        let connect = app.buttons["training-health-connect"]
        XCTAssertTrue(connect.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        snap(app, "h01-card")
        connect.tap()

        // The import's toast says where the runs went; the card is gone.
        let imported = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Imported'")).firstMatch
        XCTAssertTrue(imported.waitForExistence(timeout: 10))
        snap(app, "h02-imported")
        XCTAssertTrue(imported.label.contains(TrainingHealthUITests.kmText(5100)) || imported.label.contains("2 runs"), imported.label)
        XCTAssertTrue(connect.waitForNonExistence(timeout: 5))

        // Sunday's long run can take the extra run (on a Wednesday: yesterday's), which moves it.
        let longRun = session(app, "Long run")
        scrollTo(longRun, in: app)
        XCTAssertTrue(longRun.waitForExistence(timeout: 5))
        longRun.tap()
        let attach = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'training-attach-'")).firstMatch
        if attach.waitForExistence(timeout: 4) {
            Thread.sleep(forTimeInterval: 0.8)
            snap(app, "h03-session-extra-run")
            attach.tap()
            let counted = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'now counts for Long run'")).firstMatch
            XCTAssertTrue(counted.waitForExistence(timeout: 8))
            snap(app, "h04-attached")
        } else {
            snap(app, "h03-session-no-extra-run")
            app.buttons["Close"].tap()
        }

        // An imported run carries the Health mark in the recent runs, at the bottom of the page.
        _ = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'now counts for' OR label BEGINSWITH 'Imported'")).firstMatch.waitForNonExistence(timeout: 12)
        for _ in 0..<6 { app.swipeUp() }
        let healthRow = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'From Apple Health'")).firstMatch
        XCTAssertTrue(healthRow.waitForExistence(timeout: 5))
        snap(app, "h05-runs-with-health-mark")

        // Today asks for effort and knee pain on each imported run until all are rated.
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(rateHeader(app).waitForExistence(timeout: 10))
        let first = rateRows(app).firstMatch
        scrollTo(first, in: app, maxSwipes: 4)
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        snap(app, "h06-today-rate-card")
        var rated = 0
        while rateRows(app).firstMatch.exists && rated < 4 {
            let row = rateRows(app).firstMatch
            scrollTo(row, in: app, maxSwipes: 4)
            row.tap()
            XCTAssertTrue(app.navigationBars["Rate your run"].waitForExistence(timeout: 5))
            if rated == 0 { snap(app, "h07-rate-sheet") }
            app.buttons["Effort 4"].tap()
            app.buttons["Knee pain 1"].tap()
            if rated == 0 { snap(app, "h08-rate-sheet-filled") }
            app.navigationBars["Rate your run"].buttons["Save"].tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Run rated'")).firstMatch.waitForExistence(timeout: 8))
            rated += 1
            Thread.sleep(forTimeInterval: 0.6)
        }
        XCTAssertGreaterThan(rated, 0)
        XCTAssertTrue(rateRows(app).firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertFalse(rateHeader(app).exists)
        snap(app, "h09-today-rated")

        // Settings: switched on, the last import, and Import now finds nothing new.
        app.tabBars.buttons["More"].tap()
        app.tabBars.buttons["More"].tap()
        let settings = app.buttons["Settings"].firstMatch
        if !settings.isHittable { app.swipeUp() }
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        let toggle = app.switches["training-health-toggle"]
        scrollTo(toggle, in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        XCTAssertEqual(toggle.value as? String, "1")
        let importNow = app.buttons["training-health-import"]
        scrollTo(importNow, in: app)
        snap(app, "h10-settings")
        importNow.tap()
        XCTAssertTrue(app.staticTexts["No new runs in Apple Health"].firstMatch.waitForExistence(timeout: 8))
        snap(app, "h11-settings-import-now")
    }

    /// The card, the toast and the rating sheet at a large accessibility text size, connecting
    /// from the switch in Settings this time.
    @MainActor
    func testLargeTextConnectFromSettings() throws {
        let runs = #"[{"id":"health-ui-large","minutes_ago":2900,"distance_m":6200,"duration_s":2290,"avg_hr":149}]"#
        let app = try launch(runs: runs, arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 15))

        openLockedIn(app)
        XCTAssertTrue(app.buttons["training-health-connect"].waitForExistence(timeout: 10))
        let card = app.staticTexts["Import your runs from Apple Health"]
        scrollTo(card, in: app, maxSwipes: 3)
        snap(app, "x00-locked-in-card")

        app.tabBars.buttons["More"].tap()
        app.tabBars.buttons["More"].tap()
        let settings = app.buttons["Settings"].firstMatch
        scrollTo(settings, in: app)
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        let toggle = app.switches["training-health-toggle"]
        scrollTo(toggle, in: app, maxSwipes: 14)
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        XCTAssertEqual(toggle.value as? String, "0")
        snap(app, "x01-settings-off")
        if toggle.switches.firstMatch.exists { toggle.switches.firstMatch.tap() } else { toggle.tap() }
        let imported = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Imported'")).firstMatch
        XCTAssertTrue(imported.waitForExistence(timeout: 10))
        snap(app, "x02-settings-imported")
        app.swipeUp()
        snap(app, "x03-settings-footer")

        app.tabBars.buttons["Today"].tap()
        let row = rateRows(app).firstMatch
        scrollTo(row, in: app, maxSwipes: 10)
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        snap(app, "x04-today-rate-card")
        row.tap()
        XCTAssertTrue(app.navigationBars["Rate your run"].waitForExistence(timeout: 5))
        snap(app, "x05-rate-sheet")
        app.swipeUp()
        snap(app, "x06-rate-sheet-lower")
        app.navigationBars["Rate your run"].buttons["Cancel"].tap()

        // Connected: the card is gone from Locked In.
        openLockedIn(app)
        XCTAssertFalse(app.buttons["training-health-connect"].waitForExistence(timeout: 3))
        snap(app, "x07-locked-in")
    }

    // MARK: - Helpers

    private static func kmText(_ metres: Int) -> String {
        (Double(metres) / 1000).formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) + " km"
    }

    /// The card's header, in whatever case the list shows section headers.
    @MainActor
    private func rateHeader(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Rate your run' OR label ==[c] 'Rate your runs'")).firstMatch
    }

    @MainActor
    private func rateRows(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'rate-run-'"))
    }

    @MainActor
    private func openLockedIn(_ app: XCUIApplication) {
        // The second tap takes More back to its list when a screen is still pushed (Settings).
        app.tabBars.buttons["More"].tap()
        Thread.sleep(forTimeInterval: 0.5)
        app.tabBars.buttons["More"].tap()
        let row = app.buttons["Locked In"]
        // The list may still be scrolled down to Settings (large text), with the row under the
        // navigation bar.
        var down = 0
        while (!row.exists || row.frame.minY < 120) && down < 4 {
            app.swipeDown()
            down += 1
        }
        scrollTo(row, in: app, maxSwipes: 4)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.navigationBars["Locked In"].waitForExistence(timeout: 10))
    }

    /// The first session row whose identifier ends with "-<title>" (the weekday in front varies).
    @MainActor
    private func session(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'training-session-' AND identifier ENDSWITH %@", "-" + title)).firstMatch
    }

    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 8) {
        var swipes = 0
        while (!element.exists || !element.isHittable) && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
