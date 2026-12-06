import XCTest

/// Drives the weekly review against the local stack with AI off. Expects the seed plus the
/// review data of the study agent's reset script: week 47 finalized, week 48 a draft, this
/// week (49, 30 Nov) without a review. Skipped unless the test runner gets the local API and a
/// dev token:
///   TEST_RUNNER_POZZY_API_BASE=http://127.0.0.1:5064 TEST_RUNNER_POZZY_DEV_TOKEN=<token> xcodebuild test ...
final class ReviewFlowUITests: XCTestCase {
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
        app.buttons["Weekly review"].tap()
        return app
    }

    @MainActor
    func testGenerateEditFinalizeAndEarlierWeeks() throws {
        let app = try launch()
        let generate = app.buttons["Generate review"]
        XCTAssertTrue(generate.waitForExistence(timeout: 10))
        snap(app, "review-01-empty")

        // With AI off the draft comes from the rules.
        generate.tap()
        XCTAssertTrue(app.staticTexts["Review drafted from the numbers"].waitForExistence(timeout: 20))
        snap(app, "review-02-draft")

        let more = app.buttons["Habits, hours and more"]
        for _ in 0..<3 where !more.isHittable { app.swipeUp() }
        more.tap()
        XCTAssertTrue(app.navigationBars["Numbers"].waitForExistence(timeout: 5))
        snap(app, "review-03-numbers")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Notes save when the field lets go.
        let notes = app.descendants(matching: .any)["review-notes"].firstMatch
        for _ in 0..<4 where !notes.isHittable { app.swipeUp() }
        notes.tap()
        notes.typeText("Strong study week, work slipped.")
        snap(app, "review-04-typing-notes")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Notes saved"].waitForExistence(timeout: 5))

        // Add a goal to next week's focus, then remove one with Undo.
        let add = app.buttons["Add goal"]
        for _ in 0..<4 where !add.isHittable { app.swipeUp() }
        add.tap()
        let goal = app.textFields["Goal"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        goal.typeText("Read two papers")
        picker(app, "Area").tap()
        app.buttons["Personal"].tap()
        snap(app, "review-05-focus-sheet")
        app.buttons["Save"].tap()
        let added = row(app, "Read two papers")
        XCTAssertTrue(added.waitForExistence(timeout: 5))
        for _ in 0..<3 where !added.isHittable { app.swipeUp() }
        snap(app, "review-06-focus")

        row(app, "Ship the invoice export").swipeLeft()
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["Removed Ship the invoice export"].waitForExistence(timeout: 5))
        app.buttons["Undo"].tap()
        XCTAssertTrue(row(app, "Ship the invoice export").waitForExistence(timeout: 5))

        // Finalize makes next week's goals and locks the review.
        let finalize = app.buttons["Finalize week"]
        for _ in 0..<3 where !finalize.isHittable { app.swipeUp() }
        finalize.tap()
        confirm(app, "Finalize week")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Created'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Add goal"].exists)
        snap(app, "review-07-finalized")

        // Earlier weeks: last week is a draft, the week before is finalized and reads only.
        for _ in 0..<6 { app.swipeDown() }
        app.buttons["Previous week"].tap()
        XCTAssertTrue(app.staticTexts["Last week"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Draft"].waitForExistence(timeout: 5))
        snap(app, "review-08-last-week-draft")
        app.buttons["Previous week"].tap()
        XCTAssertTrue(app.staticTexts["Week 47"].waitForExistence(timeout: 5))
        let oldNotes = app.staticTexts["Slow week, too many meetings."]
        for _ in 0..<4 where !oldNotes.isHittable { app.swipeUp() }
        XCTAssertTrue(oldNotes.exists)
        XCTAssertFalse(app.buttons["Finalize week"].exists)
        snap(app, "review-09-finalized-earlier")

        // The week menu jumps back to this week.
        for _ in 0..<6 { app.swipeDown() }
        app.navigationBars.buttons["Choose week"].tap()
        snap(app, "review-10-week-menu")
        app.buttons["This week"].tap()
        XCTAssertTrue(app.staticTexts["This week"].waitForExistence(timeout: 5))
    }

    /// A menu picker in a form: its label reads "<title>, <current value>".
    @MainActor
    private func picker(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ",")).firstMatch
    }

    /// A list row by its title: SwiftUI may expose a row as one element whose label starts
    /// with the title, or the title as its own text.
    @MainActor
    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, title + ",")).firstMatch
    }

    /// The confirmation dialog repeats the button's label; its button is the one that can be
    /// tapped while the dialog is up.
    @MainActor
    private func confirm(_ app: XCUIApplication, _ label: String) {
        let matches = app.buttons.matching(identifier: label)
        let deadline = Date().addingTimeInterval(5)
        while matches.count < 2 && Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        Thread.sleep(forTimeInterval: 0.5) // let the dialog finish appearing
        let hittable = (0..<matches.count).map { matches.element(boundBy: $0) }.filter(\.isHittable)
        (hittable.last ?? matches.element(boundBy: matches.count - 1)).tap()
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
