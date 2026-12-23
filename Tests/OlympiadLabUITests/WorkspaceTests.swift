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

    func testStudentCanReopenAProfileCreatedWithoutPassphrase() {
        let app = XCUIApplication()
        app.launchEnvironment["OLYMPIAD_UI_TEST_SESSION"] = UUID().uuidString
        app.launch()

        let create = app.buttons["Create student profile"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.click()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeText("One click student")
        app.buttons["Continue"].click()

        let dashboard = app.staticTexts["Ask a parent to choose your grade."]
        XCTAssertTrue(dashboard.waitForExistence(timeout: 8))
        app.buttons["Lock"].click()
        let profile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "One click student, profile ")).firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 6))
        profile.click()

        XCTAssertTrue(dashboard.waitForExistence(timeout: 8))
        XCTAssertFalse(app.secureTextFields.firstMatch.exists)
        XCTAssertFalse(app.buttons["Restore Backup"].exists)
    }

    func testBundledContestLibraryShowsMathAndComputing() throws {
        let app = XCUIApplication()
        app.launchEnvironment["OLYMPIAD_UI_TEST_SESSION"] = UUID().uuidString
        app.launch()
        let create = app.buttons["Create student profile"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.click()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeText("Library student")
        app.buttons["Continue"].click()
        XCTAssertTrue(app.staticTexts["Ask a parent to choose your grade."].waitForExistence(timeout: 8))

        let library = app.buttons["Contest Library"]
        try XCTSkipUnless(library.exists, "Run against a build with the local contest archive embedded.")
        library.click()
        let beaver = app.buttons["contest-cemc-bcc-grade-5-6-2026"]
        XCTAssertTrue(beaver.waitForExistence(timeout: 8))
        beaver.click()
        XCTAssertTrue(app.staticTexts["12 questions · Automatically scored"].waitForExistence(timeout: 8))
        app.buttons["start-bundled-contest"].click()
        let verifiedChoice = app.buttons["contest-answer-B"]
        XCTAssertTrue(verifiedChoice.waitForExistence(timeout: 8))
        let navigation = app.buttons["contest-next-question"]
        XCTAssertTrue(navigation.isHittable)
        XCTAssertEqual(navigation.label, "Next Question")
        verifiedChoice.click()
        XCTAssertTrue(app.staticTexts["1 answered"].waitForExistence(timeout: 8))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "Beaver contest navigation"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["Submit Contest"].click()
        app.windows.firstMatch.sheets.firstMatch.buttons["Submit Answers"].click()
        let scored = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "1 of 12 correct")).firstMatch
        XCTAssertTrue(scored.waitForExistence(timeout: 8))
        let filter = app.popUpButtons["contest-subject-filter"]
        XCTAssertTrue(filter.exists)
        filter.click()
        app.menuItems["Mathematics"].click()
        let kangaroo = app.buttons["contest-math-kangaroo-usa-grade-5-6-2025"]
        let contestList = app.scrollViews["contest-list"]
        XCTAssertTrue(contestList.waitForExistence(timeout: 5))
        for _ in 0..<4 where !kangaroo.isHittable {
            contestList.scroll(byDeltaX: 0, deltaY: -450)
        }
        XCTAssertTrue(kangaroo.waitForExistence(timeout: 8))
        XCTAssertFalse(beaver.exists)
        kangaroo.click()
        XCTAssertTrue(app.staticTexts["30 questions · Automatically scored"].waitForExistence(timeout: 8))
        app.buttons["start-bundled-contest"].click()
        let firstStatement = app.staticTexts["contest-question-statement"]
        XCTAssertTrue(firstStatement.waitForExistence(timeout: 8))
        XCTAssertTrue((firstStatement.value as? String)?.contains("complete the pattern") == true)
        XCTAssertEqual(app.staticTexts.matching(identifier: "contest-question-statement").count, 1)
        app.buttons["contest-answer-A"].click()
        let choice = app.buttons["contest-answer-B"]
        XCTAssertTrue(choice.waitForExistence(timeout: 8))
        choice.click()
        XCTAssertTrue(app.staticTexts["1 answered"].waitForExistence(timeout: 8))
        app.buttons["contest-next-question"].click()
        let secondStatement = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "Anna built a wall")).firstMatch
        XCTAssertTrue(secondStatement.waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts.matching(identifier: "contest-question-statement").count, 1)
        let questionPicker = app.popUpButtons["contest-question-picker"]
        for number in [12, 18] {
            questionPicker.click()
            app.menuItems["\(number) of 30"].click()
            let figure = app.buttons["contest-figure-q\(number)-01.png"]
            XCTAssertTrue(figure.waitForExistence(timeout: 8))
            XCTAssertGreaterThan(figure.frame.height, 175)
            XCTAssertLessThanOrEqual(figure.frame.height, 312)
            XCTAssertLessThanOrEqual(figure.frame.width, 482)
            let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
            screenshot.name = "Math Kangaroo question \(number)"
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }
        app.buttons["Submit Contest"].click()
        app.windows.firstMatch.sheets.firstMatch.buttons["Submit Answers"].click()
        let result = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "1 of 30 correct")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["29 unanswered"].exists)
    }

    func testWrittenContestGivesImmediateFeedbackAndLimitsSubmissions() throws {
        let app = XCUIApplication()
        app.launchEnvironment["OLYMPIAD_UI_TEST_SESSION"] = UUID().uuidString
        app.launch()
        let create = app.buttons["Create student profile"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.click()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeText("Written answer student")
        app.buttons["Continue"].click()
        XCTAssertTrue(app.staticTexts["Ask a parent to choose your grade."].waitForExistence(timeout: 8))

        let library = app.buttons["Contest Library"]
        try XCTSkipUnless(library.exists, "Run with the synthetic written-answer contest archive.")
        library.click()
        let contest = app.buttons["contest-synthetic-written-2026"]
        try XCTSkipUnless(contest.waitForExistence(timeout: 3), "Run with the synthetic written-answer contest archive.")
        contest.click()
        app.buttons["start-bundled-contest"].click()
        let field = app.textFields["contest-written-answer"]
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        func submit(_ value: String) {
            field.click()
            field.typeKey("a", modifierFlags: .command)
            field.typeText(value)
            app.buttons["Submit Answer"].click()
        }
        submit("x")
        XCTAssertTrue(app.staticTexts["Enter a number, decimal, or fraction such as 3/4. Your submission was not counted."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["3 submissions left"].exists)
        submit("0")
        XCTAssertTrue(app.staticTexts["Incorrect. Try again."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2 submissions left"].exists)
        submit("1")
        XCTAssertTrue(app.staticTexts["1 submission left"].waitForExistence(timeout: 5))
        submit("0.5")
        XCTAssertTrue(app.staticTexts["Correct. Well done!"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Submit Answer"].exists)
        app.buttons["Submit Contest"].click()
        app.windows.firstMatch.sheets.firstMatch.buttons["Submit Answers"].click()
        let result = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "1 of 2 correct")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 8))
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
