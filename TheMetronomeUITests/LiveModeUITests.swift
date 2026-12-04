import XCTest

final class LiveModeUITests: XCTestCase {
    func testSettingsTilesAndBluetoothDisplay() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "--light", "--pedal-ui-test"]
        app.launch()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["pedal-display-status"].exists)
        capture(app, "Home disconnected")
        app.buttons["settings"].tap()
        XCTAssertTrue(app.buttons["settings-pedal"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 0.5)
        capture(app, "Settings physical tiles")
        for identifier in ["practice", "settings-presets", "settings-setlists", "settings-pedal"] {
            app.buttons[identifier].tap()
            XCTAssertTrue(app.buttons["close-panel"].waitForExistence(timeout: 3))
            app.buttons["close-panel"].tap()
        }
        app.buttons["theme-dark"].tap()
        capture(app, "Settings physical tiles dark")
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(en)", "--light", "--pedal-ui-test", "--pedal-fixture-bluetooth"]
        app.launch()
        let status = app.buttons["pedal-display-status"]
        XCTAssertTrue(status.waitForExistence(timeout: 8))
        capture(app, "Home Bluetooth fixture")
        status.tap()
        XCTAssertTrue(app.buttons["pedal-toggle"].waitForExistence(timeout: 3))
        app.buttons["close-panel"].tap()
        app.buttons["transport"].tap()
        status.tap()
        app.buttons["close-panel"].tap()
        XCTAssertEqual(app.buttons["transport"].label, "Stop metronome")
        app.buttons["transport"].tap()
    }
    func testLearningAvailableWithoutConnectionAndBackgroundCancels() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "--light", "--panel=pedal", "--pedal-ui-test"]
        app.launch()
        XCTAssertTrue(app.buttons["pedal-toggle"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["pedal-tab-connect"].exists)
        XCTAssertFalse(app.staticTexts["Assignments saved on this iPhone."].exists)
        for action in ["toggle", "tap", "next", "previous", "faster", "slower"] {
            XCTAssertTrue(app.buttons["pedal-\(action)"].isEnabled)
        }
        let status = app.otherElements["pedal-status-screen"]
        let screenFrame = status.frame
        let keyFrame = app.buttons["pedal-toggle"].frame
        capture(app, "Direct assignment without device")
        app.buttons["pedal-toggle"].tap()
        XCTAssertTrue(status.exists)
        XCTAssertEqual(status.frame, screenFrame)
        XCTAssertEqual(app.buttons["pedal-toggle"].frame.minY, keyFrame.minY, accuracy: 2)
        let pressedFrame = app.buttons["pedal-toggle"].frame
        // The depressed key shifts by 1.6 pt. Accessibility rounds its bounds to screen pixels.
        XCTAssertEqual(pressedFrame.width, keyFrame.width, accuracy: 0.5)
        XCTAssertEqual(pressedFrame.height, keyFrame.height, accuracy: 0.5)
        let hint = app.staticTexts["pedal-hint"]
        XCTAssertTrue(hint.label.contains("Press your pedal"))
        XCTAssertTrue(status.frame.contains(hint.frame))
        XCTAssertEqual(app.buttons["pedal-toggle"].value as? String, "Learning")
        capture(app, "Direct learning")
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertTrue(app.buttons["pedal-toggle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["pedal-toggle"].value as? String, "Learn")
        app.buttons["pedal-toggle"].tap()
        app.buttons["pedal-tap"].tap()
        XCTAssertEqual(app.buttons["pedal-toggle"].value as? String, "Learn")
        XCTAssertEqual(app.buttons["pedal-tap"].value as? String, "Learning")
        app.buttons["pedal-tap"].tap()
        XCTAssertEqual(app.buttons["pedal-tap"].value as? String, "Learn")
    }
    func testSixActionsLearningCancellationAndPlaybackRemainAccessible() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "--light", "--pedal-ui-test", "--pedal-fixture-input"]
        app.launch()
        let transport = app.buttons["transport"]
        XCTAssertTrue(transport.waitForExistence(timeout: 8))
        transport.tap()
        app.buttons["settings"].tap()
        app.buttons["settings-pedal"].tap()
        XCTAssertTrue(app.buttons["pedal-toggle"].waitForExistence(timeout: 5))
        for action in ["next", "previous", "faster", "slower", "toggle", "tap"] {
            XCTAssertTrue(app.buttons["pedal-\(action)"].waitForExistence(timeout: 2))
        }
        let row = app.buttons["pedal-tap"].frame
        for action in ["toggle", "next", "tap"] {
            let key = app.buttons["pedal-\(action)"]
            key.tap()
            XCTAssertEqual(key.value as? String, "Learning")
            XCTAssertEqual(app.buttons["pedal-tap"].frame.minY, row.minY, accuracy: 2)
            key.tap()
            XCTAssertEqual(key.value as? String, "Learn")
        }
        app.buttons["pedal-toggle"].tap()
        app.buttons["pedal-toggle"].tap()
        XCTAssertEqual(app.buttons["pedal-toggle"].value as? String, "Learn")
        app.buttons["close-panel"].tap()
        app.buttons["settings-preparation"].tap()
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Avoid call interruptions"].exists)
        app.swipeDown()
        app.buttons["settings-preparation"].tap()
        XCTAssertFalse(app.staticTexts["Avoid call interruptions"].exists)
        app.buttons["close-settings"].tap()
        XCTAssertEqual(transport.label, "Stop metronome")
        transport.tap()
        app.buttons["settings"].tap(); app.buttons["settings-pedal"].tap()
        app.buttons["pedal-toggle"].tap()
        app.buttons["close-panel"].tap(); app.buttons["settings-pedal"].tap()
        XCTAssertEqual(app.buttons["pedal-toggle"].value as? String, "Learn")
        app.buttons["close-panel"].tap(); app.buttons["close-settings"].tap()
        XCTAssertEqual(transport.label, "Start metronome")
    }
    func testPedalSetupShowsDetectedInputBeforeFirstPress() {
        continueAfterFailure = false
        for (fixture, status) in [("offline", "尚未检测到输入设备"), ("keyboard", "已检测到输入设备"), ("keyboard-bound", "已检测到输入设备"), ("bluetooth", "MIDI 已连接 · Stage pedal")] {
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "--light", "--panel=pedal", "--pedal-ui-test", "--pedal-fixture-" + (fixture == "keyboard-bound" ? "keyboard" : fixture)]
            if fixture == "keyboard-bound" { app.launchArguments.append("--pedal-fixture-bound") }
            app.launch()
            XCTAssertTrue(app.staticTexts[status].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["pedal-toggle"].isEnabled)
            XCTAssertFalse(app.buttons["pedal-profiles"].exists)
            capture(app, "Pedal input " + fixture)
            if fixture == "offline" {
                XCTAssertFalse(app.buttons["pedal-midi"].exists)
                XCTAssertTrue(app.staticTexts["pedal-hint"].exists)
                app.buttons["pedal-help"].tap()
                XCTAssertTrue(app.buttons["pedal-midi"].isHittable)
                app.buttons["pedal-help"].tap()
                XCTAssertFalse(app.buttons["pedal-midi"].exists)
            } else if fixture == "keyboard-bound" {
                XCTAssertEqual(app.staticTexts["pedal-hint"].label, "已有绑定，踩一下踏板试试。")
                XCTAssertEqual(app.buttons["pedal-toggle"].value as? String, "回车键")
            } else if fixture == "keyboard" {
                app.buttons["pedal-toggle"].tap()
                XCTAssertTrue(app.staticTexts["pedal-hint"].label.contains("开始"))
                app.buttons["pedal-toggle"].tap()
            }
            app.terminate()
        }
    }
    func testLocalizedStatesAndRebindCancellationPreserveAssignment() {
        for language in ["zh-Hans", "de", "en"] {
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(\(language))", "--light", "--panel=pedal", "--pedal-ui-test", "--pedal-fixture-bound", "--pedal-fixture-input"]
            app.launch()
            let key = app.buttons["pedal-toggle"]
            XCTAssertTrue(key.waitForExistence(timeout: 8))
            let assigned = key.value as? String
            capture(app, "Cassette bound — \(language)")
            key.tap()
            XCTAssertNotEqual(key.value as? String, assigned)
            capture(app, "Cassette learning — \(language)")
            key.tap(); XCTAssertEqual(key.value as? String, assigned)
            XCTAssertFalse(app.images["checkmark"].exists)
            app.buttons["pedal-help"].tap(); app.swipeUp(); XCTAssertTrue(app.buttons["pedal-midi"].exists)
            capture(app, "Assignments — \(language)")
            app.terminate()
        }
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
}

