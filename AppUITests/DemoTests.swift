import XCTest

/// A morning with the made-up weights and the drawn scale, and the pictures of it.
final class DemoTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchEnvironment = ["DEMO": "1"]
        app.launchArguments = ["-phone", "258", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }
    private func shoot(_ name: String, after: UInt32 = 900_000) {
        usleep(after)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    private var chart: XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Weight chart'")).firstMatch }
    private func row(_ day: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", day)).firstMatch }

    /// Opens on the camera, reads 72.4, takes the phone off, saves, and moves on by itself.
    func testMorning() {
        XCTAssert(app.buttons["Undo"].waitForExistence(timeout: 30))
        shoot("1-weighed", after: 300_000)
        XCTAssert(app.staticTexts["72.1 kg"].exists, app.debugDescription)
        XCTAssert(app.buttons["Settings"].waitForExistence(timeout: 10))
        XCTAssert(app.staticTexts["Today"].exists)
        shoot("2-main")
        chart.swipeRight(); shoot("3-swiped", after: 2_000_000)
        for (n, name) in [("3", "3 months"), ("6", "6 months"), ("12", "12 months")] { app.buttons[name].tap(); shoot("4-\(n)-months") }
        app.buttons["1 month"].tap()
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); shoot("5-picked")
        app.buttons["Settings"].tap(); shoot("6-settings")
    }

    func testUndoAndSkip() {
        XCTAssert(app.buttons["Undo"].waitForExistence(timeout: 30))
        app.buttons["Undo"].tap()
        XCTAssert(app.buttons["Undo"].waitForNonExistence(timeout: 5))
        app.buttons["Skip"].tap()
        XCTAssert(app.buttons["Weigh yourself"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Today"].exists)
    }

    func testTypeCorrectDelete() {
        app.buttons["Type the weight"].tap()
        let field = app.textFields["Weight"]
        XCTAssert(field.waitForExistence(timeout: 5))
        field.typeText("72.6"); shoot("7-typed")
        app.buttons["Save"].tap()
        // Nothing comes off a typed weight.
        XCTAssert(app.staticTexts["72.6 kg"].waitForExistence(timeout: 5))
        let today = row("Friday, January 30")
        app.swipeUp(); XCTAssert(today.waitForExistence(timeout: 5)); shoot("8-table")
        today.tap()
        XCTAssert(field.waitForExistence(timeout: 5))
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5) + "72.2")
        app.buttons["Save"].tap()
        XCTAssert(field.waitForNonExistence(timeout: 5))
        XCTAssert((today.value as? String)?.hasPrefix("72.2 kg") == true, "\(today.value ?? "")")
        today.tap()
        sleep(1)      // the sheet is still moving
        app.buttons["Delete this weight"].tap()
        XCTAssert(today.waitForNonExistence(timeout: 5))
    }
}
