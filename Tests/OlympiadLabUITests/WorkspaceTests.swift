import XCTest

@MainActor
final class WorkspaceTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testOfflineWorkspaceStartsLocked() {
        let app = XCUIApplication()
        app.launchEnvironment["OLYMPIAD_UI_TEST_SESSION"] = UUID().uuidString
        app.launch()
        XCTAssertTrue(app.staticTexts["Choose a workspace"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Set up parent access"].exists)
        XCTAssertFalse(app.buttons["Import Folder"].exists)
    }

    func testStudentCannotOpenParentWorkspaceWithoutAuthorization() {
        let app = XCUIApplication()
        app.launchEnvironment["OLYMPIAD_UI_TEST_SESSION"] = UUID().uuidString
        app.launch()

        let create = app.buttons["Create student profile"]
        XCTAssertTrue(create.waitForExistence(timeout: 12))
        create.click()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeText("Practice Student")
        let passphrase = app.secureTextFields.firstMatch
        passphrase.click()
        passphrase.typeText("synthetic-student-passphrase")
        app.buttons["Continue"].click()

        XCTAssertTrue(app.staticTexts["Ask a parent to choose your grade."].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Start Official Test"].isEnabled)
        XCTAssertFalse(app.buttons["Import Folder"].exists)
        XCTAssertFalse(app.buttons["Restore Backup"].exists)
        app.buttons["Lock"].click()
        XCTAssertTrue(app.staticTexts["Choose a workspace"].waitForExistence(timeout: 5))
    }

    func testOnlyApprovedSampleCanBeTakenAndChoiceSubmissionIsExplicit() {
        let app = XCUIApplication()
        app.launchEnvironment["OLYMPIAD_UI_TEST_SESSION"] = UUID().uuidString
        app.launch()
        func element(_ identifier: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        }
        func click(_ identifier: String) {
            let control = element(identifier)
            XCTAssertTrue(control.waitForExistence(timeout: 10), "Missing \(identifier)")
            control.click()
        }
        func fill(_ field: XCUIElement, _ value: String) {
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.click()
            field.typeText(value)
        }

        click("Set up parent access")
        fill(app.secureTextFields.firstMatch, "synthetic-parent-passphrase")
        click("Continue")
        click("Done")
        click("Add Student")
        fill(app.textFields["Name"], "End to end student")
        fill(app.secureTextFields.firstMatch, "synthetic-student-password")
        click("Create")
        click("Settings")
        click("student-grade")
        click("Grade 5")
        let count = app.textFields["questions-per-test"]
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        count.click()
        count.typeKey("a", modifierFlags: .command)
        count.typeText("1")
        count.typeKey(.tab, modifierFlags: [])
        click("Save Settings")
        click("Question Bank")
        click("stage-sample")
        click("Short Sample")
        XCTAssertTrue(app.staticTexts["0 tests available for official selection."].waitForExistence(timeout: 8))
        for revision in ["sample-short-01", "sample-short-test"] {
            let review = app.buttons[revision]
            XCTAssertTrue(review.waitForExistence(timeout: 6))
            review.click()
            click("review-attestation")
            click("Approve Revision")
        }
        XCTAssertTrue(app.staticTexts["1 tests available for official selection."].waitForExistence(timeout: 8))

        click("Lock")
        let student = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "End to end student, profile ")).firstMatch
        XCTAssertTrue(student.waitForExistence(timeout: 8))
        student.click()
        fill(app.secureTextFields.firstMatch, "synthetic-student-password")
        click("Continue")
        click("Start Official Test")
        XCTAssertTrue(app.staticTexts["Question 1 of 1"].waitForExistence(timeout: 8))
        app.buttons["27"].click()
        app.buttons["30"].click()
        XCTAssertTrue(app.staticTexts["0 answered"].exists)
        click("Submit Answer")
        XCTAssertTrue(app.staticTexts["1 of 1 correct"].waitForExistence(timeout: 8))
        click("Review Test")
        XCTAssertTrue(app.staticTexts["Solved in the official test"].waitForExistence(timeout: 8))
    }
}
