import XCTest

@MainActor
extension SoftDeckUITests {
    @objc func testPluginInstallsDisabledAndRequiresAnExplicitGrant() {
        let app = freshApp()
        app.launch()
        skip(app)
        go("Settings", id: "settings", in: app)
        let settings = element("settings-plugins", app)
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let catalog = element("plugin-catalog-com.softdeck.notes", app)
        XCTAssertTrue(catalog.waitForExistence(timeout: 10))
        catalog.tap()
        let install = element("plugin-confirm-install", app)
        XCTAssertTrue(install.waitForExistence(timeout: 10))
        install.tap()
        let installed = element("plugin-installed-com.softdeck.notes", app)
        XCTAssertTrue(installed.waitForExistence(timeout: 10))
        XCTAssertTrue(installed.label.contains("Disabled"))
        installed.tap()
        let toggle = element("plugin-enabled", app)
        guard turnOn(toggle, in: app), turnOn(element("plugin-grant-display", app), in: app) else {
            XCTFail("Expected both plugin switches to be enabled before saving")
            return
        }
        let save = element("plugin-save-grants", app)
        scrollTo(save, in: app)
        save.tap()
        let run = element("plugin-run-note", app)
        scrollTo(run, in: app)
        guard run.waitForExistence(timeout: 10) else {
            XCTFail("The explicitly granted action was not available")
            return
        }
        run.tap()
        XCTAssertTrue(app.staticTexts["SoftDeck is ready."].waitForExistence(timeout: 10))
        capture("plugin-granted-result")
        app.navigationBars["Plugin Details"].buttons["Done"].tap()
        app.navigationBars["Plugins"].buttons["Done"].tap()
        bindAndActivatePlugin(app)
        go("Settings", id: "settings", in: app)
        settings.tap()
        installed.tap()
        let revoke = element("plugin-revoke-permissions", app)
        scrollTo(revoke, in: app)
        revoke.tap()
        XCTAssertTrue(run.waitForNonExistence(timeout: 10))
    }

    private func bindAndActivatePlugin(_ app: XCUIApplication) {
        go("Deck", id: "deck", in: app)
        element("deck-edit", app).tap()
        element("editor-tile-0-0", app).tap()
        let picker = element("tile-plugin-action", app)
        scrollTo(picker, in: app)
        XCTAssertTrue(picker.isHittable)
        picker.tap()
        app.buttons["Show a note"].tap()
        element("tile-save", app).tap()
        element("editor-save", app).tap()
        let tile = element("deck-tile-0-0", app)
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        tile.tap()
        XCTAssertTrue(element("plugin-deck-result", app).waitForExistence(timeout: 10))
        capture("plugin-deck-result")
    }

    private func turnOn(_ item: XCUIElement, in app: XCUIApplication) -> Bool {
        scrollTo(item, in: app)
        guard item.isHittable else { return false }
        item.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        return item.value as? String == "1"
    }

    private func scrollTo(_ item: XCUIElement, in app: XCUIApplication) {
        for _ in 0 ..< 4 where !item.isHittable {
            app.swipeUp()
        }
    }
}
