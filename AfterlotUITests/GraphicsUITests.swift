import XCTest

@MainActor final class GraphicsUITests: XCTestCase {
    private func open(_ route: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-resetTesting", "-skipTour", route, "packard"]
        app.launch()
        return app
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testRevealModesAndLayerChange() {
        let app = open("-studyComparison")
        let surface = app.descendants(matching: .any)["compare.surface"]
        XCTAssertTrue(surface.waitForExistence(timeout: 12))
        XCTAssertEqual(surface.value as? String, "50 percent")
        let frame = surface.frame
        let from = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let to = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))
        from.press(forDuration: 0.15, thenDragTo: to)
        XCTAssertNotEqual(surface.value as? String, "50 percent")
        capture("Divider")
        app.buttons["Lens"].tap()
        surface.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.6)).tap()
        XCTAssertTrue((surface.value as? String)?.contains("down 60 percent") == true, surface.debugDescription)
        capture("Lens")
        app.buttons["Blend"].tap()
        XCTAssertTrue(app.sliders["Blend images"].exists)
        XCTAssertEqual(surface.frame.height, frame.height, accuracy: 1)
        XCTAssertEqual(surface.frame.minY, frame.minY, accuracy: 1)
        capture("Blend")
        app.buttons["Aerial"].tap()
        let changedLayer = expectation(for: NSPredicate(format: "label CONTAINS '2012'"), evaluatedWith: surface)
        wait(for: [changedLayer], timeout: 5)
        XCTAssertEqual(surface.value as? String, "50 percent")
        app.buttons["Divider"].tap()
        XCTAssertEqual(surface.frame.height, frame.height, accuracy: 1)
        capture("Aerial")
        app.buttons["Satellite"].tap()
        XCTAssertTrue(surface.label.contains("2017"))
        capture("Satellite")
    }

    func testMeasureZoneAndRetainAcrossLayers() {
        let app = open("-studyPlans")
        let bay = app.buttons["plan.zone.2"]
        XCTAssertTrue(bay.waitForExistence(timeout: 12))
        bay.tap()
        XCTAssertTrue(bay.isSelected)
        capture("Plan")
        app.buttons["Measure"].tap()
        let summary = app.staticTexts["plan.summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 4))
        let initial = summary.label
        XCTAssertTrue(initial.contains("m²"))
        app.buttons["Aerial view, 2012"].tap()
        XCTAssertTrue(bay.isSelected)
        XCTAssertEqual(summary.label, initial)
        capture("Measured aerial")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.71))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.41))
        start.press(forDuration: 0.1, thenDragTo: end)
        app.buttons["Next zone"].tap()
        XCTAssertTrue(app.staticTexts["North end"].waitForExistence(timeout: 5))
        XCTAssertNotEqual(summary.label, initial)
        capture("Next measurement")
        app.buttons["History"].tap()
        XCTAssertFalse(summary.exists)
        XCTAssertTrue(app.staticTexts["North end"].exists)
    }
}
