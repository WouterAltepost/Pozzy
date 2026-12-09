import XCTest

/// Opens every tab and every module behind More in the merged app and keeps a screenshot of
/// each, so one run shows that everything is reachable and renders. Runs against the local
/// stack; skipped without TEST_RUNNER_POZZY_API_BASE and TEST_RUNNER_POZZY_DEV_TOKEN.
final class AppSmokeUITests: XCTestCase {
    @MainActor
    private func launch() throws -> XCUIApplication {
        let env = ProcessInfo.processInfo.environment
        guard let token = env["POZZY_DEV_TOKEN"], let base = env["POZZY_API_BASE"] else {
            throw XCTSkip("Needs the local stack: TEST_RUNNER_POZZY_API_BASE and TEST_RUNNER_POZZY_DEV_TOKEN")
        }
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchEnvironment = ["POZZY_API_BASE": base, "POZZY_DEV_TOKEN": token]
        app.launch()
        return app
    }

    @MainActor
    func testEveryScreenOpens() throws {
        let app = try launch()
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 15))
        snap(app, "s00-today")

        app.buttons["Capture"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        snap(app, "s01-capture-composer")
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() } else { app.swipeDown(velocity: .fast) }
        Thread.sleep(forTimeInterval: 1)

        app.tabBars.buttons["Habits"].tap()
        XCTAssertTrue(app.navigationBars["Habits"].waitForExistence(timeout: 10))
        snap(app, "s02-habits")

        app.tabBars.buttons["Overview"].tap()
        Thread.sleep(forTimeInterval: 3)
        snap(app, "s03-overview")
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        snap(app, "s04-overview-lower")

        app.tabBars.buttons["More"].tap()
        XCTAssertTrue(app.navigationBars["More"].waitForExistence(timeout: 10))
        let modules = ["Agenda", "Tasks", "Goals", "Weekly review", "Locked In", "Mail", "Hours", "Capture", "Study", "Notes", "Settings"]
        for (index, module) in modules.enumerated() {
            let row = app.buttons[module].firstMatch
            if !row.isHittable { app.swipeUp() }
            XCTAssertTrue(row.waitForExistence(timeout: 5), "\(module) row missing")
            row.tap()
            // The More title leaves the bar once the module is pushed.
            let left = app.navigationBars["More"].waitForNonExistence(timeout: 8)
            XCTAssertTrue(left, "\(module) did not open")
            Thread.sleep(forTimeInterval: 2.5)
            XCTAssertEqual(app.state, .runningForeground, "\(module) crashed the app")
            snap(app, String(format: "s%02d-%@", 10 + index, module.lowercased().replacingOccurrences(of: " ", with: "-")))
            app.navigationBars.firstMatch.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.navigationBars["More"].waitForExistence(timeout: 8), "could not return from \(module)")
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
