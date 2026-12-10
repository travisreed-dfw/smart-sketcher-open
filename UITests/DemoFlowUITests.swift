import XCTest

/// Walks the path App Review will take (docs/APP_REVIEW_NOTES.md): no projector,
/// demo mode, make something, send it. Also runs the system accessibility audit on
/// each main screen (SPEC §3.6).
final class DemoFlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        // Skip the welcome sheet and start from a clean Library.
        app.launchArguments = ["-hasSeenWelcome", "YES", "-AppleLanguages", "(en)"]
        app.launch()
    }

    private func snap(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let directory = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
        }
    }

    /// Lists are lazy: scroll until the row exists and can be tapped.
    private func scroll(to element: XCUIElement, down: Bool = true) {
        for _ in 0..<12 where !(element.exists && element.isHittable) {
            if down { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) }
        }
        XCTAssertTrue(element.exists, "\(element) not found")
    }

    private func audit(_ name: String) {
        do {
            try app.performAccessibilityAudit { issue in
                // Report, don't stop: the test's job is to list every issue.
                print("A11Y-ISSUE [\(name)] \(issue.auditType.rawValue): \(issue.compactDescription) | \(issue.element?.label ?? "-")")
                return true
            }
        } catch {
            print("A11Y-AUDIT-ERROR [\(name)] \(error)")
        }
    }

    func testDemoFlow() {
        XCTAssertTrue(app.tabBars.buttons["Library"].waitForExistence(timeout: 20))
        snap("01-library-empty")
        audit("library-empty")

        app.tabBars.buttons["Projector"].tap()
        snap("02-projector-empty")
        audit("projector-empty")
        app.buttons["Try Without a Projector"].tap()
        XCTAssertTrue(app.staticTexts["Virtual Projector"].waitForExistence(timeout: 10))
        snap("03-projector-demo")
        audit("projector-demo")

        app.tabBars.buttons["Library"].tap()
        app.buttons["New Text"].firstMatch.tap()
        let field = app.textFields["Text to project"].firstMatch.exists
            ? app.textFields["Text to project"].firstMatch : app.textViews["Text to project"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Hello")
        snap("05-text-tool")
        audit("text-tool")
        // The font list: star one, pick one.
        app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Font'")).firstMatch.tap()
        sleep(2)
        snap("05b-font-picker")
        scroll(to: app.buttons["Fredoka"])
        audit("font-picker")
        let star = app.buttons.matching(NSPredicate(format: "label == 'Add to Favourites' AND value == 'Fredoka'")).firstMatch
        star.tap()
        snap("05c-font-favourite")
        app.buttons["Patrick Hand"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Send to Projector"].firstMatch.waitForExistence(timeout: 10))
        snap("05d-text-new-font")
        app.buttons["Send to Projector"].firstMatch.tap()
        sleep(6)
        snap("06-text-sent")

        app.buttons["Close"].tap()
        sleep(1)
        snap("07-library-with-item")
        audit("library-with-item")
        app.navigationBars.buttons["Add"].tap()
        snap("04-add-menu")
        app.buttons["New Drawing"].firstMatch.tap()
        sleep(2)
        snap("11-drawing")
        audit("drawing")
        app.buttons["Close"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Hello'")).firstMatch.tap()
        sleep(2)
        snap("12-item-detail")

        if app.navigationBars.buttons["Library"].exists { app.navigationBars.buttons["Library"].tap() }
        app.tabBars.buttons["Projector"].tap()
        sleep(1)
        snap("08-projector-showing-text")

        app.tabBars.buttons["Settings"].tap()
        snap("09-settings")
        audit("settings")
        app.swipeUp()
        snap("10-settings-lower")
    }
}
