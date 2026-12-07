import XCTest

/// Drives the Today screen against the local stack (seeded SQLite API). Skipped unless the test
/// runner gets the local API and a dev token:
///   TEST_RUNNER_POZZY_API_BASE=http://127.0.0.1:5055 TEST_RUNNER_POZZY_DEV_TOKEN=<token> xcodebuild test ...
/// Screenshots are kept as attachments in the result bundle.
final class TodayFlowUITests: XCTestCase {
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
    func testCheckOffUndoCheckInSkipAndCatchUp() throws {
        let app = try launch()
        let meditate = app.buttons["Mark Meditate done"]
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 10))
        // Sunday evening to Wednesday the check-in card sits above the habits.
        if !meditate.waitForExistence(timeout: 5) { app.swipeUp() }
        XCTAssertTrue(meditate.waitForExistence(timeout: 5))
        snap(app, "01-today")

        meditate.tap()
        XCTAssertTrue(app.staticTexts["Meditate done today"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Mark Meditate not done"].exists)
        snap(app, "02-checked-with-undo")

        app.buttons["Undo"].tap()
        XCTAssertTrue(app.buttons["Mark Meditate done"].waitForExistence(timeout: 5))

        app.buttons["Log Water"].tap()
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        app.buttons["Increase value"].tap()
        snap(app, "03-check-in-sheet")
        save.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Water: 2'")).firstMatch.waitForExistence(timeout: 5))

        let duolingo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Duolingo'")).firstMatch
        duolingo.swipeLeft()
        snap(app, "04-swipe-actions")
        app.buttons["Skip"].tap()
        XCTAssertTrue(app.staticTexts["Duolingo skipped today"].waitForExistence(timeout: 5))
        snap(app, "05-skipped")

        app.swipeUp()
        let notDue = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Not due today'")).firstMatch
        XCTAssertTrue(notDue.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1) // let the scroll settle so the tap is not eaten by momentum
        notDue.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gym'")).firstMatch.waitForExistence(timeout: 3))
        app.swipeUp()
        snap(app, "05b-not-due-open")
        app.swipeDown()
        app.swipeDown()

        // Catch up a week back, whatever day the test runs on.
        app.buttons["Previous week"].tap()
        XCTAssertTrue(app.navigationBars[weekAgoLabel].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        snap(app, "06-catching-up-a-week-back")

        app.swipeUp()
        snap(app, "07-scrolled")
    }

    /// "Mon 30 Nov" for seven days ago, as the navigation title shows a day.
    private var weekAgoLabel: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = TimeZone(identifier: "Europe/Amsterdam")
        f.dateFormat = "EEE d MMM"
        return f.string(from: Date().addingTimeInterval(-7 * 86_400))
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
