import XCTest

/// Drives the Overview tab against the local stack (seeded SQLite API plus calendar, mail, AI
/// and study rows). Skipped unless the test runner gets the local API and a dev token:
///   TEST_RUNNER_POZZY_API_BASE=http://127.0.0.1:5065 TEST_RUNNER_POZZY_DEV_TOKEN=<token> xcodebuild test ...
/// Screenshots are kept as attachments in the result bundle.
final class OverviewFlowUITests: XCTestCase {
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
        app.tabBars.buttons["Overview"].tap()
        return app
    }

    @MainActor
    func testWidgetsActionsAndPushes() throws {
        let app = try launch()
        let dos = app.buttons.matching(NSPredicate(format: "label BEGINSWITH \"Three do's\"")).firstMatch
        XCTAssertTrue(dos.waitForExistence(timeout: 15))
        snap(app, "01-overview-top")

        // Three do's: tick one, add one.
        app.buttons["Mark Finish the Overview screen done"].tap()
        XCTAssertTrue(app.buttons["Mark Finish the Overview screen not done"].waitForExistence(timeout: 5))
        let field = app.textFields["Add a do"]
        field.tap()
        field.typeText("Water the plants\n")
        XCTAssertTrue(app.staticTexts["Water the plants"].waitForExistence(timeout: 5))
        snap(app, "02-dos-ticked-and-added")

        // A pushed module: the title row opens Goals.
        dos.tap()
        XCTAssertTrue(app.navigationBars["Goals"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(dos.waitForExistence(timeout: 5))

        // Tasks due: complete one.
        let complete = app.buttons["Complete Renew library books"]
        scrollTo(complete, in: app)
        snap(app, "03-briefing-and-tasks")
        complete.tap()
        XCTAssertTrue(app.staticTexts["Completed: Renew library books"].waitForExistence(timeout: 5))

        // Habits today: tick Meditate, then Undo from the toast.
        let meditate = app.buttons["Mark Meditate done"]
        scrollTo(meditate, in: app)
        meditate.tap()
        XCTAssertTrue(app.staticTexts["Meditate done today"].waitForExistence(timeout: 5))
        snap(app, "04-habit-ticked-with-undo")
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.buttons["Mark Meditate done"].waitForExistence(timeout: 5))
        app.buttons["Add one to Run"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Run: '")).firstMatch.waitForExistence(timeout: 5))
        app.swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 0.6)
        snap(app, "04b-habits-and-hours")

        // Top emails: mark one handled, then Undo brings it back.
        let handled = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mark handled: Sunday dinner'")).firstMatch
        scrollTo(handled, in: app)
        snap(app, "05-hours-and-mail")
        handled.tap()
        XCTAssertTrue(app.staticTexts["Marked handled"].waitForExistence(timeout: 5))
        app.buttons["Undo"].tap()
        XCTAssertTrue(handled.waitForExistence(timeout: 5))

        // Weekly goals: +1 on a goal with a target.
        let addOne = app.buttons["Add one to Study sessions"]
        scrollTo(addOne, in: app)
        addOne.tap()
        XCTAssertTrue(app.staticTexts["2/4"].waitForExistence(timeout: 5))
        snap(app, "06-goals-and-deadlines")

        // AI spend pushes the spend screen.
        let spend = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'AI spend'")).firstMatch
        scrollTo(spend, in: app)
        snap(app, "07-ai-spend")
        spend.tap()
        XCTAssertTrue(app.staticTexts["By feature"].waitForExistence(timeout: 10))
        snap(app, "08-spend-screen")
        app.navigationBars.buttons.firstMatch.tap()

        // Briefing reply: the proposals come ticked; apply them.
        app.swipeDown()
        app.swipeDown()
        let reply = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reply'")).firstMatch
        scrollTo(reply, in: app, up: false)
        reply.tap()
        let apply = app.buttons["Apply 2"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        snap(app, "09-reply-sheet")
        apply.tap()
        XCTAssertTrue(app.staticTexts["Applied 2 changes."].waitForExistence(timeout: 10))
        snap(app, "10-applied")
        app.buttons["Done"].tap()
        // Nothing left to apply: the button drops its count.
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 5))

        // Regenerate the briefing: deterministic with AI off.
        let regenerate = app.buttons["Regenerate"]
        scrollTo(regenerate, in: app)
        regenerate.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Rules, '")).firstMatch.waitForExistence(timeout: 10))
        snap(app, "11-regenerated")

        // The applied "Add do" shows in the do's at the top.
        let packed = app.staticTexts["Pack for Utrecht"]
        scrollTo(packed, in: app, up: false)
        snap(app, "12-do-from-briefing")
    }

    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication, up: Bool = true) {
        for _ in 0..<8 where !(element.exists && element.isHittable) {
            if up { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) }
        }
        Thread.sleep(forTimeInterval: 0.6) // let the scroll settle so a tap is not eaten by momentum
        XCTAssertTrue(element.isHittable, "\(element) is not on screen")
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
