import XCTest

@MainActor final class PreferencesUITests: XCTestCase {
    func testBrowsingPreferencesPersistAcrossLaunches() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let arguments = ["-uiTesting", "-skipTour", "-deskOffline"]
        let labels = ["Grid layout", "Reduce motion", "Play a sound when saving a 3D study"]
        app.launchArguments = arguments + ["-resetTesting"]
        app.launch()
        XCTAssertTrue(app.buttons["Grid view"].waitForExistence(timeout: 35))
        app.tabBars.buttons["Settings"].firstMatch.tap()
        for label in labels {
            let control = app.switches[label].firstMatch
            XCTAssertTrue(control.waitForExistence(timeout: 8), label)
            XCTAssertEqual(control.value as? String, "0", label)
            if !control.isHittable { app.swipeUp() }
            // SwiftUI can expose either the full toggle row or the switch thumb.
            let offset = control.frame.width > 100 ? 0.92 : 0.5
            control.coordinate(withNormalizedOffset: .init(dx: offset, dy: 0.5)).tap()
            let enabled = expectation(for: NSPredicate(format: "value == '1'"), evaluatedWith: control)
            wait(for: [enabled], timeout: 5)
        }

        app.terminate()
        app.launchArguments = arguments
        app.launch()
        // Explore offers the opposite layout, so the grid is now active.
        XCTAssertTrue(app.buttons["List view"].waitForExistence(timeout: 35))
        app.tabBars.buttons["Settings"].firstMatch.tap()
        for label in labels {
            let control = app.switches[label].firstMatch
            XCTAssertTrue(control.waitForExistence(timeout: 8), label)
            XCTAssertEqual(control.value as? String, "1", label)
        }
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Restored browsing preferences"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
