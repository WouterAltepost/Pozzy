import XCTest

/// Drives Mail against the local stack. Mail needs accounts and emails, which the API only gets
/// from IMAP, so the stack must be seeded with rows first (four accounts, nine emails: Sanne de
/// Vries P1, UvA Canvas and Mum P2, Bunq and Pieter Jansen P3, GitHub and The Browser P4, two
/// handled). Skipped unless the test runner gets the local API and a dev token:
///   TEST_RUNNER_POZZY_API_BASE=http://127.0.0.1:5063 TEST_RUNNER_POZZY_DEV_TOKEN=<token> xcodebuild test ...
final class MailFlowUITests: XCTestCase {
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
        let more = app.tabBars.buttons["More"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let mail = app.buttons["Mail"].firstMatch
        XCTAssertTrue(mail.waitForExistence(timeout: 5))
        mail.tap()
        return app
    }

    @MainActor
    private func row(_ app: XCUIApplication, _ sender: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", sender)).firstMatch
    }

    @MainActor
    private func text(_ app: XCUIApplication, beginning prefix: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    @MainActor
    func testInboxSwipesFiltersSearchAndSync() throws {
        let app = try launch()
        XCTAssertTrue(row(app, "Sanne de Vries").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.5)
        snap(app, "01-inbox")

        // Swipe right: handled, with Undo bringing the row back.
        let mum = row(app, "Mum")
        mum.swipeRight()
        // The swipe button, not the Handled segment above the list.
        let handledAction = app.buttons.matching(NSPredicate(format: "label == 'Handled' AND identifier == 'checkmark'")).firstMatch
        if handledAction.waitForExistence(timeout: 1), handledAction.isHittable {
            handledAction.tap()
        }
        XCTAssertTrue(app.staticTexts["Marked handled"].waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "Mum").exists)
        snap(app, "02-handled-with-undo")
        app.buttons["Undo"].tap()
        XCTAssertTrue(row(app, "Mum").waitForExistence(timeout: 5))

        // Swipe left: a task from the email.
        row(app, "Bunq").swipeLeft()
        snap(app, "03-swipe-task")
        if app.buttons["Task"].waitForExistence(timeout: 1), app.buttons["Task"].isHittable {
            app.buttons["Task"].tap()
        }
        XCTAssertTrue(text(app, beginning: "Task “Your monthly statement").waitForExistence(timeout: 5))
        snap(app, "04-task-created")

        // The filter sheet: category School leaves only the Canvas email.
        app.buttons["Filters"].tap()
        let category = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Category'")).firstMatch
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        snap(app, "05-filter-sheet")
        category.tap()
        app.buttons["School"].firstMatch.tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["1 filter on"].waitForExistence(timeout: 5))
        XCTAssertTrue(row(app, "UvA Canvas").waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "Sanne de Vries").exists)
        snap(app, "06-filtered-school")
        app.buttons["Clear"].tap()
        XCTAssertTrue(row(app, "Sanne de Vries").waitForExistence(timeout: 5))

        // Handled mode shows what was dealt with.
        app.buttons["Handled"].firstMatch.tap()
        XCTAssertTrue(row(app, "Study advisor").waitForExistence(timeout: 5))
        snap(app, "07-handled-mode")
        app.buttons["Inbox"].firstMatch.tap()
        XCTAssertTrue(row(app, "Sanne de Vries").waitForExistence(timeout: 5))

        // Search.
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("statement")
        XCTAssertTrue(row(app, "Bunq").waitForExistence(timeout: 5))
        let sanneGone = NSPredicate(format: "exists == false")
        expectation(for: sanneGone, evaluatedWith: row(app, "Sanne de Vries"))
        waitForExpectations(timeout: 5)
        snap(app, "08-search")
        app.buttons["Close"].firstMatch.tap() // the search field's close button on iOS 26
        XCTAssertTrue(row(app, "Sanne de Vries").waitForExistence(timeout: 5))

        // Sync now with no IMAP credentials: every account reports its error, nothing breaks.
        app.buttons["Sync now"].tap()
        XCTAssertTrue(text(app, beginning: "Synced:").waitForExistence(timeout: 10))
        snap(app, "09-synced")
    }

    @MainActor
    func testDetailOverridesTaskReclassifyAndHandled() throws {
        let app = try launch()
        let sanne = row(app, "Sanne de Vries")
        XCTAssertTrue(sanne.waitForExistence(timeout: 10))
        sanne.tap()
        XCTAssertTrue(app.staticTexts["Contract renewal needs your signature today"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Hi Wouter")).firstMatch.waitForExistence(timeout: 5))
        snap(app, "10-detail")

        // Override the priority: the badge follows the API's answer.
        app.swipeUp()
        let priority = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Priority'")).firstMatch
        XCTAssertTrue(priority.waitForExistence(timeout: 5))
        snap(app, "11-detail-actions")
        priority.tap()
        app.buttons["Important"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Clear overrides"].waitForExistence(timeout: 5))
        snap(app, "12-priority-overridden")

        app.buttons["Create task from email"].tap()
        XCTAssertTrue(text(app, beginning: "Task “Contract renewal").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["A task exists for this email"].waitForExistence(timeout: 5))
        snap(app, "13-task-exists")

        app.buttons["Reclassify"].tap()
        XCTAssertTrue(app.staticTexts["Reclassified by rules."].waitForExistence(timeout: 10))

        app.buttons["Clear overrides"].tap()
        XCTAssertTrue(app.staticTexts["Overrides cleared"].waitForExistence(timeout: 5))

        app.buttons["Mark handled"].tap()
        XCTAssertTrue(app.staticTexts["Marked handled"].waitForExistence(timeout: 5))
        app.swipeDown()
        app.swipeDown()
        snap(app, "14-detail-handled")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(row(app, "UvA Canvas").waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "Sanne de Vries").exists)
        snap(app, "15-back-in-inbox")

        // Put it back so the other test finds the inbox as seeded: unhandle from Handled.
        app.buttons["Handled"].firstMatch.tap()
        let handledSanne = row(app, "Sanne de Vries")
        XCTAssertTrue(handledSanne.waitForExistence(timeout: 5))
        handledSanne.swipeRight()
        if app.buttons["Unhandle"].waitForExistence(timeout: 1), app.buttons["Unhandle"].isHittable {
            app.buttons["Unhandle"].tap()
        }
        XCTAssertTrue(app.staticTexts["Marked unhandled"].waitForExistence(timeout: 5))
        app.buttons["Inbox"].firstMatch.tap()
        XCTAssertTrue(row(app, "Sanne de Vries").waitForExistence(timeout: 5))
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
