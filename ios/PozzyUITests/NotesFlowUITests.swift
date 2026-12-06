import XCTest

/// Drives Notes against the local stack, starting from no notes: create with markdown, area, tags
/// and a pin, preview, read, edit, unpin, search, filter by tag and delete. Skipped unless the
/// test runner gets the local API and a dev token:
///   TEST_RUNNER_POZZY_API_BASE=http://127.0.0.1:5063 TEST_RUNNER_POZZY_DEV_TOKEN=<token> xcodebuild test ...
final class NotesFlowUITests: XCTestCase {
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
        let notes = app.buttons["Notes"].firstMatch
        XCTAssertTrue(notes.waitForExistence(timeout: 5))
        notes.tap()
        return app
    }

    @MainActor
    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
    }

    @MainActor
    private func gone(_ element: XCUIElement) {
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        waitForExpectations(timeout: 10)
    }

    /// Toggles sit at the trailing edge of their row; a tap in the middle hits the label.
    @MainActor
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    @MainActor
    private func createNote(_ app: XCUIApplication, title: String, body: String, area: String?, tags: [String], pinned: Bool, snapPreview: Bool = false) {
        app.navigationBars.buttons["New note"].tap()
        let titleField = app.textFields["Title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.tap()
        titleField.typeText(title)
        let bodyView = app.textViews["Body"]
        bodyView.tap()
        bodyView.typeText(body)
        if let area {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Area'")).firstMatch.tap()
            app.buttons[area].firstMatch.tap()
        }
        if pinned { flip(app.switches["Pinned"]) }
        if !tags.isEmpty {
            app.swipeUp()
            let tagField = app.textFields["Add a tag"]
            tagField.tap()
            for tag in tags { tagField.typeText(tag + "\n") }
        }
        if snapPreview {
            snap(app, "02-editor-write")
            app.swipeDown()
            app.buttons["Preview"].tap()
            snap(app, "03-editor-preview")
        }
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(row(app, title).waitForExistence(timeout: 5))
    }

    @MainActor
    func testCreatePreviewEditPinSearchFilterAndDelete() throws {
        let app = try launch()
        XCTAssertTrue(app.staticTexts["No notes"].waitForExistence(timeout: 10))
        snap(app, "01-empty")

        createNote(app, title: "Thesis outline",
                   body: "# Chapters\n- Introduction\n- **Method**: panel data\n- [x] Pick a topic\n\nSee [the guide](https://example.com) and `notes.md`.",
                   area: "Study", tags: ["thesis", "uva"], pinned: true, snapPreview: true)
        createNote(app, title: "Groceries", body: "- Milk\n- Bread", area: nil, tags: ["home"], pinned: false)
        XCTAssertTrue(app.staticTexts["Pinned"].exists)
        snap(app, "04-list")

        // Read it, then edit the title.
        row(app, "Thesis outline").tap()
        XCTAssertTrue(app.staticTexts["Chapters"].waitForExistence(timeout: 5))
        snap(app, "05-detail")
        app.navigationBars.buttons["Edit"].tap()
        let titleField = app.textFields["Title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap() // cursor at the end
        titleField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + "Thesis plan")
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Thesis plan"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Unpin"].tap()
        XCTAssertTrue(app.staticTexts["Unpinned"].waitForExistence(timeout: 5))
        snap(app, "06-detail-edited")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(row(app, "Thesis plan").waitForExistence(timeout: 5))

        // Search.
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("milk")
        gone(row(app, "Thesis plan"))
        XCTAssertTrue(row(app, "Groceries").exists)
        snap(app, "07-search")
        app.buttons["Close"].firstMatch.tap() // the search field's close button on iOS 26
        XCTAssertTrue(row(app, "Thesis plan").waitForExistence(timeout: 5))

        // Filter by tag from the menu.
        app.navigationBars.buttons["Filters"].tap()
        let tagMenu = app.buttons["Tag"].firstMatch
        XCTAssertTrue(tagMenu.waitForExistence(timeout: 5))
        snap(app, "08-filter-menu")
        tagMenu.tap()
        app.buttons["#thesis"].firstMatch.tap()
        gone(row(app, "Groceries"))
        XCTAssertTrue(app.staticTexts["#thesis"].waitForExistence(timeout: 5))
        snap(app, "09-filtered")
        app.buttons["Clear"].tap()
        XCTAssertTrue(row(app, "Groceries").waitForExistence(timeout: 5))

        // Delete with confirmation.
        row(app, "Groceries").swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        let confirm = app.buttons["Delete note"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        snap(app, "10-delete-confirm")
        confirm.tap()
        // The row leaving is the proof; the toast only lives four seconds, too short to assert
        // on a busy machine.
        gone(row(app, "Groceries"))
        snap(app, "11-deleted")
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
