import XCTest

/// Cartridges on an iPad, in demo mode: add the pretend cartridge, open a lesson,
/// then leave for another screen from the sidebar. Leaving once locked up the app.
final class CartridgesUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-AppleLanguages", "(en)"]
        app.launch()
    }

    private func snap(_ name: String) {
        guard let directory = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }

    /// A sidebar row on iPad, or a tab on iPhone.
    private func go(_ name: String) {
        let tab = app.tabBars.buttons[name]
        if tab.exists { return tab.tap() }
        let row = app.collectionViews.staticTexts[name].firstMatch
        if !(row.exists && row.isHittable) {
            let toggle = app.buttons["ToggleSidebar"].firstMatch
            if toggle.exists { toggle.tap() }
        }
        XCTAssertTrue(row.waitForExistence(timeout: 10), "No \(name) in the sidebar")
        row.tap()
    }

    func testLeavingALessonForSettings() {
        go("Projector")
        app.buttons["Try Without a Projector"].tap()
        XCTAssertTrue(app.staticTexts["Virtual Projector"].waitForExistence(timeout: 10))

        go("Cartridges")
        // The demo cartridge may already be in the list from an earlier run.
        let add = app.buttons["Add This Cartridge"]
        let known = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Demo'")).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 15) || known.exists)
        if add.exists {
            add.tap()
            let name = app.alerts.textFields.firstMatch
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            name.typeText("Demo")
            app.alerts.buttons["Add"].tap()
        } else {
            known.tap()
        }

        let lesson = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lesson 2'")).firstMatch
        XCTAssertTrue(lesson.waitForExistence(timeout: 15))
        snap("c1-folder")
        lesson.tap()
        XCTAssertTrue(app.staticTexts["Step 1 of 5"].waitForExistence(timeout: 15))
        snap("c2-lesson")
        app.buttons["Next"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Step 2 of 5"].waitForExistence(timeout: 10))

        go("Settings")
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10), "Settings never appeared")
        snap("c3-settings")
        go("Cartridges")
        XCTAssertTrue(app.staticTexts["Your Cartridges"].waitForExistence(timeout: 10))
        snap("c4-back")
    }
}
