import XCTest

@MainActor final class ArchiveUITests: XCTestCase {
    let app = XCUIApplication()

    private func start(tour: Bool = false, clean: Bool = true, offline: Bool = false) {
        continueAfterFailure = false
        app.launchArguments = ["-uiTesting"] + (clean ? ["-resetTesting"] : [])
            + (tour ? [] : ["-skipTour"]) + (offline ? ["-deskOffline"] : [])
        app.launch()
        XCTAssertTrue(app.buttons[tour ? "Skip tour" : "open.study"].waitForExistence(timeout: 35))
    }

    private func capture(_ name: String) {
        let photo = XCTAttachment(screenshot: app.screenshot())
        photo.name = name
        photo.lifetime = .keepAlways
        add(photo)
    }

    private func button(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@ OR identifier == %@", label, label)).firstMatch
    }

    private func tap(_ name: String) {
        let control = button(name)
        for _ in 0..<(name == "Sources & credits" ? 12 : 5) {
            if (control.exists || control.waitForExistence(timeout: 2)) && control.isHittable { break }
            let start = app.coordinate(withNormalizedOffset: .init(dx: 0.88, dy: 0.77))
            start.press(forDuration: 0.08, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.88, dy: 0.35)))
        }
        XCTAssertTrue(control.exists || control.waitForExistence(timeout: 5), name)
        control.tap()
    }

    func testModelHitAndSectionList() {
        start()
        let model = app.descendants(matching: .any)["plant.model"].firstMatch
        let ready = expectation(for: NSPredicate(format: "value == 'Whole site'"), evaluatedWith: model)
        wait(for: [ready], timeout: 35)
        model.coordinate(withNormalizedOffset: .init(dx: 0.34, dy: 0.55)).tap()
        let picked = expectation(for: NSPredicate(format: "value != nil AND value != 'Whole site'"), evaluatedWith: model)
        wait(for: [picked], timeout: 8)
        let section = model.value as? String
        capture("Picked geometry")
        tap("open.study")
        let sectionMenu = button("Select section")
        XCTAssertTrue(sectionMenu.waitForExistence(timeout: 8))
        XCTAssertEqual(sectionMenu.value as? String, section)
        sectionMenu.tap()
        tap("Bridge")
        XCTAssertTrue(app.staticTexts["Across East Grand Boulevard"].waitForExistence(timeout: 8))
        tap("Reset view")
        XCTAssertEqual(sectionMenu.value as? String, "Whole site")
    }

    private func tab(_ name: String) {
        let tab = app.tabBars.buttons[name].firstMatch
        XCTAssertTrue(tab.exists || tab.waitForExistence(timeout: 8))
        tab.tap()
    }

    private func dismissKeyboardIfPresent() {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.exists else { return }
        tap("editor.dismissKeyboard")
        let hidden = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: keyboard)
        wait(for: [hidden], timeout: 8)
    }

    func testFactoryStudy() {
        start()
        let model = app.descendants(matching: .any)["plant.model"].firstMatch
        XCTAssertTrue(model.waitForExistence(timeout: 20))
        let ready = expectation(for: NSPredicate(format: "value == 'Whole site'"), evaluatedWith: model)
        wait(for: [ready], timeout: 35)
        capture("01 Explore")
        let startPoint = model.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.47))
        startPoint.press(forDuration: 0.15, thenDragTo: model.coordinate(withNormalizedOffset: .init(dx: 0.67, dy: 0.47)),
                         withVelocity: .slow, thenHoldForDuration: 0.4)
        let changed = expectation(for: NSPredicate(format: "value CONTAINS 'angle' AND NOT (value CONTAINS 'angle 25 degrees')"), evaluatedWith: model)
        wait(for: [changed], timeout: 10)
        capture("02 Orbit")
        tap("Reset view")
        XCTAssertEqual(model.value as? String, "Whole site")
        tap("open.study")
        tap("After collapse")
        XCTAssertTrue(app.staticTexts["A gap over the road"].waitForExistence(timeout: 10))
        capture("03 Bridge")
        tap("Before 2019")
        XCTAssertTrue(app.staticTexts["Across East Grand Boulevard"].exists)
        capture("04 Reconstructed")
        tap("Open site plan")
        XCTAssertTrue(app.navigationBars["Site plans"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["plan.zone.5"].isSelected)
        capture("05 Site plans")
        app.navigationBars.buttons.firstMatch.tap()
        tap("Compare satellite images")
        let comparison = app.descendants(matching: .any)["compare.surface"].firstMatch
        XCTAssertTrue(comparison.waitForExistence(timeout: 10))
        XCTAssertTrue(comparison.label.contains("2017"))
        comparison.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).press(forDuration: 0.2,
            thenDragTo: comparison.coordinate(withNormalizedOffset: .init(dx: 0.78, dy: 0.5)))
        XCTAssertNotEqual(comparison.value as? String, "50 percent")
        capture("06 Satellite divide")
        tap("Close")
        app.swipeUp()
        capture("07 Choose dates")
        tap("save.study")
        XCTAssertTrue(app.staticTexts["1958–2024"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["3 events"].exists)
        capture("08 Timeline")
        tap("Timeline actions")
        app.buttons["Pin"].firstMatch.tap()
        tap("Timeline actions")
        tap("Undo edit")
        tap("Timeline actions")
        XCTAssertTrue(button("Pin").exists)
        tap("Redo edit")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["1958–2024"].waitForExistence(timeout: 8))
        app.terminate()
        start(tour: false, clean: false)
        tab("Timelines")
        XCTAssertTrue(button("Packard across the boulevard").waitForExistence(timeout: 10))
        capture("09 Timelines")
        tap("Packard across the boulevard")
        XCTAssertTrue(app.staticTexts["1958–2024"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["3 events"].exists)
        XCTAssertTrue(app.staticTexts["The factory closes"].exists)
    }

    func testTourAndTabs() {
        start(tour: true)
        capture("Tour")
        tap("Save Packard")
        tap("Continue")
        tap("Continue")
        tap("Explore archive")
        tab("Library")
        XCTAssertTrue(button("Packard Automotive Plant").waitForExistence(timeout: 8))
        capture("Library")
        tab("Settings")
        capture("Settings")
        tap("Replay tour")
        tap("Skip tour")
        app.terminate()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        XCTAssertTrue(app.buttons["open.study"].waitForExistence(timeout: 35))
        XCTAssertFalse(app.buttons["Skip tour"].exists)
        tap("Explore by year")
        XCTAssertTrue(app.navigationBars["Explore by year"].waitForExistence(timeout: 8))
        capture("Year")
        tap("Compare two histories")
        XCTAssertTrue(app.navigationBars["Two histories"].waitForExistence(timeout: 8))
        capture("Histories")
    }

    func testOfflineDesk() {
        start(offline: true)
        tab("Settings")
        tap("Archive desk")
        XCTAssertTrue(app.staticTexts["Offline edition"].waitForExistence(timeout: 10))
        tap("Plan route")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES '7[.,]5 km across 3 stops'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Calculated on this device."].exists)
        capture("Offline desk")
    }

    func testFirstSkipAndDossier() {
        start(tour: true)
        tap("Skip tour")
        tap("History")
        XCTAssertTrue(app.buttons["Build timeline"].waitForExistence(timeout: 10))
        capture("Dossier")
        tap("Write note")
        capture("Memo")
        tap("Cancel")
        tap("Back")
        tab("Settings")
        tap("On-device data")
        XCTAssertTrue(app.navigationBars["On-device data"].waitForExistence(timeout: 8))
        capture("Local data")
        tap("Erase personal data")
        app.alerts.buttons["Erase"].tap()
        tab("Library")
        XCTAssertTrue(app.buttons["Explore archive"].waitForExistence(timeout: 8))
    }

    func testGalleryAndNote() {
        start()
        tap("History")
        tap("View all")
        XCTAssertTrue(app.navigationBars["Image archive"].waitForExistence(timeout: 8))
        capture("Gallery")
        tap("Building No. 10 under construction")
        XCTAssertTrue(button("Image details").waitForExistence(timeout: 8))
        capture("Photograph")
        tap("Write note")
        let editor = app.textViews["Note text"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 6))
        editor.tap()
        editor.typeText("Concrete supports are visible beneath the roof.")
        capture("Keyboard and note")
        dismissKeyboardIfPresent()
        app.navigationBars.buttons["Save"].firstMatch.tap()
        tap("Close")
        tab("Library")
        tap("Notes")
        XCTAssertTrue(button("Concrete supports").waitForExistence(timeout: 8))
        capture("Saved notes")
        tab("Explore")
        let gallery = app.navigationBars["Image archive"]
        XCTAssertTrue(gallery.waitForExistence(timeout: 8))
        gallery.buttons.firstMatch.tap()
        tap("Sources & credits")
        XCTAssertTrue(app.navigationBars["Sources & credits"].waitForExistence(timeout: 8))
        capture("Sources")
    }

    func testArchiveTools() {
        start()
        tap("Add site")
        XCTAssertTrue(app.navigationBars["New site"].waitForExistence(timeout: 6))
        capture("New site")
        app.navigationBars.buttons["Cancel"].firstMatch.tap()
        tap("Filter and sort")
        capture("Filters")
        app.navigationBars.buttons["Cancel"].firstMatch.tap()
        tab("Library")
        tap("Add to library")
        tap("New collection")
        XCTAssertTrue(app.navigationBars["New collection"].waitForExistence(timeout: 7))
        capture("Collection")
        app.navigationBars.buttons["Cancel"].firstMatch.tap()
        tab("Settings")
        tap("About Afterlot")
        XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: 8))
        capture("About")
    }

    func testRouteWithAvailableEdition() {
        start()
        tab("Settings")
        tap("Archive desk")
        tap("Plan route")
        let metric = app.staticTexts.matching(NSPredicate(format: "label MATCHES '7[.,]5 km across 3 stops'")).firstMatch
        XCTAssertTrue(metric.waitForExistence(timeout: 10))
        if app.staticTexts["Up to date"].exists {
            XCTAssertTrue(app.staticTexts["Server and device agree on the route and distance."].waitForExistence(timeout: 12))
            capture("Server route")
        } else {
            XCTAssertTrue(app.staticTexts["Offline edition"].exists)
            capture("Local route")
        }
    }

    func testTimelineTransferAndEditing() {
        start()
        tap("open.study")
        app.swipeUp()
        tap("save.study")
        tap("Add event")
        let year = app.textFields["Event year"].firstMatch
        XCTAssertTrue(year.waitForExistence(timeout: 8))
        year.tap()
        year.typeText("2025")
        let title = app.descendants(matching: .any)["input.Event title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        title.tap()
        title.typeText("Footprint review")
        let typed = expectation(for: NSPredicate(format: "value == 'Footprint review'"), evaluatedWith: title)
        wait(for: [typed], timeout: 10)
        capture("Event editor")
        dismissKeyboardIfPresent()
        app.navigationBars.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["4 events"].waitForExistence(timeout: 6))
        tap("Timeline actions")
        tap("Undo edit")
        XCTAssertTrue(app.staticTexts["3 events"].waitForExistence(timeout: 6))
        tab("Settings")
        tap("On-device data")
        tap("Keep a device backup")
        let status = app.staticTexts["transfer.status"]
        let saved = expectation(for: NSPredicate(format: "label CONTAINS 'Saved 1 timeline'"), evaluatedWith: status)
        wait(for: [saved], timeout: 8)
        capture("Backup")
        tab("Timelines")
        tap("Timeline actions")
        tap("Delete timeline")
        app.alerts.buttons["Delete"].tap()
        tab("Settings")
        tap("Import device backup")
        let confirmation = app.buttons["Import"].firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 8))
        confirmation.tap()
        let restored = expectation(for: NSPredicate(format: "label CONTAINS 'Imported 1 timeline'"), evaluatedWith: status)
        wait(for: [restored], timeout: 8)
        tab("Timelines")
        XCTAssertTrue(button("Packard across the boulevard").waitForExistence(timeout: 6))
    }
}
