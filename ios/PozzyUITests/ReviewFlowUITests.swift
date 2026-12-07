import XCTest

/// Drives the weekly check-in, the archive with the PDF, and the habit page's Why section
/// against the local stack (`api/scripts/local_ios_stack.py`): three weeks ago a week from the
/// old review, two weeks ago submitted with a report, last week a draft, this week's row empty;
/// Gym, Read 20 pages and Run asked about.
/// The check-in test submits this week, so re-seed the stack before running it again. Skipped
/// unless the test runner gets the local API and a dev token:
///   TEST_RUNNER_POZZY_API_BASE=http://127.0.0.1:5055 TEST_RUNNER_POZZY_DEV_TOKEN=<token> xcodebuild test ...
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
        return app
    }

    @MainActor
    private func openArchive(_ app: XCUIApplication) {
        app.tabBars.buttons["More"].tap()
        app.buttons["Weekly review"].tap()
        XCTAssertTrue(app.navigationBars["Weekly review"].waitForExistence(timeout: 10))
    }

    private var weeks: (this: Int, last: Int, twoAgo: Int, threeAgo: Int) {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let week = { (offset: Int) in calendar.component(.weekOfYear, from: Date().addingTimeInterval(Double(offset) * 7 * 86_400)) }
        return (week(0), week(-1), week(-2), week(-3))
    }

    @MainActor
    func testCheckinFromTheArchiveAndSubmit() throws {
        let app = try launch()
        openArchive(app)
        snap(app, "r01-archive")

        let thisWeek = app.buttons["review-week-\(weeks.this)"]
        XCTAssertTrue(thisWeek.waitForExistence(timeout: 10))
        thisWeek.tap()
        XCTAssertTrue(app.navigationBars["Week \(weeks.this)"].waitForExistence(timeout: 10))

        // Step 1: stars and scores.
        app.buttons["4 stars"].tap()
        app.buttons["Energy 3"].tap()
        app.buttons["Sleep 4"].tap()
        snap(app, "r02-week")
        app.buttons["review-next"].tap()

        // Step 2: a tag and the week in one line.
        let travel = app.buttons["travel"]
        XCTAssertTrue(travel.waitForExistence(timeout: 5))
        travel.tap()
        let note = app.textViews["review-week-note"].exists ? app.textViews["review-week-note"] : app.textFields["review-week-note"]
        note.tap()
        note.typeText("Long days at the library.")
        snap(app, "r03-context")
        app.buttons["review-next"].tap()

        // Steps 3 to 5: one page per habit; a reason on the first.
        let lowEnergy = app.buttons["Low energy"]
        XCTAssertTrue(lowEnergy.waitForExistence(timeout: 5))
        snap(app, "r04-habit")
        lowEnergy.tap()
        XCTAssertTrue(app.buttons["Low energy"].isSelected)
        for _ in 0..<3 { app.buttons["review-next"].tap() }

        // Last step: next week, then Submit.
        let intent = app.textViews["review-intent-next"].exists ? app.textViews["review-intent-next"] : app.textFields["review-intent-next"]
        XCTAssertTrue(intent.waitForExistence(timeout: 5))
        intent.tap()
        intent.typeText("Read before 22:00")
        snap(app, "r05-next-week")
        app.buttons["review-next"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Check-in done'")).firstMatch.waitForExistence(timeout: 10))
        snap(app, "r06-submitted")

        // Opening it again shows what was saved.
        app.buttons["review-week-\(weeks.this)"].tap()
        XCTAssertTrue(app.navigationBars["Week \(weeks.this)"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["4 stars"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["4 stars"].isSelected)
        app.buttons["Close"].tap()
    }

    @MainActor
    func testReportOpensAsPDF() throws {
        let app = try launch()
        openArchive(app)
        let reported = app.buttons["review-week-\(weeks.twoAgo)"]
        XCTAssertTrue(reported.waitForExistence(timeout: 10))
        reported.tap()
        // QuickLook names the preview after the file.
        let title = NSPredicate(format: "label CONTAINS 'Pozzy-weekly-report'")
        XCTAssertTrue(app.descendants(matching: .any).matching(title).firstMatch.waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1.5)
        snap(app, "r07-pdf")
    }

    @MainActor
    func testOldReviewWeekShowsItsReflection() throws {
        let app = try launch()
        openArchive(app)
        let old = app.buttons["review-week-\(weeks.threeAgo)"]
        for _ in 0..<3 where !old.isHittable { app.swipeUp() }
        XCTAssertTrue(old.waitForExistence(timeout: 10))
        old.tap()
        XCTAssertTrue(app.navigationBars["Week \(weeks.threeAgo)"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Tired after the trip."].waitForExistence(timeout: 5))
        snap(app, "r07b-old-review")
        app.buttons["Done"].tap()
    }

    @MainActor
    func testTodayCardAndIntention() throws {
        let app = try launch()
        let card = app.buttons["review-today-card"]
        guard card.waitForExistence(timeout: 10) else {
            throw XCTSkip("No check-in open right now (Wednesday 20:00 to Sunday 20:00)")
        }
        snap(app, "r08-today-card")
        card.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 10))
        snap(app, "r09-checkin-from-today")
        app.buttons["Close"].tap()
    }

    @MainActor
    func testHabitPageWhySectionAndEditorSwitch() throws {
        let app = try launch()
        app.tabBars.buttons["Habits"].tap()
        let gym = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gym'")).firstMatch
        XCTAssertTrue(gym.waitForExistence(timeout: 10))
        gym.tap()
        XCTAssertTrue(app.navigationBars["Gym"].waitForExistence(timeout: 5))

        let lastWeek = app.buttons["Week \(weeks.last)"]
        for _ in 0..<4 where !lastWeek.isHittable { app.swipeUp() }
        XCTAssertTrue(lastWeek.waitForExistence(timeout: 5))
        lastWeek.tap()
        let examWeek = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Exam week'")).firstMatch
        XCTAssertTrue(examWeek.waitForExistence(timeout: 5))
        snap(app, "r10-why-week")
        app.swipeUp()
        snap(app, "r11-why-counts")

        app.navigationBars["Gym"].buttons["Edit"].tap()
        XCTAssertTrue(app.navigationBars["Edit habit"].waitForExistence(timeout: 5))
        let toggle = app.switches["Ask in weekly check-in"]
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
        XCTAssertTrue(toggle.exists)
        XCTAssertEqual(toggle.value as? String, "1")
        snap(app, "r12-editor-switch")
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
