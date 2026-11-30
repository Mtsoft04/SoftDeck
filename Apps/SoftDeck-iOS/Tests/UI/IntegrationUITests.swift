import XCTest

@MainActor
extension SoftDeckUITests {
    @objc func testIntegrationDraftReviewsExactDestinationBeforeSending() {
        let app = freshApp()
        app.launch()
        skip(app)
        go("Settings", id: "settings", in: app)
        let settings = element("settings-integrations", app)
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let add = element("integration-add", app)
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        element("integration-create", app).tap()
        let name = app.textFields["integration-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("QA API")
        let url = "https://example.com/status?limit=1"
        let endpoint = element("integration-endpoint", app)
        XCTAssertTrue(endpoint.waitForExistence(timeout: 10))
        endpoint.tap()
        endpoint.typeText(url)
        element("integration-save", app).tap()
        let preview = element("integration-review", app)
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        preview.tap()
        let destination = app.staticTexts[url].firstMatch
        if !destination.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(destination.waitForExistence(timeout: 10))
        XCTAssertTrue(element("integration-confirm", app).exists)
        capture("integration-review")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertFalse(element("integration-confirm", app).exists)
        app.navigationBars["Integrations & AI"].buttons["Done"].tap()
        assignAndReviewIntegration(app, url: url)
    }

    private func assignAndReviewIntegration(_ app: XCUIApplication, url: String) {
        go("Deck", id: "deck", in: app)
        element("deck-edit", app).tap()
        element("editor-tile-0-0", app).tap()
        let picker = element("tile-integration", app)
        for _ in 0 ..< 3 where !picker.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(picker.isHittable)
        picker.tap()
        app.buttons["QA API"].tap()
        element("tile-save", app).tap()
        element("editor-save", app).tap()
        let tile = element("deck-tile-0-0", app)
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        tile.tap()
        XCTAssertTrue(element("integration-confirm", app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts[url].exists)
        capture("deck-integration-review")
        app.navigationBars["Review external request"].buttons["Done"].tap()
    }
}
