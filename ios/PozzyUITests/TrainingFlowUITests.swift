import XCTest

/// Drives Project Locked In against the local stack seeded with SEED_LOCKED_IN=1
/// (`api/scripts/local_ios_stack.py`): a plan that started last Monday, so this is week 2, with
/// last week trained and this week done up to yesterday. Sunday's long run is open whatever day
/// the test runs, and next week is all ahead, so the flow uses those. It logs a run and moves a
/// session, so re-seed before running it again. Skipped unless the test runner gets the local
/// API and a dev token:
///   TEST_RUNNER_POZZY_API_BASE=http://127.0.0.1:5066 TEST_RUNNER_POZZY_DEV_TOKEN=<token> xcodebuild test ...
final class TrainingFlowUITests: XCTestCase {
    @MainActor
    private func launch() throws -> XCUIApplication {
        let env = ProcessInfo.processInfo.environment
        guard let token = env["POZZY_DEV_TOKEN"], let base = env["POZZY_API_BASE"] else {
            throw XCTSkip("Needs the local stack: TEST_RUNNER_POZZY_API_BASE and TEST_RUNNER_POZZY_DEV_TOKEN")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["POZZY_API_BASE": base, "POZZY_DEV_TOKEN": token]
        app.launch()
        return app
    }

    @MainActor
    private func openLockedIn(_ app: XCUIApplication) {
        app.tabBars.buttons["More"].tap()
        let row = app.buttons["Locked In"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.navigationBars["Locked In"].waitForExistence(timeout: 10))
    }

    /// The first element whose identifier ends with "-<title>" (the weekday in front varies).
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
    private func scrollBackTo(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 8) {
        var swipes = 0
        while !element.exists && swipes < maxSwipes {
            app.swipeDown()
            swipes += 1
        }
    }

    @MainActor
    func testLogARunAndMoveASession() throws {
        let app = try launch()
        openLockedIn(app)

        // The week shows: week 2 of the block, its days and the long run on Sunday.
        XCTAssertTrue(app.staticTexts["WEEK 2 OF 13"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        snap(app, "l01-page")
        let longRun = session(app, "Long run")
        scrollTo(longRun, in: app)
        XCTAssertTrue(longRun.waitForExistence(timeout: 5))
        snap(app, "l02-week")

        // Open the run session and log a run against it.
        longRun.tap()
        let logRun = app.buttons["training-log-run"]
        XCTAssertTrue(logRun.waitForExistence(timeout: 5))
        snap(app, "l03-session-sheet")
        logRun.tap()

        let distance = app.textFields["run-distance"]
        XCTAssertTrue(distance.waitForExistence(timeout: 5))
        distance.tap()
        distance.typeText("6")
        let time = app.textFields["run-time"]
        time.tap()
        time.typeText("36:30")
        app.buttons["Effort 5"].tap()
        app.buttons["Knee pain 2"].tap()
        snap(app, "l04-log-sheet")
        app.navigationBars["Log run"].buttons["Save"].tap()

        // Back on the page: the toast, and the long run is done. Logged today, it moved to
        // today (unless today is Sunday), which may be above the rows on screen.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Run logged'")).firstMatch.waitForExistence(timeout: 8))
        snap(app, "l05-logged")
        let done = app.buttons.matching(NSPredicate(format: "identifier ENDSWITH '-Long run' AND label CONTAINS 'Done'")).firstMatch
        if !done.waitForExistence(timeout: 3) { scrollBackTo(done, in: app) }
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        snap(app, "l05b-logged-row")

        // Next week is all ahead: open Full body there and move it to Saturday.
        app.swipeDown()
        app.swipeDown()
        app.swipeDown()
        let next = app.buttons["Next week"]
        scrollTo(next, in: app)
        next.tap()
        XCTAssertTrue(app.staticTexts["Week 3 of 13"].waitForExistence(timeout: 8))
        let fullBody = session(app, "Full body")
        scrollTo(fullBody, in: app)
        XCTAssertTrue(fullBody.waitForExistence(timeout: 5))
        fullBody.tap()

        let move = app.buttons["training-move"]
        XCTAssertTrue(move.waitForExistence(timeout: 5))
        move.tap()
        XCTAssertTrue(app.buttons["training-move-Mon"].waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 1)
        snap(app, "l06-move-sheet")
        let saturday = app.buttons["training-move-Sat"]
        scrollTo(saturday, in: app)
        XCTAssertTrue(saturday.waitForExistence(timeout: 5))
        snap(app, "l07-move-sheet-lower")
        saturday.tap()

        // The move answers with the warnings for Saturday; the session now sits there.
        let toast = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Full body moved to Sat'")).firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 8))
        XCTAssertTrue(toast.label.contains("Legs the day before"), toast.label)
        snap(app, "l08-moved")
        let moved = app.buttons["training-session-Sat-Full body"]
        scrollTo(moved, in: app)
        XCTAssertTrue(moved.waitForExistence(timeout: 5))
        XCTAssertTrue(moved.label.contains("moved from Thu"), moved.label)
        snap(app, "l09-moved-row")
    }

    /// Today with the session under the habit and Log run in its check-in (on a day with a run
    /// session, Wednesday or Sunday), the knee hint a painful run leaves on the long run, and a
    /// swap with its warnings. Re-seed before running it again.
    @MainActor
    func testTodayKneeHintAndSwap() throws {
        let app = try launch()
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1.5)
        snap(app, "t01-today")
        let running = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Running' AND label CONTAINS 'run'")).firstMatch
        scrollTo(running, in: app, maxSwipes: 3)
        if running.exists {
            snap(app, "t02-today-running")
            running.tap()
            let logRun = app.buttons["checkin-log-run"]
            XCTAssertTrue(logRun.waitForExistence(timeout: 5))
            snap(app, "t03-checkin-log-run")
            logRun.tap()
            let distance = app.textFields["run-distance"]
            XCTAssertTrue(distance.waitForExistence(timeout: 5))
            distance.typeText("5")
            let time = app.textFields["run-time"]
            time.tap()
            time.typeText("30:15")
            app.buttons["Knee pain 5"].tap()
            app.navigationBars["Log run"].buttons["Save"].tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Run logged'")).firstMatch.waitForExistence(timeout: 8))
            XCTAssertTrue(app.buttons["Mark Running not done"].waitForExistence(timeout: 5))
            snap(app, "t04-today-logged")
        }

        openLockedIn(app)
        // After a knee pain of 5 the long run (when it would go longer) offers to hold.
        let longRun = session(app, "Long run")
        scrollTo(longRun, in: app)
        if longRun.label.contains("knee hint") {
            snap(app, "t05-week-with-hint")
            longRun.tap()
            let hold = app.buttons["training-hold"]
            XCTAssertTrue(hold.waitForExistence(timeout: 5))
            snap(app, "t06-session-hint")
            hold.tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'held at'")).firstMatch.waitForExistence(timeout: 8))
            snap(app, "t07-held")
            app.buttons["Close"].tap()
        }

        app.swipeDown()
        app.swipeDown()
        app.swipeDown()
        let next = app.buttons["Next week"]
        scrollTo(next, in: app)
        next.tap()
        XCTAssertTrue(app.staticTexts["Week 3 of 13"].waitForExistence(timeout: 8))
        let pull = session(app, "Pull")
        scrollTo(pull, in: app)
        pull.tap()
        let move = app.buttons["training-move"]
        XCTAssertTrue(move.waitForExistence(timeout: 5))
        move.tap()
        let swap = app.buttons["training-swap-Easy run + strides"]
        scrollTo(swap, in: app)
        XCTAssertTrue(swap.waitForExistence(timeout: 5))
        swap.tap()
        Thread.sleep(forTimeInterval: 1)
        snap(app, "t08-swap-confirm")
        app.buttons["Swap"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'swapped'")).firstMatch.waitForExistence(timeout: 8))
        snap(app, "t09-swapped")
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
