import XCTest

/// Drives the Hours screen against the local stack. Skipped unless the test runner gets the
/// local API and a dev token:
///   TEST_RUNNER_POZZY_API_BASE=http://127.0.0.1:5055 TEST_RUNNER_POZZY_DEV_TOKEN=<token> xcodebuild test ...
/// Walks the timer (start, survive a relaunch, stop and log, discard), Log time, editing and
/// deleting an entry, and the previous week. Screenshots are kept as attachments.
final class HoursFlowUITests: XCTestCase {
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
    private func openHours(_ app: XCUIApplication) {
        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let hours = app.buttons["Hours"]
        XCTAssertTrue(hours.waitForExistence(timeout: 5))
        hours.tap()
        XCTAssertTrue(app.navigationBars["Hours"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Discard"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testTimerSurvivesRelaunchThenStopsAndLogs() throws {
        var app = try launch()
        openHours(app)
        // A timer left over from an earlier run: throw it away first.
        if app.buttons["Discard"].isEnabled {
            app.buttons["Discard"].tap()
            app.buttons["Discard Timer"].tap()
        }
        snap(app, "hours-01-screen")

        let note = app.textFields["What are you working on?"]
        note.tap()
        note.typeText("Timer test")
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Stop and log"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 2)
        snap(app, "hours-02-running")

        // Closing the app keeps the timer: it is on the device, not in memory.
        app.terminate()
        app = try launch()
        openHours(app)
        XCTAssertTrue(app.buttons["Stop and log"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["What are you working on?"].value as? String, "Timer test")
        snap(app, "hours-03-running-after-relaunch")

        app.buttons["Stop and log"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Logged 1m'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 3))
        snap(app, "hours-04-stopped-and-logged")

        // Start and discard, with the confirmation.
        app.buttons["Start"].tap()
        app.buttons["Discard"].tap()
        let discard = app.buttons["Discard Timer"]
        XCTAssertTrue(discard.waitForExistence(timeout: 3))
        snap(app, "hours-05-discard-confirm")
        discard.tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testLogEditDeleteAndWeeks() throws {
        let app = try launch()
        openHours(app)

        // Log time from the toolbar.
        app.buttons["Log time"].tap()
        XCTAssertTrue(app.navigationBars["Log Time"].waitForExistence(timeout: 5))
        let noteField = field(app, "Note")
        XCTAssertTrue(noteField.waitForExistence(timeout: 3))
        noteField.tap()
        noteField.typeText("Reading papers")
        snap(app, "hours-06-log-sheet")
        app.buttons["Add"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Reading papers'")).firstMatch.waitForExistence(timeout: 5))

        // Edit it: change the note.
        let entry = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reading papers'")).firstMatch
        scroll(app, to: entry)
        entry.tap()
        XCTAssertTrue(app.navigationBars["Edit Entry"].waitForExistence(timeout: 5))
        let editNote = field(app, "Note", value: "Reading papers")
        // Tap the far end so the cursor lands after the text, not in front of it.
        editNote.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        editNote.typeText(" for thesis")
        snap(app, "hours-07-edit-sheet")
        app.buttons["Save"].tap()
        let edited = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reading papers for thesis'")).firstMatch
        XCTAssertTrue(edited.waitForExistence(timeout: 5))
        scroll(app, to: edited)
        snap(app, "hours-08-after-edit")

        // Swipe to delete, with the confirmation.
        edited.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        let confirm = app.buttons["Delete Entry"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        confirm.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Deleted'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(edited.waitForExistence(timeout: 1))

        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        snap(app, "hours-09-scrolled")

        // Last week, then back. The week switcher sits below the timer and the suggestions.
        app.swipeDown()
        app.swipeDown()
        let previous = app.buttons["Previous week"]
        scroll(app, to: previous)
        previous.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Last week'")).firstMatch.waitForExistence(timeout: 5))
        snap(app, "hours-10-last-week")
        app.buttons["Next week"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'This week'")).firstMatch.waitForExistence(timeout: 5))
    }

    /// Swipe up until the element is on screen and clear of the tab bar (the list is lazy).
    @MainActor
    private func scroll(_ app: XCUIApplication, to element: XCUIElement) {
        let tabBarTop = app.tabBars.firstMatch.frame.minY
        for _ in 0..<8 {
            if element.exists && element.isHittable && element.frame.maxY < tabBarTop - 20 { return }
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(element.exists && element.isHittable, "Could not scroll to \(element)")
    }

    /// A multi-line text field shows up as a text view, and once filled in it is found by its
    /// text rather than its placeholder.
    @MainActor
    private func field(_ app: XCUIApplication, _ name: String, value: String? = nil) -> XCUIElement {
        let text = value ?? name
        return app.descendants(matching: .any).matching(NSPredicate(format: "(elementType == %d OR elementType == %d) AND (identifier == %@ OR placeholderValue == %@ OR label == %@ OR value == %@)", XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue, name, name, name, text)).firstMatch
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
