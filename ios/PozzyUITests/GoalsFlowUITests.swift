import XCTest

/// Drives Goals against the local stack (seeded SQLite API, see TodayFlowUITests for the setup).
/// Skipped unless the test runner gets TEST_RUNNER_POZZY_API_BASE and TEST_RUNNER_POZZY_DEV_TOKEN.
final class GoalsFlowUITests: XCTestCase {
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
        app.tabBars.buttons["More"].tap()
        app.buttons["Goals"].firstMatch.tap()
        return app
    }

    @MainActor
    func testScreens() throws {
        let app = try launch()
        XCTAssertTrue(app.buttons["Mark Call the bank done"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.5)
        snap(app, "goals-01-dos")
        app.swipeUp()
        snap(app, "goals-02-weekly")
        app.swipeUp()
        snap(app, "goals-03-weekly-bottom")
    }

    @MainActor
    func testDosAndWeeklyGoals() throws {
        let app = try launch()
        XCTAssertTrue(app.buttons["Mark Call the bank done"].waitForExistence(timeout: 10))

        // Tick a do and untick it
        app.buttons["Mark Call the bank done"].tap()
        XCTAssertTrue(app.buttons["Mark Call the bank not done"].waitForExistence(timeout: 5))
        app.buttons["Mark Call the bank not done"].tap()
        XCTAssertTrue(app.buttons["Mark Call the bank done"].waitForExistence(timeout: 5))

        // Add a do for today
        let add = app.textFields["Add a do for today"]
        add.tap()
        add.typeText("Buy groceries\n")
        XCTAssertTrue(app.buttons["Mark Buy groceries done"].waitForExistence(timeout: 5))
        app.swipeDown()

        // Suggestions for tomorrow, add the first
        let suggest = app.buttons["Suggest do's"].firstMatch
        XCTAssertTrue(suggest.waitForExistence(timeout: 3))
        app.buttons.matching(identifier: "Suggest do's").element(boundBy: 1).tap()
        let addSuggestion = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add '")).firstMatch
        XCTAssertTrue(addSuggestion.waitForExistence(timeout: 5))
        snap(app, "goals-10-suggestions")
        addSuggestion.tap()

        // Delete a do with Undo
        let cv = app.buttons["Mark Gym session not done"]
        XCTAssertTrue(cv.waitForExistence(timeout: 3))
        app.cells.containing(.button, identifier: "Mark Gym session not done").firstMatch.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Deleted “Gym session”"].waitForExistence(timeout: 5))
        snap(app, "goals-11-deleted-undo")
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.buttons["Mark Gym session not done"].waitForExistence(timeout: 5))

        // New weekly goal with a target
        app.buttons["New weekly goal"].tap()
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.typeText("Meditate five times")
        let target = app.textFields["None"].firstMatch
        target.tap()
        target.typeText("5")
        snap(app, "goals-12-new-goal")
        app.buttons["Add"].tap()
        XCTAssertTrue(app.staticTexts["Added “Meditate five times”"].waitForExistence(timeout: 5))

        // Step it up and tick another goal
        app.swipeUp()
        let plus = app.buttons["Add one to Meditate five times"]
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        plus.tap()
        XCTAssertTrue(app.staticTexts["1 / 5"].waitForExistence(timeout: 5))
        app.buttons["Mark Finish thesis chapter 2 draft done"].tap()
        XCTAssertTrue(app.buttons["Mark Finish thesis chapter 2 draft not done"].waitForExistence(timeout: 5))
        snap(app, "goals-13-weekly-after")

        // Edit a goal
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Read 100 pages'")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Edit goal"].waitForExistence(timeout: 5))
        snap(app, "goals-14-edit-goal")
        let notes = app.textFields["Notes"]
        notes.tap()
        notes.typeText("Two books")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Saved “Read 100 pages”"].waitForExistence(timeout: 5))

        // Another week and back
        app.buttons["Previous week"].tap()
        XCTAssertTrue(app.staticTexts["Last week"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Plan the holidays'")).firstMatch.waitForExistence(timeout: 5))
        snap(app, "goals-15-last-week")
        app.buttons["Next week"].tap()
        XCTAssertTrue(app.staticTexts["This week"].waitForExistence(timeout: 5))

        // Delete a goal with confirmation
        let ship = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ship client demo'")).firstMatch
        XCTAssertTrue(scroll(app, to: ship))
        ship.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Delete goal"].waitForExistence(timeout: 3))
        app.buttons["Delete goal"].tap()
        XCTAssertTrue(app.staticTexts["Deleted “Ship client demo”"].waitForExistence(timeout: 5))
    }

    /// Lists load rows lazily: swipe up until the element is on screen.
    @MainActor
    private func scroll(_ app: XCUIApplication, to element: XCUIElement, tries: Int = 6) -> Bool {
        for _ in 0..<tries {
            if element.exists && element.isHittable { return true }
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.4)
        }
        return element.exists && element.isHittable
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
