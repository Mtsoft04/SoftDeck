import XCTest

final class AgentMenuTests: XCTestCase {
    @MainActor
    func testStatusMenuOpensSettingsAndPersistsDisplayName() {
        let app = freshApp()
        app.launch()
        openMenu(app)
        XCTAssertTrue(app.menuItems["SoftDeck Agent"].exists)
        XCTAssertTrue(app.menuItems["Agent status: Running"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.menuItems["Connected devices: 0"].exists)
        XCTAssertTrue(app.menuItems["Quit"].exists)
        app.menuItems["Open Settings"].click()

        let settings = app.windows.firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        let name = settings.textFields["agent-display-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.click()
        name.typeKey("a", modifierFlags: .command)
        name.typeText("SoftDeck Workshop")
        settings.buttons["agent-save-settings"].click()
        XCTAssertEqual(name.value as? String, "SoftDeck Workshop")
        app.terminate()
        app.launch()
        openMenu(app)
        app.menuItems["Open Settings"].click()
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, "SoftDeck Workshop")
    }

    @MainActor
    func testDashboardRoutesAndLifecycle() {
        let app = freshApp()
        app.launch()
        openMenu(app)
        app.menuItems["Open Dashboard"].click()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        let stop = window.buttons["Stop Agent"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        stop.click()
        XCTAssertTrue(window.staticTexts["Stopped"].waitForExistence(timeout: 10))
        window.buttons["Start Agent"].click()
        XCTAssertTrue(window.staticTexts["Running"].waitForExistence(timeout: 10))
        capture(window, named: "overview")
        route("desktopcomputer", in: window)
        XCTAssertTrue(window.staticTexts["No known devices"].waitForExistence(timeout: 10))
        XCTAssertTrue(window.buttons["enable-pairing"].exists)
        XCTAssertTrue(window.buttons["control-start"].exists)
        let sessions = window.descendants(matching: .any).matching(identifier: "control-sessions").firstMatch
        XCTAssertTrue(sessions.exists)
        capture(window, named: "control-sessions")
        route("lock.shield", in: window)
        XCTAssertTrue(window.staticTexts["Screen Recording"].waitForExistence(timeout: 10))
        capture(window, named: "permissions")
        route("bolt", in: window)
        XCTAssertTrue(window.staticTexts["Application discovery"].waitForExistence(timeout: 10))
        let filter = window.popUpButtons["agent-capability-filter"]
        XCTAssertTrue(filter.exists)
        filter.click()
        app.menuItems["Available"].click()
        XCTAssertFalse(window.staticTexts["Screen capture"].exists)
        route("app", in: window)
        let search = window.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.click()
        search.typeText("Calculator")
        XCTAssertTrue(window.staticTexts["Calculator"].waitForExistence(timeout: 10))
        let resume = window.buttons["Resume local execution"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.click()
        let emergencyStop = window.buttons["agent-action-stop"]
        XCTAssertTrue(emergencyStop.waitForExistence(timeout: 10))
        capture(window, named: "local-execution")
        emergencyStop.click()
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        route("stethoscope", in: window)
        checkDiagnosticPreview(in: window)
        route("list.bullet.rectangle", in: window)
        XCTAssertTrue(window.buttons["Clear app logs"].waitForExistence(timeout: 10))
    }

    @MainActor
    private func checkDiagnosticPreview(in window: XCUIElement) {
        let preview = window.buttons["Preview diagnostic report"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertFalse(window.buttons["Copy diagnostic report"].exists)
        preview.click()
        let sheet = window.sheets.firstMatch
        XCTAssertTrue(sheet.buttons["Copy diagnostic report"].waitForExistence(timeout: 10))
        sheet.buttons["Done"].click()
    }

    @MainActor
    func testStudioOpensCloudBackupWithoutAccount() {
        let app = freshApp()
        app.launch()
        openMenu(app)
        openStudio(app)
        let window = app.windows["SoftDeck Studio"]
        let actions = window.descendants(matching: .any).matching(identifier: "studio-actions").firstMatch
        XCTAssertTrue(actions.waitForExistence(timeout: 10))
        actions.click()
        let cloud = app.menuItems["Cloud & Backup"].firstMatch
        XCTAssertTrue(cloud.waitForExistence(timeout: 10))
        cloud.click()
        let workspace = window.textFields["cloud-workspace"].firstMatch
        XCTAssertTrue(workspace.waitForExistence(timeout: 10))
        XCTAssertTrue(window.buttons["cloud-open-backup"].exists)
        capture(window, named: "studio-cloud-backup")
    }

    @MainActor
    func testStudioDesignsAndAutosavesDeckWithoutStoppingAgent() {
        let app = freshApp()
        app.launch()
        openMenu(app)
        openStudio(app)
        let window = app.windows["SoftDeck Studio"]
        XCTAssertTrue(window.waitForExistence(timeout: 12))
        window.buttons["studio-empty-new-profile"].click()
        createStudioItem(named: "QA Workspace", in: window)
        window.buttons["studio-overview-new-deck"].click()
        createStudioItem(named: "QA Deck", in: window)
        let cell = window.buttons["studio-cell-0-0"]
        XCTAssertTrue(cell.waitForExistence(timeout: 10))
        cell.click()
        let field = window.textFields["studio-tile-title"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.click()
        field.typeText("QA Button")
        window.buttons["studio-tile-apply"].click()
        let status = window.staticTexts["studio-save-status"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        let saved = NSPredicate(format: "value == %@", "Saved")
        let persisted = XCTNSPredicateExpectation(predicate: saved, object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [persisted], timeout: 10), .completed)
        capture(window, named: "studio-deck")
        window.buttons["studio-preview"].click()
        let preview = window.descendants(matching: .any).matching(identifier: "studio-device-preview").firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        capture(window, named: "studio-device-preview")
        window.buttons[XCUIIdentifierCloseWindow].click()
        openMenu(app)
        XCTAssertTrue(app.menuItems["Agent status: Running"].exists)
        app.terminate()
        app.launch()
        openMenu(app)
        openStudio(app)
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        let writtenDeck = window.descendants(matching: .any).matching(identifier: "studio-deck-QA Deck").firstMatch
        XCTAssertTrue(writtenDeck.waitForExistence(timeout: 10))
        writtenDeck.click()
        XCTAssertTrue(window.buttons["studio-cell-0-0"].waitForExistence(timeout: 10))
        XCTAssertTrue(window.buttons["studio-cell-0-0"].label.contains("QA Button"))
        window.buttons[XCUIIdentifierCloseWindow].click()
    }

    @MainActor
    private func openStudio(_ app: XCUIApplication) {
        let buttons = app.menuItems.matching(identifier: "Open Studio")
        let item = buttons.allElementsBoundByIndex.first { $0.isHittable } ?? buttons.firstMatch
        item.click()
    }

    @MainActor
    private func createStudioItem(named name: String, in window: XCUIElement) {
        let field = window.textFields["studio-name"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.click()
        field.typeText(name)
        window.buttons["studio-create"].firstMatch.click()
    }

    @MainActor
    private func route(_ id: String, in window: XCUIElement) {
        let row = window.descendants(matching: .any).matching(identifier: "agent-route-\(id)").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.click()
    }

    @MainActor
    func testVietnamesePermissions() {
        let app = freshApp(language: "vi")
        app.launch()
        openMenu(app)
        app.menuItems["Kiểm tra quyền"].click()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.staticTexts["Ghi màn hình"].waitForExistence(timeout: 10))
        capture(window, named: "permissions-vi")
    }

    @MainActor
    private func capture(_ window: XCUIElement, named name: String) {
        let screenshot = XCTAttachment(screenshot: window.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    private func freshApp(language: String = "en") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["SOFTDECK_AGENT_UI_TEST_STORE"] = UUID().uuidString
        let locale = language == "vi" ? "vi_VN" : "en_US"
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        return app
    }

    @MainActor
    private func openMenu(_ app: XCUIApplication) {
        let statusItem = app.statusItems.firstMatch
        XCTAssertTrue(statusItem.waitForExistence(timeout: 10))
        statusItem.click()
    }
}
