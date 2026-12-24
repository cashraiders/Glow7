import XCTest

@MainActor final class ToolsUITests: XCTestCase {
    let app = XCUIApplication()

    private func start() {
        continueAfterFailure = false
        app.launchArguments = ["-uiTesting", "-resetTesting", "-skipTour", "-deskOffline"]
        app.launch()
        let tab = app.tabBars.buttons["Tools"]
        XCTAssertTrue(tab.waitForExistence(timeout: 30))
        if app.state != .runningForeground { app.activate() }
        tab.tap()
        XCTAssertTrue(app.staticTexts["Research tools"].waitForExistence(timeout: 8))
    }

    private func tap(_ name: String) {
        let control = app.buttons[name].firstMatch
        XCTAssertTrue(control.exists || control.waitForExistence(timeout: 8), name)
        if !control.isHittable { app.swipeUp() }
        control.tap()
    }

    private func page(_ name: String) {
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 8), name)
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testAtlasAndComparison() {
        start()
        capture("Research tools")
        tap("Atlas")
        page("Site atlas")
        tap("Route")
        tap("Use all results (9)")
        XCTAssertTrue(app.switches["Return to first stop"].firstMatch.waitForExistence(timeout: 8))
        capture("Atlas route")
        tap("Undo")
        XCTAssertTrue(app.buttons["Choose stops"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        tap("Compare sites")
        page("Compare sites")
        let first = app.buttons["comparison.choose.A"]
        let original = first.label
        tap("Swap sites")
        XCTAssertNotEqual(first.label, original)
        capture("Comparison")
    }

    func testSearchSaveAndOpen() {
        start()
        tap("research.find")
        page("Search everything")
        tap("Events in the 1970s")
        XCTAssertTrue(app.buttons["Open site"].firstMatch.waitForExistence(timeout: 8))
        capture("Search results")
        tap("Search options")
        tap("Save search")
        page("Save search")
        tap("Save")
        tap("Search options")
        tap("Reset search")
        let saved = app.buttons.matching(NSPredicate(format: "label CONTAINS '1970–1979'")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 8))
        saved.tap()
        tap("Open site")
        XCTAssertTrue(app.buttons["Site options"].waitForExistence(timeout: 8))
    }

    func testStatisticsAndStudy() {
        start()
        tap("Archive statistics")
        page("Archive statistics")
        tap("Periods")
        capture("Periods")
        tap("Coverage")
        XCTAssertTrue(app.switches["Show only gaps"].firstMatch.waitForExistence(timeout: 6))
        app.navigationBars.buttons.firstMatch.tap()
        tap("Study cards")
        page("Study cards")
        tap("practice.start")
        page("Card 1 of 10")
        capture("Study question")
        tap("practice.answer")
        tap("practice.next")
        page("Card 2 of 10")
        tap("End")
        tap("Leave")
        page("Study cards")
    }

    func testImageSelection() {
        start()
        tap("Image index")
        page("Image index")
        let summary = app.staticTexts["imageIndex.results"]
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertEqual(summary.label, "71 of 71 images")
        capture("Image index")
        tap("imageIndex.selection")
        tap("Select from results")
        tap("Select all results")
        tap("imageIndex.contact")
        page("Contact sheet")
        capture("Contact sheet")
    }
}
