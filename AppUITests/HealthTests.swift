import XCTest

/// The real Apple Health, in the simulator: save, restart, correct, delete.
final class HealthTests: XCTestCase {
    func testHealth() {
        continueAfterFailure = false
        let app = XCUIApplication(), springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let type = app.buttons["Type the weight"], end = Date.now.addingTimeInterval(90)
        func allow() {
            let titles = [(app, "Turn On All"), (app, "Allow"), (springboard, "Allow"), (springboard, "OK")]
            for (a, title) in titles {
                let b = (a == app ? app.descendants(matching: .any) : springboard.alerts.buttons).matching(NSPredicate(format: "label == %@", title)).firstMatch
                // Time for the sheet to go before looking again.
                if b.exists, b.isHittable { b.tap(); sleep(2) }
            }
        }
        let field = app.textFields["Weight"]
        // One question comes after the other: Health, notifications, camera.
        while Date.now < end, !field.exists { allow(); if type.exists, type.isHittable, !springboard.alerts.firstMatch.exists { type.tap(); _ = field.waitForExistence(timeout: 3) } }
        XCTAssert(field.exists, app.debugDescription)
        field.typeText("71.4"); app.buttons["Save"].tap()
        XCTAssert(app.staticTexts["71.4 kg"].waitForExistence(timeout: 10), app.debugDescription)
        // Already weighed: it opens on the main screen.
        app.terminate(); app.launch()
        XCTAssert(app.staticTexts["71.4 kg"].waitForExistence(timeout: 20))
        XCTAssertFalse(type.exists)
        // Weighing again takes the place of the first one.
        app.buttons["Weigh again"].tap(); type.tap()
        XCTAssert(field.waitForExistence(timeout: 5))
        field.typeText("71.9"); app.buttons["Save"].tap()
        XCTAssert(app.staticTexts["71.9 kg"].waitForExistence(timeout: 10))
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "value BEGINSWITH '71.9 kg'")).firstMatch
        row.tap()
        XCTAssert(field.waitForExistence(timeout: 5))
        sleep(1)      // the sheet is still moving
        app.buttons["Delete this weight"].tap()
        // The first one is gone too.
        XCTAssert(app.staticTexts["No weight yet"].waitForExistence(timeout: 10), app.debugDescription)
        app.terminate(); app.launch()
        XCTAssert(type.waitForExistence(timeout: 20))
    }
}
