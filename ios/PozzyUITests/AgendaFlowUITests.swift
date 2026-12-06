import XCTest

/// Drives the Agenda screens against the local stack. Skipped unless the test runner gets the
/// local API and a dev token:
///   TEST_RUNNER_POZZY_API_BASE=http://127.0.0.1:5055 TEST_RUNNER_POZZY_DEV_TOKEN=<token> xcodebuild test ...
/// With the plain local stack (no iCloud account) it checks the screen renders and says so. With
/// a calendar account and events in the mirror (a CalDAV fake behind the local API, seeded with
/// "Dentist" today and a weekly "Statistics lecture" on today's weekday) it walks detail, edit, the read-only
/// recurring event, create, delete, another day and Sync now. Screenshots are kept as attachments.
final class AgendaFlowUITests: XCTestCase {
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
    private func openAgenda(_ app: XCUIApplication) {
        let more = app.tabBars.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let agenda = app.buttons["Agenda"]
        XCTAssertTrue(agenda.waitForExistence(timeout: 5))
        agenda.tap()
        XCTAssertTrue(app.navigationBars["Agenda"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Previous week"].waitForExistence(timeout: 10))
    }

    @MainActor
    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    @MainActor
    func testAgendaDayDetailEditCreateDeleteAndSync() throws {
        let app = try launch()
        openAgenda(app)
        Thread.sleep(forTimeInterval: 1)

        if app.staticTexts["No calendar connected"].waitForExistence(timeout: 3) {
            // Integrations off: the screen renders, says why it is empty, and the form explains
            // why saving cannot work.
            snap(app, "agenda-01-no-calendar")
            app.buttons["New event"].tap()
            XCTAssertTrue(app.navigationBars["New Event"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["Add"].isEnabled)
            snap(app, "agenda-02-no-calendar-form")
            app.buttons["Cancel"].tap()
            return
        }

        let dentist = row(app, "Dentist")
        XCTAssertTrue(dentist.waitForExistence(timeout: 10))
        snap(app, "agenda-01-today")

        // Detail, then edit the title and location.
        dentist.tap()
        XCTAssertTrue(app.navigationBars["Event"].waitForExistence(timeout: 5))
        snap(app, "agenda-02-detail")
        app.buttons["Edit"].tap()
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText(" check-up")
        snap(app, "agenda-03-edit-form")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Dentist check-up"].waitForExistence(timeout: 5))
        snap(app, "agenda-04-detail-after-edit")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // A recurring occurrence is read-only and says so.
        let lecture = row(app, "Statistics lecture")
        XCTAssertTrue(lecture.waitForExistence(timeout: 5))
        lecture.tap()
        XCTAssertTrue(app.staticTexts["Repeating event"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Edit"].exists)
        XCTAssertFalse(app.buttons["Delete Event"].exists)
        snap(app, "agenda-05-recurring-read-only")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Create an event on the shown day.
        app.buttons["New event"].tap()
        let newTitle = app.textFields["Title"]
        XCTAssertTrue(newTitle.waitForExistence(timeout: 5))
        newTitle.typeText("Coffee with Bas")
        app.textFields["Location"].tap()
        app.textFields["Location"].typeText("Bagels & Beans")
        snap(app, "agenda-06-new-event")
        app.buttons["Add"].tap()
        let coffee = row(app, "Coffee with Bas")
        XCTAssertTrue(coffee.waitForExistence(timeout: 5))
        snap(app, "agenda-07-created")

        // Swipe to delete, with the confirmation. The new event may sit under the tab bar.
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        coffee.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        let confirm = app.buttons["Delete Event"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        snap(app, "agenda-08-delete-confirm")
        confirm.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Deleted'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(coffee.waitForExistence(timeout: 1))

        // Tomorrow: the multi-day all-day trip sits on top.
        let tomorrow = Self.stripLabel(daysFromToday: 1)
        if !app.buttons[tomorrow].exists { app.buttons["Next week"].tap() }
        XCTAssertTrue(app.buttons[tomorrow].waitForExistence(timeout: 5))
        app.buttons[tomorrow].tap()
        XCTAssertTrue(row(app, "Study trip").waitForExistence(timeout: 5))
        snap(app, "agenda-09-tomorrow")
        app.navigationBars.buttons["Today"].tap()
        XCTAssertTrue(dentist.waitForExistence(timeout: 5))

        // Sync now from the status row at the bottom.
        app.swipeUp()
        let syncNow = app.buttons["Sync Now"]
        XCTAssertTrue(syncNow.waitForExistence(timeout: 5))
        syncNow.tap()
        XCTAssertTrue(app.staticTexts["Calendar synced"].waitForExistence(timeout: 10))
        snap(app, "agenda-10-synced")

        // Go to a date from the menu.
        app.buttons["Agenda options"].tap()
        app.buttons["Go to Date"].tap()
        XCTAssertTrue(app.navigationBars["Go to Date"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        snap(app, "agenda-11-go-to-date")
        app.buttons["Cancel"].tap()
    }

    /// "Thu 3 Dec": how the week strip labels a day, in Amsterdam.
    private static func stripLabel(daysFromToday offset: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let day = calendar.date(byAdding: .day, value: offset, to: .now)!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEE d MMM"
        return formatter.string(from: day)
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
