import XCTest

/// Drives Tasks against the local stack (seeded SQLite API, see TodayFlowUITests for the setup).
/// Skipped unless the test runner gets TEST_RUNNER_POZZY_API_BASE and TEST_RUNNER_POZZY_DEV_TOKEN.
/// Screenshots are kept as attachments in the result bundle.
final class TasksFlowUITests: XCTestCase {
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
        app.buttons["Tasks"].firstMatch.tap()
        return app
    }

    @MainActor
    func testScreens() throws {
        let app = try launch()
        XCTAssertTrue(app.buttons["Complete Pay rent"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.5)
        snap(app, "tasks-01-list")
        app.swipeUp()
        snap(app, "tasks-02-list-scrolled")
        app.swipeDown()
        app.buttons["Matrix"].tap()
        XCTAssertTrue(app.staticTexts["Urgent and important"].waitForExistence(timeout: 3))
        snap(app, "tasks-03-matrix")
        app.swipeUp()
        snap(app, "tasks-04-matrix-scrolled")
        app.swipeDown()
        app.buttons["List"].tap()

        app.buttons["Filter tasks"].tap()
        XCTAssertTrue(app.buttons["Show completed"].waitForExistence(timeout: 3))
        snap(app, "tasks-05-filter-menu")
        app.buttons["Show completed"].tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(scroll(app, to: app.buttons["Mark Old finished task not done"]))
        snap(app, "tasks-05b-done-section")
        app.swipeDown()
        app.swipeDown()
        app.swipeDown()

        let demo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Prepare client demo'")).firstMatch
        demo.tap()
        XCTAssertTrue(app.navigationBars["Edit task"].waitForExistence(timeout: 5))
        snap(app, "tasks-06-editor")
        app.swipeUp()
        snap(app, "tasks-07-editor-bottom")
        app.buttons["Cancel"].tap()
    }

    @MainActor
    func testCreateEditCompleteScheduleMoveDelete() throws {
        let app = try launch()
        XCTAssertTrue(app.buttons["Complete Pay rent"].waitForExistence(timeout: 10))

        // Create
        app.buttons["New task"].tap()
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.typeText("Water the plants")
        let urgent = app.switches["Urgent"].firstMatch
        urgent.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        snap(app, "tasks-10-new")
        app.buttons["Add"].tap()
        XCTAssertTrue(app.staticTexts["Added “Water the plants”"].waitForExistence(timeout: 5))

        // Complete with Undo
        app.buttons["Complete Pay rent"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Completed “Pay rent”'")).firstMatch.waitForExistence(timeout: 5))
        snap(app, "tasks-11-completed-undo")
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["Reopened “Pay rent”"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Complete Pay rent"].waitForExistence(timeout: 5))

        // Complete by swipe (a long swipe completes at once, a short one shows Done)
        let parcel = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'pick up parcel'")).firstMatch
        XCTAssertTrue(scroll(app, to: parcel))
        parcel.swipeRight()
        snap(app, "tasks-12-swipe-done")
        let doneAction = app.buttons["Done"].firstMatch
        if doneAction.waitForExistence(timeout: 1) { doneAction.tap() }
        XCTAssertTrue(app.staticTexts["Completed “pick up parcel”"].waitForExistence(timeout: 5))
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.buttons["Complete pick up parcel"].waitForExistence(timeout: 5))
        app.swipeDown()
        app.swipeDown()

        // Edit
        let passport = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Renew passport'")).firstMatch
        XCTAssertTrue(scroll(app, to: passport))
        passport.tap()
        let editTitle = app.textFields["Title"]
        XCTAssertTrue(editTitle.waitForExistence(timeout: 5))
        editTitle.tap()
        editTitle.typeText(" and ID card")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Saved “Renew passport and ID card”"].waitForExistence(timeout: 5))

        // Suggest a slot and accept the first one
        let thesis = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Submit thesis'")).firstMatch
        XCTAssertTrue(scroll(app, to: thesis, up: true))
        thesis.tap()
        XCTAssertTrue(app.navigationBars["Edit task"].waitForExistence(timeout: 5))
        app.swipeUp()
        app.buttons["Suggest a slot"].tap()
        let accept = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Accept'")).firstMatch
        XCTAssertTrue(accept.waitForExistence(timeout: 10))
        snap(app, "tasks-13-slots")
        accept.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Scheduled'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Unschedule"].waitForExistence(timeout: 5))
        snap(app, "tasks-14-scheduled-in-editor")
        app.buttons["Unschedule"].tap()
        XCTAssertTrue(app.staticTexts["Unscheduled"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()

        // Move to another quadrant from the context menu
        let rent = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pay rent'")).firstMatch
        XCTAssertTrue(scroll(app, to: rent, up: true))
        rent.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Move to"].waitForExistence(timeout: 3))
        snap(app, "tasks-15-context-menu")
        app.buttons["Move to"].tap()
        XCTAssertTrue(app.buttons["Do first"].waitForExistence(timeout: 3))
        app.buttons["Do first"].tap()
        XCTAssertTrue(app.staticTexts["Moved to Do first"].waitForExistence(timeout: 5))
        app.buttons["Matrix"].tap()
        snap(app, "tasks-16-matrix-after-move")
        app.buttons["List"].tap()

        // Delete with confirmation
        let trading = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Read trading'")).firstMatch
        XCTAssertTrue(scroll(app, to: trading))
        trading.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Delete task"].waitForExistence(timeout: 3))
        snap(app, "tasks-17-delete-confirm")
        app.buttons["Delete task"].tap()
        XCTAssertTrue(app.staticTexts["Deleted “Read trading journal notes”"].waitForExistence(timeout: 5))
        snap(app, "tasks-18-after-delete")
    }

    /// Lists load rows lazily: swipe up until the element is on screen.
    @MainActor
    private func scroll(_ app: XCUIApplication, to element: XCUIElement, up: Bool = false, tries: Int = 6) -> Bool {
        for _ in 0..<tries {
            if element.exists && element.isHittable { return true }
            if up { app.swipeDown() } else { app.swipeUp() }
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