final class StageFeatureUITests: XCTestCase {
    func testSetlistCreateSongsSelectAndEdit() {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-AppleLanguages", "(en)", "--light", "--stage-ui-test", "--panel=setlists"]
        app.launch()
        XCTAssertTrue(app.buttons["new-setlist"].waitForExistence(timeout: 8)); app.buttons["new-setlist"].tap()
        let name = app.textViews["setlist-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 8)); name.tap(); name.typeText("Friday show")
        app.textViews["setlist-name"].typeText("\n")
        reveal(app.buttons["add-song"], app); app.buttons["add-song"].tap()
        for (song, bpm) in [("Opening", "95"), ("Night drive", "140"), ("Encore", "85")] {
            app.buttons["new-song"].tap()
            let title = app.textFields["song-name"]; reveal(title, app); title.tap(); title.typeText(song)
            reveal(app.buttons["song-tempo"], app); app.buttons["song-tempo"].tap()
            for digit in bpm { app.buttons["key-\(digit)"].tap() }; app.buttons["panelApply"].tap()
            XCTAssertTrue(app.buttons["save-song"].isEnabled)
            reveal(app.buttons["save-song"], app); app.buttons["save-song"].tap()
        }
        app.buttons["save-setlist"].tap()
        app.swipeDown(); capture(app, "Setlist three songs")
        reveal(app.buttons["song-Opening"], app); app.buttons["song-Opening"].tap()
        app.buttons["performance-play"].tap()
        app.buttons["performance-next"].tap(); app.buttons["performance-next"].tap(); app.buttons["close-performance"].tap()
        XCTAssertTrue(app.buttons["song-Encore"].isSelected)
        app.buttons["edit-setlist"].tap()
        reveal(app.buttons["edit-song-Encore"], app); app.buttons["edit-song-Encore"].tap()
        let revisedName = app.textFields["song-name"]; reveal(revisedName, app); revisedName.tap()
        revisedName.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "Encore revised")
        reveal(app.buttons["song-tempo"], app); app.buttons["song-tempo"].tap()
        app.buttons["key-8"].tap(); app.buttons["key-6"].tap(); app.buttons["panelApply"].tap()
        reveal(app.buttons["save-song"], app); app.buttons["save-song"].tap()
        app.alerts.buttons["confirm-shared-song-save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["edit-song-Encore revised"].exists)
        reveal(app.images["drag-song-Encore revised"], app); app.images["drag-song-Encore revised"].press(forDuration: 0.8, thenDragTo: app.images["drag-song-Night drive"], withVelocity: .slow, thenHoldForDuration: 0.2)
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        XCTAssertLessThan(app.buttons["edit-song-Encore revised"].frame.minY, app.buttons["edit-song-Night drive"].frame.minY)
        app.swipeDown(); app.swipeDown(); capture(app, "Setlist editing")
        app.buttons["save-setlist"].tap(); app.buttons["close-panel"].tap()
        if app.buttons["close-settings"].exists { app.buttons["close-settings"].tap() }
        XCTAssertEqual(app.buttons["transport"].label, "Stop metronome"); app.buttons["transport"].tap()
        app.terminate(); app.launchArguments = ["-AppleLanguages", "(en)", "--light", "--panel=setlists"]; app.launch()
        if app.buttons["setlist-Friday show"].exists { app.buttons["setlist-Friday show"].tap() }; XCTAssertTrue(app.buttons["song-Encore revised"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["song-Encore revised"].isSelected)
        capture(app, "Setlist saved and reopened")
        app.terminate(); app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "--light", "--panel=setlists"]; app.launch()
        if app.buttons["setlist-Friday show"].exists { app.buttons["setlist-Friday show"].tap() }; XCTAssertTrue(app.buttons["song-Encore revised"].waitForExistence(timeout: 8)); capture(app, "Setlist Chinese")
        app.terminate(); app.launchArguments = ["-AppleLanguages", "(en)", "--light", "--panel=setlists"]; app.launch()
        if app.buttons["setlist-Friday show"].exists { app.buttons["setlist-Friday show"].tap() }; XCTAssertTrue(app.buttons["edit-setlist"].waitForExistence(timeout: 8)); app.buttons["edit-setlist"].tap()
        reveal(app.buttons["remove-song-Encore revised"], app); app.buttons["remove-song-Encore revised"].tap()
        XCTAssertFalse(app.buttons["edit-song-Encore revised"].exists)
        reveal(app.buttons["add-song"], app); app.buttons["add-song"].tap()
        app.buttons["new-song"].tap(); XCTAssertTrue(app.textFields["song-name"].exists)
    }
    func testAdvancedDivisionKeepsLiveSelectionAndReopens() {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-AppleLanguages", "(en)", "--light", "--stage-ui-test"]
        app.launch(); XCTAssertTrue(app.buttons["transport"].waitForExistence(timeout: 8)); app.buttons["transport"].tap()
        app.buttons["home-division"].tap(); app.buttons["division-patterns"].tap(); app.buttons["pattern-family-3"].tap()
        app.buttons["pattern-3-5"].tap(); XCTAssertTrue(app.buttons["pattern-3-5"].isSelected)
        app.buttons["pattern-3-6"].tap(); XCTAssertTrue(app.buttons["pattern-3-6"].isSelected)
        capture(app, "Rhythm patterns")
        app.buttons["close-panel"].tap(); XCTAssertEqual(app.buttons["transport"].label, "Stop metronome")
        app.buttons["home-division"].tap(); XCTAssertTrue(app.buttons["pattern-3-6"].isSelected)
        app.buttons["close-panel"].tap(); app.buttons["transport"].tap()
    }
    func testStageClickAuditionsAndKeepsSelection() {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-AppleLanguages", "(en)", "--light", "--stage-ui-test", "--panel=sounds"]
        app.launch()
        let stage = app.buttons["classic-sound-16"]
        reveal(stage, app); stage.tap(); XCTAssertTrue(stage.isSelected)
        app.buttons["classic-sound-1"].tap(); XCTAssertFalse(stage.isSelected)
        stage.tap(); XCTAssertTrue(stage.isSelected); capture(app, "Stage click sound")
        app.buttons["close-panel"].tap(); app.buttons["transport"].tap()
        app.buttons["settings"].tap(); app.buttons["all-sounds"].tap()
        reveal(stage, app); XCTAssertTrue(stage.isSelected)
        app.buttons["classic-sound-1"].tap(); stage.tap()
        app.buttons["close-panel"].tap(); app.buttons["close-settings"].tap()
        XCTAssertEqual(app.buttons["transport"].label, "Stop metronome"); app.buttons["transport"].tap()
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "--dark", "--stage-ui-test", "--panel=sounds"]
        app.launch(); reveal(stage, app); stage.tap()
        XCTAssertTrue(stage.isSelected); capture(app, "Stage click dark Chinese")
    }
    private func reveal(_ element: XCUIElement, _ app: XCUIApplication) {
        for _ in 0..<8 { if element.isHittable { return }; app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
}

final class OrganizationUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    func testStandalonePracticeImportAndEditingDoNotChangePlayback() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "--light", "--organization-ui-test"]
        app.launch(); XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 8))
        app.buttons["settings"].tap(); app.buttons["practice"].tap()
        app.buttons["practice-ramp"].tap(); app.buttons["RAMP-on"].tap(); app.buttons["close-panel"].tap()
        app.buttons["practice-gap"].tap(); app.buttons["SOUND / SILENCE-on"].tap(); app.buttons["close-panel"].tap()
        app.buttons["close-panel"].tap(); app.buttons["settings-presets"].tap()
        XCTAssertFalse(app.buttons["choose-setlist"].exists)
        app.textFields["preset-name"].tap(); app.textFields["preset-name"].typeText("Warm hands")
        app.buttons["save-preset"].tap()
        XCTAssertTrue(app.buttons["load-preset-Warm hands"].waitForExistence(timeout: 3))
        capture(app, "Standalone practice saved")
        app.buttons["close-panel"].tap()
        app.buttons["settings-setlists"].tap()
        app.buttons["new-setlist"].tap(); app.textViews["setlist-name"].tap(); app.textViews["setlist-name"].typeText("Friday show")
        app.textViews["setlist-name"].typeText("\n"); app.buttons["add-song"].tap()
        app.buttons["new-song"].tap()
        app.textFields["song-name"].tap(); app.textFields["song-name"].typeText("Warm hands\n")
        app.buttons["save-song"].tap(); app.buttons["save-setlist"].tap()
        XCTAssertTrue(app.buttons["song-Warm hands"].exists)
        capture(app, "Setlist with practice copy")
        app.buttons["song-Warm hands"].tap(); app.buttons["close-performance"].tap(); app.buttons["close-panel"].tap()
        app.buttons["close-settings"].tap()
        XCTAssertEqual(app.buttons["transport"].label, "Start metronome")
        app.buttons["transport"].tap(); app.buttons["settings"].tap(); app.buttons["settings-setlists"].tap(); app.buttons["setlist-Friday show"].tap()
        app.buttons["edit-setlist"].tap(); app.buttons["edit-song-Warm hands"].tap()
        XCTAssertTrue(app.textFields["song-name"].exists)
        XCTAssertTrue(app.buttons["cancel-song"].exists) // Editing must not load the song or lose the list draft.
        reveal(app.buttons["save-song"], app); app.buttons["save-song"].tap()
        app.buttons["save-setlist"].tap(); app.buttons["close-panel"].tap()
        app.buttons["close-settings"].tap(); XCTAssertEqual(app.buttons["transport"].label, "Stop metronome")
        app.buttons["transport"].tap(); app.buttons["settings"].tap(); app.buttons["settings-presets"].tap()
        XCTAssertTrue(app.buttons["load-preset-Warm hands"].exists)
        app.buttons["load-preset-Warm hands"].tap(); app.buttons["close-settings"].tap()
        app.terminate(); app.launchArguments = ["-AppleLanguages", "(en)", "--light", "--panel=presets"]; app.launch()
        XCTAssertTrue(app.buttons["load-preset-Warm hands"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["load-preset-Warm hands"].isSelected)
        capture(app, "Standalone preset restored")
    }
    func testSettingsLanguagesThemesAndNavigation() {
        for language in ["en", "zh-Hans", "de", "fr", "ja", "ko", "es", "pt-BR", "zh-Hant"] {
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(\(language))", "--settings", "--light", "--reference"]
            app.launch(); XCTAssertTrue(app.buttons["practice"].waitForExistence(timeout: 8))
            capture(app, "Organized settings \(language)")
            for id in ["settings-presets", "settings-setlists", "settings-pedal"] {
                reveal(app.buttons[id], app); app.buttons[id].tap()
                XCTAssertTrue(app.buttons["close-panel"].waitForExistence(timeout: 3)); app.buttons["close-panel"].tap()
            }
            if ["en", "zh-Hans", "de"].contains(language) {
                reveal(app.buttons["settings-preparation"], app); app.buttons["settings-preparation"].tap()
                app.swipeUp(); capture(app, "Performance preparation \(language)")
                app.swipeDown(); reveal(app.buttons["settings-preparation"], app); app.buttons["settings-preparation"].tap()
                XCTAssertFalse(app.otherElements["performance-preparation-notes"].exists)
                reveal(app.buttons["theme-dark"], app); app.buttons["theme-dark"].tap()
                app.swipeDown(); capture(app, "Organized settings dark \(language)")
            }
            app.terminate()
        }
    }
    func testPortuguesePracticeNavigationFits() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pt-BR)", "--settings", "--light", "--reference"]
        app.launch()
        XCTAssertTrue(app.buttons["settings-presets"].waitForExistence(timeout: 8))
        capture(app, "Portuguese practice labels")
        app.buttons["settings-presets"].tap()
        XCTAssertTrue(app.buttons["close-panel"].waitForExistence(timeout: 3))
        app.buttons["close-panel"].tap()
        XCTAssertTrue(app.buttons["settings-presets"].isHittable)
    }
    func testCompactAndLargeTextControls() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(fr)", "--light", "--settings", "--organization-ui-test"]
        app.launch(); XCTAssertTrue(app.buttons["all-sounds"].waitForExistence(timeout: 8))
        capture(app, "Compact settings French")
        for id in ["all-sounds", "settings-count-in", "settings-pedal"] {
            reveal(app.buttons[id], app)
            XCTAssertGreaterThanOrEqual(app.buttons[id].frame.height, 44)
        }
        reveal(app.buttons["settings-pedal"], app); app.buttons["settings-pedal"].tap()
        XCTAssertTrue(app.buttons["pedal-toggle"].waitForExistence(timeout: 3))
        app.buttons["pedal-toggle"].tap(); app.buttons["pedal-toggle"].tap()
        capture(app, "Compact pedal French")
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(en)", "--light", "--panel=division", "--organization-ui-test"]
        app.launch(); XCTAssertTrue(app.buttons["division-count-8"].waitForExistence(timeout: 8))
        for i in 1...8 { XCTAssertGreaterThanOrEqual(app.buttons["division-count-\(i)"].frame.width, 44) }
        capture(app, "Compact eight divisions")
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(de)", "--light", "--panel=pedal", "--pedal-ui-test", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch(); XCTAssertTrue(app.buttons["pedal-toggle"].waitForExistence(timeout: 8))
        app.buttons["pedal-toggle"].tap(); capture(app, "Accessible pedal German")
        app.buttons["pedal-toggle"].tap()
        reveal(app.buttons["pedal-tap"], app); app.buttons["pedal-tap"].tap()
        XCTAssertEqual(app.buttons["pedal-toggle"].value as? String, "Zuweisen")
        app.buttons["close-panel"].tap()
    }
    private func reveal(_ element: XCUIElement, _ app: XCUIApplication) {
        let surface = app.scrollViews["settings-scroll"].exists ? app.scrollViews["settings-scroll"] : app.scrollViews.firstMatch
        for _ in 0..<12 {
            if element.isHittable { return }
            if element.exists && element.frame.maxY <= surface.frame.minY { surface.swipeDown() }
            else { surface.swipeUp() }
        }
        XCTAssertTrue(element.isHittable, "Could not reveal \(element.identifier)")
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
}
