import XCTest

/// Drives Settings (More, Settings) against the local stack with a seeded iCloud account, three
/// mail accounts, AI calls and job runs. The integrations are blank, so Sync and Test fail with
/// the server's message, which is what the screens must show. Skipped without the local stack.
final class SettingsFlowUITests: XCTestCase {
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
        app.buttons["Settings"].tap()
        return app
    }

    @MainActor
    func testEditSaveAndIntegrations() throws {
        let app = try launch()
        let window = row(app, "Working window")
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        snap(app, "01-settings-root")

        // Working window: add Saturday, Save, the row value follows.
        window.tap()
        app.buttons["Saturday"].tap()
        let save = app.navigationBars.buttons["Save"]
        XCTAssertTrue(save.isEnabled)
        XCTAssertTrue(app.navigationBars.buttons["Cancel"].exists)
        snap(app, "02-working-window-dirty")
        save.tap()
        XCTAssertTrue(app.staticTexts["Settings saved."].waitForExistence(timeout: 5))
        back(app)
        XCTAssertTrue(row(app, "Working window").label.contains("Mon to Sat"))

        // Hour targets: give Personal four hours.
        row(app, "Hour targets").tap()
        let personal = app.textFields["Personal hours per week"]
        XCTAssertTrue(personal.waitForExistence(timeout: 5))
        personal.tap()
        personal.typeText("4")
        snap(app, "03-hour-targets")
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Settings saved."].waitForExistence(timeout: 5))
        back(app)

        // Tasks and planning: one more do per day.
        row(app, "Tasks and planning").tap()
        let dosStepper = app.steppers.matching(NSPredicate(format: "label CONTAINS \"Do's per day\"")).firstMatch
        XCTAssertTrue(dosStepper.waitForExistence(timeout: 5))
        dosStepper.buttons.element(boundBy: 1).tap()
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Settings saved."].waitForExistence(timeout: 5))
        snap(app, "04-planning-saved")
        back(app)

        // AI features: switch the weekly reflection off.
        row(app, "AI features").tap()
        let reflection = app.switches["Weekly reflection"]
        XCTAssertTrue(reflection.waitForExistence(timeout: 5))
        reflection.switches.firstMatch.tap()
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Settings saved."].waitForExistence(timeout: 5))
        snap(app, "05-ai-features")
        back(app)
        XCTAssertTrue(row(app, "AI features").label.contains("5 of 6 on"))

        // AI spend.
        row(app, "AI spend").tap()
        XCTAssertTrue(app.staticTexts["By feature"].waitForExistence(timeout: 10))
        snap(app, "06-ai-spend")
        back(app)

        // iCloud calendar: select Work, Save; Sync now shows the server's error.
        row(app, "iCloud calendar").tap()
        let work = app.switches["Work"]
        XCTAssertTrue(work.waitForExistence(timeout: 5))
        work.switches.firstMatch.tap()
        snap(app, "07-calendar-dirty")
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Calendars saved."].waitForExistence(timeout: 5))
        app.swipeUp()
        app.buttons["Sync now"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'ICLOUD_APP_PASSWORD'")).firstMatch.waitForExistence(timeout: 10))
        snap(app, "08-calendar-sync-error")
        back(app)

        // Mail accounts: switch the study account on, test one, sync.
        row(app, "Mail accounts").tap()
        let study = app.switches["Sync w.altepost@student.uva.nl"]
        XCTAssertTrue(study.waitForExistence(timeout: 5))
        study.switches.firstMatch.tap()
        app.buttons["Test wout.altepost@gmail.com"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Failed: '")).firstMatch.waitForExistence(timeout: 10))
        snap(app, "09-mail-accounts")
        app.swipeUp()
        app.buttons["Sync now"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Synced 0 new emails'")).firstMatch.waitForExistence(timeout: 10))
        snap(app, "10-mail-synced")
        back(app)

        // Background jobs.
        row(app, "Background jobs").tap()
        XCTAssertTrue(app.staticTexts["Calendar sync"].waitForExistence(timeout: 5))
        snap(app, "11-jobs")
        back(app)
        app.swipeUp()
        snap(app, "12-settings-root-bottom")
    }

    @MainActor
    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    @MainActor
    private func back(_ app: XCUIApplication) {
        app.navigationBars.buttons["Settings"].tap()
        XCTAssertTrue(row(app, "Working window").waitForExistence(timeout: 5))
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
