import XCTest

/// Drives Capture and the lightning sheet against the local stack (seeded SQLite API with AI
/// off, so the rule parser proposes). Skipped unless the test runner gets
/// TEST_RUNNER_POZZY_API_BASE and TEST_RUNNER_POZZY_DEV_TOKEN.
final class CaptureFlowUITests: XCTestCase {
    @MainActor
    private func launch(composerButton: Bool = false) throws -> XCUIApplication {
        let env = ProcessInfo.processInfo.environment
        guard let token = env["POZZY_DEV_TOKEN"], let base = env["POZZY_API_BASE"] else {
            throw XCTSkip("Needs the local stack: TEST_RUNNER_POZZY_API_BASE and TEST_RUNNER_POZZY_DEV_TOKEN")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment = ["POZZY_API_BASE": base, "POZZY_DEV_TOKEN": token]
        if composerButton {
            // Debug builds only: a lightning button on Capture opens the reusable sheet.
            app.launchEnvironment["POZZY_UITEST_CAPTURE_COMPOSER"] = "1"
        }
        app.launch()
        app.tabBars.buttons["More"].tap()
        app.buttons["Capture"].firstMatch.tap()
        return app
    }

    @MainActor
    private func row(_ app: XCUIApplication, _ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    @MainActor
    func testScreens() throws {
        let app = try launch()
        XCTAssertTrue(row(app, "buy a new bike lamp").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.5)
        snap(app, "capture-01-inbox")
        app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Handled'")).firstMatch.tap()
        Thread.sleep(forTimeInterval: 0.5)
        app.swipeUp()
        snap(app, "capture-02-handled")
        app.swipeDown()
        app.swipeDown()

        row(app, "event: standup").tap()
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 5))
        snap(app, "capture-03-review-event")
        app.buttons["Cancel"].tap()

        row(app, "buy a new bike lamp").tap()
        XCTAssertTrue(app.navigationBars["Capture"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        snap(app, "capture-04-review-task")
        app.swipeUp()
        snap(app, "capture-05-review-task-bottom")
        app.buttons["Cancel"].tap()
    }

    @MainActor
    func testCaptureProposeConfirmDiscard() throws {
        let app = try launch()
        XCTAssertTrue(row(app, "buy a new bike lamp").waitForExistence(timeout: 10))

        // Capture a line: stored, then proposed by the rule parser
        let field = app.textFields["Capture text"]
        field.tap()
        field.typeText("call mum sunday")
        app.buttons["Capture"].tap()
        XCTAssertTrue(app.staticTexts["Captured: Task: call mum"].waitForExistence(timeout: 5))
        XCTAssertTrue(row(app, "call mum sunday").exists)
        snap(app, "capture-10-captured")

        // Propose for a capture without a proposal, by swipe
        row(app, "buy a new bike lamp").swipeRight()
        app.buttons["Propose"].tap()
        XCTAssertTrue(app.staticTexts["Proposed: Task: buy a new bike lamp"].waitForExistence(timeout: 5))

        // Review, change a field, confirm
        row(app, "call dentist").tap()
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 5))
        let title = app.textFields["Title"]
        title.tap()
        title.typeText(" about the crown")
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.staticTexts["Created task “call dentist 15 min urgent about the crown”"].waitForExistence(timeout: 5))

        // Habit check-in from a capture
        row(app, "Water 1.5").tap()
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 5))
        snap(app, "capture-11-review-habit")
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.staticTexts["Logged Water 1.5"].waitForExistence(timeout: 5))

        // Switch a proposal's type: the goal becomes a task
        row(app, "goal: run 3x").tap()
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 5))
        app.buttons["Task"].tap()
        XCTAssertTrue(app.switches["Urgent"].waitForExistence(timeout: 3))
        snap(app, "capture-12-switched-type")
        app.buttons["Cancel"].tap()

        // Discard by swipe
        row(app, "note: idea for Pozzy").swipeLeft()
        app.buttons["Discard"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Discarded'")).firstMatch.waitForExistence(timeout: 5))
        snap(app, "capture-13-after")
    }

    @MainActor
    func testComposerSheet() throws {
        let app = try launch(composerButton: true)
        XCTAssertTrue(row(app, "buy a new bike lamp").waitForExistence(timeout: 10))
        app.buttons["Quick capture"].tap()
        let field = app.textFields["Capture text"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("goal: read 3 books next week")
        snap(app, "capture-20-composer")
        app.navigationBars["Capture"].buttons["Capture"].tap()
        XCTAssertTrue(app.buttons["Confirm"].waitForExistence(timeout: 5))
        snap(app, "capture-21-composer-proposal")
        app.buttons["Confirm"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Created goal'")).firstMatch.waitForExistence(timeout: 5))
        snap(app, "capture-22-composer-created")
        app.buttons["Capture another"].tap()
        XCTAssertTrue(app.textFields["Capture text"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
