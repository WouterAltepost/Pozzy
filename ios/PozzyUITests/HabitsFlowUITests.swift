import XCTest

/// Drives the Habits tab against the local stack: tick a day, open a habit's page, the editor,
/// and create a habit. Skipped without TEST_RUNNER_POZZY_API_BASE and TEST_RUNNER_POZZY_DEV_TOKEN.
final class HabitsFlowUITests: XCTestCase {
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

    private var todayLabel: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = TimeZone(identifier: "Europe/Amsterdam")
        f.dateFormat = "EEE d MMM"
        return f.string(from: .now)
    }

    @MainActor
    func testHabitsTabStatsEditorAndCreate() throws {
        let app = try launch()
        app.tabBars.buttons["Habits"].tap()
        let meditateToday = app.buttons["Meditate, \(todayLabel)"]
        XCTAssertTrue(meditateToday.waitForExistence(timeout: 10))
        snap(app, "h01-week-grid")

        meditateToday.tap()
        XCTAssertTrue(app.staticTexts["Meditate done today"].waitForExistence(timeout: 5))
        snap(app, "h02-ticked")

        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        snap(app, "h03-consistency")
        app.swipeDown()
        app.swipeDown()

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gym'")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Gym"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        snap(app, "h04-habit-page")
        app.swipeUp()
        Thread.sleep(forTimeInterval: 0.5)
        snap(app, "h05-habit-charts")
        app.swipeUp()
        Thread.sleep(forTimeInterval: 0.5)
        snap(app, "h06-habit-notes")

        app.navigationBars["Gym"].buttons["Edit"].tap()
        XCTAssertTrue(app.navigationBars["Edit habit"].waitForExistence(timeout: 5))
        snap(app, "h07-editor")
        app.buttons["Cancel"].tap()

        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["New habit"].firstMatch.tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Stretch")
        snap(app, "h08-new-habit")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Stretch added"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Today"].tap()
        let stretch = app.buttons["Mark Stretch done"]
        for _ in 0..<3 where !stretch.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(stretch.waitForExistence(timeout: 5))
        snap(app, "h09-today-with-new-habit")

        app.tabBars.buttons["More"].tap()
        Thread.sleep(forTimeInterval: 1)
        snap(app, "h10-more")
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
