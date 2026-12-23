import XCTest

@MainActor
final class ContestLayoutTests: XCTestCase {
    func testBiologyChoicesFitAtSelectedSize() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["OLYMPIAD_UI_TEST_SESSION"] = UUID().uuidString
        app.launch()
        let create = app.buttons["Create student profile"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.click()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeText("Layout student")
        app.buttons["Continue"].click()
        let library = app.buttons["Contest Library"]
        try XCTSkipUnless(library.waitForExistence(timeout: 8), "Needs the bundled contest archive")
        library.click()
        app.popUpButtons["contest-subject-filter"].click()
        try XCTSkipUnless(app.menuItems["Biology"].exists, "Needs the Biology archive")
        app.menuItems["Biology"].click()
        app.buttons["contest-science-grade-5-biology-001-2026"].click()
        app.buttons["start-bundled-contest"].click()
        let first = app.buttons["contest-answer-A"]
        let second = app.buttons["contest-answer-B"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(second.frame.minY, first.frame.maxY)
        app.popUpButtons["contest-question-picker"].click()
        app.menuItems["3 of 25"].click()
        XCTAssertEqual(first.frame.minY, second.frame.minY, accuracy: 1)
        XCTAssertLessThan(first.frame.height, 65)
        app.descendants(matching: .any)["Text size"].firstMatch.click()
        app.menuItems["200%"].click()
        XCTAssertGreaterThan(second.frame.minY, first.frame.maxY)
        XCTAssertLessThan(first.frame.height, 100)
    }
}
