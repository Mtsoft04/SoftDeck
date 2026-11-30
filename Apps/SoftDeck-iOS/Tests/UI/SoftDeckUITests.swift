import XCTest

final class SoftDeckUITests: XCTestCase {
    @MainActor
    func testOnboardingCompletionAndRelaunch() {
        let app = freshApp()
        app.launch()
        XCTAssertTrue(element("onboarding-title", app).waitForExistence(timeout: 10))
        capture("onboarding")
        for _ in 0 ..< 4 {
            element("onboarding-next", app).tap()
        }
        XCTAssertTrue(element("deck-grid", app).waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        XCTAssertTrue(element("deck-grid", app).waitForExistence(timeout: 10))
        XCTAssertFalse(element("onboarding-title", app).exists)
    }

    @MainActor
    func testCloudBackupOpensWithoutAccount() {
        let app = freshApp()
        app.launch()
        skip(app)
        go("Settings", id: "settings", in: app)
        let cloud = element("settings-cloud", app)
        XCTAssertTrue(cloud.waitForExistence(timeout: 10))
        cloud.tap()
        XCTAssertTrue(element("cloud-workspace", app).waitForExistence(timeout: 10))
        XCTAssertTrue(element("cloud-open-backup", app).exists)
        XCTAssertFalse(app.buttons["Enable Daily Backups"].exists)
        XCTAssertFalse(app.buttons["Turn Off Daily Backups"].exists)
        capture("cloud-backup")
    }

    @MainActor
    func testProfileSwitchAndUnavailableAction() {
        let app = freshApp()
        app.launch()
        skip(app)
        go("Deck", id: "deck", in: app)
        XCTAssertTrue(element("deck-profile-picker", app).waitForExistence(timeout: 10))
        element("deck-profile-picker", app).tap()
        app.buttons["Media"].tap()
        let tile = element("deck-tile-0-0", app)
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        XCTAssertEqual(tile.label, "Play")
        tile.tap()
        XCTAssertTrue(element("deck-offline-notice", app).waitForExistence(timeout: 10))
        go("Devices", id: "devices", in: app)
        XCTAssertTrue(element("devices-empty", app).waitForExistence(timeout: 10))
        XCTAssertTrue(element("control-status", app).exists)
        XCTAssertTrue(app.staticTexts["Control Connection"].exists)
        capture("devices")
        element("devices-add", app).tap()
        XCTAssertTrue(app.navigationBars["Desktop Agent"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testSafeEditFullscreenAndPersistence() {
        let app = freshApp()
        let device = XCUIDevice.shared
        device.orientation = .portrait
        defer { device.orientation = .portrait }
        app.launch()
        skip(app)
        go("Deck", id: "deck", in: app)
        let tile = element("deck-tile-0-0", app)
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        capture("deck")
        element("deck-edit", app).tap()
        let editorTile = element("editor-tile-0-0", app)
        XCTAssertTrue(editorTile.waitForExistence(timeout: 10))
        capture("visual-deck-editor")
        editorTile.tap()
        editAndCheckUndo(app, tile: editorTile)
        element("editor-save", app).tap()
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        XCTAssertEqual(tile.label, "VS Code Updated")

        element("deck-fullscreen", app).tap()
        let exit = element("deck-exit-fullscreen", app)
        XCTAssertTrue(exit.waitForExistence(timeout: 10))
        device.orientation = .landscapeRight
        XCTAssertTrue(exit.waitForExistence(timeout: 10))
        capture("fullscreen-landscape")
        exit.tap()
        device.orientation = .portrait

        app.terminate()
        app.launch()
        go("Deck", id: "deck", in: app)
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        XCTAssertEqual(tile.label, "VS Code Updated")
    }

    @MainActor
    private func editAndCheckUndo(_ app: XCUIApplication, tile editorTile: XCUIElement) {
        let field = app.textFields["tile-title"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        capture("button-inspector")
        field.tap()
        field.typeText(" Updated")
        element("tile-save", app).tap()
        XCTAssertTrue(editorTile.waitForExistence(timeout: 10))
        XCTAssertEqual(editorTile.label, "VS Code Updated")
        element("editor-undo", app).tap()
        XCTAssertEqual(editorTile.label, "VS Code")
        element("editor-redo", app).tap()
        XCTAssertEqual(editorTile.label, "VS Code Updated")
        element("editor-preview", app).tap()
        XCTAssertTrue(app.staticTexts["Preview · Actions inactive"].exists)
        XCTAssertFalse(element("deck-offline-notice", app).exists)
        element("editor-preview", app).tap()
        editorTile.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(" Discard")
        element("tile-cancel", app).tap()
        XCTAssertTrue(editorTile.waitForExistence(timeout: 10))
        XCTAssertEqual(editorTile.label, "VS Code Updated")
    }

    @MainActor
    func testAppearanceAndVietnameseSettings() {
        let app = freshApp(language: "vi")
        app.launch()
        XCTAssertTrue(app.staticTexts["Chào mừng đến với SoftDeck"].waitForExistence(timeout: 10))
        skip(app)
        go("Cài đặt", id: "settings", in: app)
        let picker = element("sd-appearance-picker", app)
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.tap()
        app.buttons["Sáng"].tap()
        XCTAssertTrue(appearanceIsLight(picker))
        capture("settings-vi")
        app.terminate()
        app.launch()
        go("Cài đặt", id: "settings", in: app)
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        XCTAssertTrue(appearanceIsLight(picker))
    }

    @MainActor
    private func appearanceIsLight(_ picker: XCUIElement) -> Bool {
        let expected = NSPredicate { _, _ in
            picker.label.contains("Sáng") || (picker.value as? String)?.contains("Sáng") == true
        }
        let expectation = XCTNSPredicateExpectation(predicate: expected, object: nil)
        return XCTWaiter.wait(for: [expectation], timeout: 5) == .completed
    }

    @MainActor
    func testProfileCreationAndRename() {
        let app = freshApp()
        app.launch()
        skip(app)
        go("Profiles", id: "profiles", in: app)
        element("profile-create", app).tap()
        let name = app.textFields["profile-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("QA Studio")
        element("profile-save", app).tap()
        XCTAssertTrue(app.staticTexts["QA Studio"].waitForExistence(timeout: 10))
        app.staticTexts["QA Studio"].tap()
        element("profile-rename", app).tap()
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText(" 2")
        element("profile-save", app).tap()
        XCTAssertTrue(app.navigationBars["QA Studio 2"].waitForExistence(timeout: 10))
        element("profile-delete", app).tap()
        let confirm = app.buttons["Delete Profile and Decks"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Profile unavailable"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testFolderCreationAndDashboardBreadcrumb() {
        let app = freshApp()
        app.launch()
        skip(app)
        go("Profiles", id: "profiles", in: app)
        let profile = app.staticTexts["Developer"].firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        profile.tap()
        let create = app.buttons["Create Folder"]
        for _ in 0 ..< 4 where !create.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(create.isHittable)
        create.tap()
        let field = app.textFields["folder-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("QA Nested Deck")
        element("folder-save", app).tap()
        XCTAssertTrue(app.buttons["QA Nested Deck"].waitForExistence(timeout: 10))
        go("Deck", id: "deck", in: app)
        app.buttons["Folders"].tap()
        app.buttons["QA Nested Deck"].tap()
        XCTAssertTrue(app.navigationBars["QA Nested Deck"].waitForExistence(timeout: 10))
        XCTAssertTrue(element("folder-breadcrumbs", app).exists)
        capture("folder-breadcrumbs")
        app.buttons["Home"].tap()
        XCTAssertTrue(app.navigationBars["Developer"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testLargeAccessibilityTextAndDebugGallery() {
        let app = freshApp()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXL"]
        app.launch()
        XCTAssertTrue(element("onboarding-title", app).waitForExistence(timeout: 10))
        capture("onboarding-large-text")
        skip(app)
        go("Deck", id: "deck", in: app)
        XCTAssertTrue(element("deck-tile-0-0", app).waitForExistence(timeout: 10))
        go("Settings", id: "settings", in: app)
        let gallery = element("sd-open-gallery", app)
        for _ in 0 ..< 8 where !gallery.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(gallery.isHittable)
        gallery.tap()
        XCTAssertTrue(app.navigationBars["Design System"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testPairingManualFormValidatesBeforeNetworking() {
        let app = freshApp()
        app.launch()
        skip(app)
        go("Devices", id: "devices", in: app)
        element("devices-add", app).tap()
        XCTAssertTrue(element("pairing-discover", app).waitForExistence(timeout: 10))
        XCTAssertTrue(element("pairing-scan", app).exists)
        let manual = element("pairing-manual", app)
        if !manual.isHittable {
            app.swipeUp()
        }
        manual.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertTrue(app.textFields["pairing-host"].waitForExistence(timeout: 10))
        let verify = element("pairing-verify", app)
        if !verify.isHittable {
            app.swipeUp()
        }
        verify.tap()
        XCTAssertTrue(app.alerts["Check Pairing Details"].waitForExistence(timeout: 10))
        capture("pairing-manual-validation")
    }
}

@MainActor
extension SoftDeckUITests {
    @objc func testSecurityCenterReportsIsolatedSecurityState() {
        let app = freshApp()
        app.launch()
        skip(app)
        go("Settings", id: "settings", in: app)
        let link = element("settings-security", app)
        for _ in 0 ..< 3 where !link.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(link.isHittable)
        link.tap()
        XCTAssertTrue(app.navigationBars["Security Center"].waitForExistence(timeout: 10))
        XCTAssertTrue(element("security-trusted-count", app).exists)
        XCTAssertTrue(element("security-control-status", app).exists)
    }

    @objc func testBuildAndDryRunMacro() {
        let app = freshApp()
        app.launch()
        skip(app)
        go("Settings", id: "settings", in: app)
        let macros = element("settings-macros", app)
        XCTAssertTrue(macros.waitForExistence(timeout: 10))
        macros.tap()
        let create = element("macro-create", app)
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()
        let name = app.textFields["macro-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("QA Macro")
        let add = element("macro-add-step", app)
        if !add.isHittable {
            app.swipeUp()
        }
        add.tap()
        let apply = element("macro-step-apply", app)
        XCTAssertTrue(apply.waitForExistence(timeout: 10))
        apply.tap()
        element("macro-save", app).tap()
        XCTAssertTrue(app.staticTexts["QA Macro"].waitForExistence(timeout: 10))
        app.buttons["Manage Macro"].tap()
        app.buttons["Dry Run"].tap()
        assertMacroSucceeded(app)
        capture("macro-dry-run")
        app.navigationBars["Macros"].buttons["Done"].tap()
        assignMacroAndRun(app)
    }
}

@MainActor
extension SoftDeckUITests {
    private func assertMacroSucceeded(_ app: XCUIApplication) {
        let status = element("macro-run-status", app)
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        let matches = NSPredicate { _, _ in
            status.label.contains("Succeeded") || (status.value as? String) == "Succeeded"
        }
        let check = XCTNSPredicateExpectation(predicate: matches, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [check], timeout: 10), .completed)
    }

    private func assignMacroAndRun(_ app: XCUIApplication) {
        go("Deck", id: "deck", in: app)
        element("deck-edit", app).tap()
        element("editor-tile-0-0", app).tap()
        let picker = element("tile-macro", app)
        for _ in 0 ..< 3 where !picker.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(picker.isHittable)
        picker.tap()
        app.buttons["QA Macro"].tap()
        element("tile-save", app).tap()
        element("editor-save", app).tap()
        let tile = element("deck-tile-0-0", app)
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        tile.tap()
        go("Settings", id: "settings", in: app)
        element("settings-macros", app).tap()
        assertMacroSucceeded(app)
        XCTAssertTrue(app.staticTexts["Execution Monitor"].exists)
        capture("macro-deck-run")
    }

    func freshApp(language: String = "en") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["SOFTDECK_UI_TEST_STORE"] = UUID().uuidString
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "vi" ? "vi_VN" : "en_US"]
        return app
    }

    func skip(_ app: XCUIApplication) {
        let skip = element("onboarding-skip", app)
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
    }

    func go(_ title: String, id: String, in app: XCUIApplication) {
        let tab = app.tabBars.buttons[title].firstMatch
        let item = element("shell-tab-\(id)", app)
        if tab.exists {
            tab.tap()
        } else if item.waitForExistence(timeout: 10) {
            item.tap()
        } else {
            app.staticTexts[title].firstMatch.tap()
        }
    }

    func element(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
