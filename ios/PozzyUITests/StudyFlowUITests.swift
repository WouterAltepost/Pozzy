import XCTest

/// Drives the Study screens against the local stack. Expects the seed plus the Study data of
/// the study agent's reset script (courses FIN301, ECO240, Thesis seminar; deadlines including
/// "Problem set 4"; applications Adyen, ING, Booking.com, Rabobank). Skipped unless the test
/// runner gets the local API and a dev token:
///   TEST_RUNNER_POZZY_API_BASE=http://127.0.0.1:5064 TEST_RUNNER_POZZY_DEV_TOKEN=<token> xcodebuild test ...
final class StudyFlowUITests: XCTestCase {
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
        app.buttons["Study"].tap()
        return app
    }

    @MainActor
    func testDeadlinesCoursesAndApplications() throws {
        let app = try launch()
        let toggle = app.buttons["Mark Problem set 4 done"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        snap(app, "study-01-list")

        // Done from the circle, with Undo in the toast.
        toggle.tap()
        XCTAssertTrue(app.staticTexts["Problem set 4 done"].waitForExistence(timeout: 5))
        snap(app, "study-02-done-toast")
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.buttons["Mark Problem set 4 done"].waitForExistence(timeout: 5))

        // New deadline: title, course, save.
        app.navigationBars.buttons["Add"].tap()
        app.buttons["New deadline"].tap()
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Essay outline")
        picker(app, "Course").tap()
        app.buttons["Corporate Finance"].tap()
        snap(app, "study-03-new-deadline")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Added Essay outline"].waitForExistence(timeout: 5))

        // Its detail shows the task the API made; edit the title, then delete it.
        row(app, "Essay outline").tap()
        XCTAssertTrue(app.staticTexts["Essay outline (FIN301)"].waitForExistence(timeout: 5))
        snap(app, "study-04-deadline-detail")
        app.buttons["Edit"].tap()
        let edit = app.textFields["Title"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        clear(edit)
        edit.typeText("Essay final")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Saved Essay final"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Essay final (FIN301)"].waitForExistence(timeout: 5))
        app.buttons["Delete deadline"].tap()
        confirm(app, "Delete deadline")
        XCTAssertTrue(app.staticTexts["Deleted Essay final"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Study"].waitForExistence(timeout: 5))

        // New course, its detail, edit, delete.
        app.navigationBars.buttons["Add"].tap()
        app.buttons["New course"].tap()
        let name = app.textFields["Course name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Linear Algebra")
        field(app, "Code").tap()
        field(app, "Code").typeText("MAT201")
        field(app, "ECTS").tap()
        field(app, "ECTS").typeText("5")
        snap(app, "study-05-new-course")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Added Linear Algebra"].waitForExistence(timeout: 5))
        let course = row(app, "Linear Algebra")
        XCTAssertTrue(course.waitForExistence(timeout: 5))
        course.tap()
        XCTAssertTrue(app.buttons["Add deadline"].waitForExistence(timeout: 5))
        snap(app, "study-06-course-detail")
        app.buttons["Edit"].tap()
        let period = field(app, "Period")
        XCTAssertTrue(period.waitForExistence(timeout: 5))
        period.tap()
        period.typeText("Block 3")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Saved Linear Algebra"].waitForExistence(timeout: 5))
        app.buttons["Delete course"].tap()
        confirm(app, "Delete course")
        XCTAssertTrue(app.staticTexts["Deleted Linear Algebra"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Study"].waitForExistence(timeout: 5))

        // Applications: filter by status, move one along with a swipe, open one, add one.
        app.swipeUp()
        app.swipeUp()
        let applied = app.segmentedControls.buttons["Applied"]
        XCTAssertTrue(applied.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1) // let the scroll settle
        applied.tap()
        let adyen = row(app, "Adyen")
        XCTAssertTrue(adyen.waitForExistence(timeout: 5))
        snap(app, "study-07-applications")
        adyen.swipeRight()
        app.buttons["Move to Interview"].tap()
        XCTAssertTrue(app.staticTexts["Adyen moved to Interview"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons["Interview"].tap()
        XCTAssertTrue(row(app, "Adyen").waitForExistence(timeout: 5))
        XCTAssertTrue(row(app, "ING").exists)
        snap(app, "study-08-interview")

        row(app, "ING").tap()
        XCTAssertTrue(app.staticTexts["Bring the market sizing notes."].waitForExistence(timeout: 5))
        snap(app, "study-09-application-detail")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.navigationBars.buttons["Add"].tap()
        app.buttons["New application"].tap()
        let company = app.textFields["Company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        company.tap()
        company.typeText("Mollie")
        app.textFields["Role"].tap()
        app.textFields["Role"].typeText("Product intern")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Added Mollie"].waitForExistence(timeout: 5))
        XCTAssertTrue(row(app, "Mollie").waitForExistence(timeout: 5))
        snap(app, "study-10-new-application")

        // The filter shows done deadlines too.
        app.swipeDown()
        app.swipeDown()
        app.navigationBars.buttons["Filter"].tap()
        app.buttons["Show done deadlines"].tap()
        XCTAssertTrue(app.buttons["Mark Reading response not done"].waitForExistence(timeout: 5))
        snap(app, "study-11-show-done")
    }

    @MainActor
    private func clear(_ field: XCUIElement) {
        field.tap()
        let text = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: text.count + 2))
    }

    /// A menu picker in a form: its label reads "<title>, <current value>".
    @MainActor
    private func picker(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ",")).firstMatch
    }

    /// A field inside LabeledContent: its label starts with the row's title.
    @MainActor
    private func field(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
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
