import XCTest

final class PerformanceUITests: XCTestCase {
    // Capture real screens for the Live Mode launch, using sample songs and saved
    // keyboard bindings. Fixtures illustrate UI states, not hardware certification.
    private func captureLiveLaunchAssets(_ language: String) {
        launch(language)
        func capture(_ name: String) { shot("launch__\(language)__\(name)") }
        capture("04-home")
        tap("settings"); tap("settings-setlists")
        let list = language.hasPrefix("zh") ? "周六演出" : "Saturday"
        tap("setlist-" + list)
        prepareTourSetlist(list)
        capture("03-setlists")
        tap("song-Wish You Were Here"); tap("performance-play")
        capture("01-live")
        tap("performance-play"); tap("close-performance"); tap("close-panel")
        if app.windows.firstMatch.frame.width < 700 {
            tap("all-sounds"); capture("05-sounds"); tap("close-panel")
            tap("practice"); tap("practice-ramp"); tap("RAMP-on"); capture("07-ramp")
            tap("close-panel"); tap("practice-gap"); tap("SOUND / SILENCE-on"); capture("08-silent")
            tap("close-panel"); tap("close-panel"); tap("close-settings")
            tap("home-division"); tap("division-patterns"); tap("pattern-family-3"); capture("06-rhythms"); tap("close-panel")
        }
        app.terminate()
        app.launchArguments = ["--reference", "--light", "--panel=pedal", "--pedal-ui-test", "--pedal-fixture-bound", "--pedal-fixture-keyboard", "-AppleLanguages", "(\(language))"]
        app.launch(); XCTAssertTrue(b("pedal-toggle").waitForExistence(timeout: 8))
        capture("02-pedal"); app.terminate()
    }
    private func prepareTourSetlist(_ original: String) {
        tap("edit-setlist"); tap("rename-setlist")
        let title = app.textViews["setlist-name"]
        title.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: original.count) + "2026 North America Tour\n")
        if app.textViews["setlist-name"].isHittable { app.textViews["setlist-name"].typeText("\n") }
        tap("save-setlist")
        // Illustrative cover-band repertoire, entered through the real editing UI.
        // Tempos are example arrangement settings, not claims about original recordings.
        for (old, name, bpm) in [("Gossip", "Wish You Were Here", "60"), ("男孩别哭", "Creep", "92"), ("夜来香", "Come Together", "84")] {
            tap("song-" + old)
            liveSongTitle.tap()
            let field = app.textFields["song-name"]
            field.tap()
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + name + "\n")
            tap("song-tempo"); enterTempo(bpm)
            saveSharedSong(); tap("close-performance")
        }
        appendTourSongs()
    }
    private func appendTourSongs() {
        tap("edit-setlist"); tap("add-song")
        for (name, bpm) in [("Time", "120"), ("Karma Police", "75"), ("Here Comes the Sun", "129"),
                            ("Comfortably Numb", "63"), ("No Surprises", "76"), ("Let It Be", "72"),
                            ("Another Brick in the Wall", "104"), ("High and Dry", "88"), ("Hey Jude", "74")] {
            tap("new-song")
            let field = app.textFields["song-name"]
            field.tap(); field.typeText(name + "\n")
            tap("song-tempo"); enterTempo(bpm); tap("save-song")
        }
        tap("save-setlist")
    }
    func testFullTourSetlistLaunchAssets() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "-AppleLanguages", "(en)"]
        app.launch(); XCTAssertTrue(b("settings").waitForExistence(timeout: 8))
        openList("2026 North America Tour"); appendTourSongs(); app.terminate()
        for language in ["en", "zh-Hans", "zh-Hant", "ja", "ko", "fr", "de", "es", "pt-BR"] {
            app.launchArguments = ["--reference", "--light", "-AppleLanguages", "(\(language))"]
            app.launch(); XCTAssertTrue(b("settings").waitForExistence(timeout: 8))
            openList("2026 North America Tour")
            shot("launch__\(language)__03-setlists"); app.terminate()
        }
    }
    func testTourSetlistLaunchAssets() {
        launch("en"); openList("Saturday"); prepareTourSetlist("Saturday")
        app.terminate()
        captureSavedTourAssets()
    }
    func testTourSavedCatalogAssets() {
        app = XCUIApplication()
        captureSavedTourAssets()
    }
    private func captureSavedTourAssets() {
        for language in ["en", "zh-Hans", "zh-Hant", "ja", "ko", "fr", "de", "es", "pt-BR"] {
            // Reuse only this simulator's saved sample catalog across localized launches.
            app.launchArguments = ["--reference", "--light", "-AppleLanguages", "(\(language))"]
            app.launch(); XCTAssertTrue(b("settings").waitForExistence(timeout: 8))
            openList("2026 North America Tour")
            shot("launch__\(language)__03-setlists")
            tap("song-Wish You Were Here"); tap("performance-play")
            shot("launch__\(language)__01-live")
            tap("performance-play"); app.terminate()
        }
    }
    func testLiveLaunchAssetsEnglish() { captureLiveLaunchAssets("en") }
    func testLiveLaunchAssetsLocalized() {
        for language in ["zh-Hans", "zh-Hant", "ja", "ko", "fr", "de", "es", "pt-BR"] {
            captureLiveLaunchAssets(language)
        }
    }
    func testLiveLaunchAssetsChineseRecapture() {
        for language in ["zh-Hans", "zh-Hant"] { captureLiveLaunchAssets(language) }
    }
    func testLiveLaunchPedalAssets() {
        for language in ["en", "zh-Hans", "zh-Hant", "ja", "ko", "fr", "de", "es", "pt-BR"] {
            app = XCUIApplication()
            app.launchArguments = ["--reference", "--light", "--panel=pedal", "--pedal-ui-test", "--pedal-fixture-bound", "--pedal-fixture-keyboard", "-AppleLanguages", "(\(language))"]
            app.launch(); XCTAssertTrue(b("pedal-toggle").waitForExistence(timeout: 8))
            shot("launch__\(language)__02-pedal"); app.terminate()
        }
    }
    private var app: XCUIApplication!
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch(_ lang: String = "zh-Hans", dark: Bool = false, manyLists: Bool = false) {
        app = XCUIApplication()
        app.launchArguments = ["--reference", dark ? "--dark" : "--light", "--redesign-ui-test", "-AppleLanguages", "(\(lang))", "-AppleLocale", lang == "zh-Hans" ? "zh_CN" : "en_US"]
        if manyLists { app.launchArguments.append("--many-setlists") }
        app.launch(); XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 5))
    }
    private func b(_ id: String) -> XCUIElement {
        let matches = app.buttons.matching(identifier: id).allElementsBoundByIndex
        return matches.first { $0.isHittable } ?? app.buttons[id].firstMatch
    }
    private var liveSongTitle: XCUIElement { app.descendants(matching: .any)["performance-song"].firstMatch }
    private func tap(_ id: String) {
        if ["song-division", "song-sound"].contains(id), !b(id).exists, b("song-details-setup").exists {
            b("song-details-setup").tap()
        }
        let button = b(id)
        for _ in 0..<7 { if button.exists && button.isHittable { break }; (app.scrollViews.allElementsBoundByIndex.last { $0.isHittable } ?? app.scrollViews.firstMatch).swipeUp() }
        if !button.isHittable { print(app.debugDescription) }
        XCTAssertTrue(button.isHittable, "Missing \(id)"); button.tap()
    }
    private func saveSharedSong() {
        tap("save-song")
        app.alerts.buttons["confirm-shared-song-save"].firstMatch.tap()
    }
    private func shot(_ name: String) { RunLoop.current.run(until: Date().addingTimeInterval(0.4)); let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func settleDrop() { RunLoop.current.run(until: Date().addingTimeInterval(0.6)) }
    private func swipeKeyboardAway() {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.23))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.42)))
    }
    private func enterTempo(_ value: String) {
        for digit in value { tap("key-\(digit)") }
        tap("panelApply")
    }
    private func returnToInstrument() {
        tap("close-performance")
        tap("close-panel")
        if b("close-settings").isHittable { tap("close-settings") }
    }
    private func openList(_ name: String) { tap("settings"); tap("settings-setlists"); tap("setlist-\(name)") }
    func testLongLiveTitlesKeepTheBeatAndControlsVisible() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--nine-song-setlist-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launch()
        tap("live-tab-setlists"); tap("live-all-setlists"); tap("setlist-载歌在谷歌手赛 2026")
        tap("edit-setlist"); tap("rename-setlist")
        app.textViews["setlist-name"].typeText(" — 2027 worldwide tour with our friends, a very long concert title\n")
        tap("save-setlist")
        let longSong = "昨天我给你打了电话但你没有接，提示你看到了但是我并没有收到什么信息"
        revealCatalogRow("song-" + longSong); tap("song-" + longSong)
        shot("83-long-live-titles")
        XCTAssertEqual(liveSongTitle.label, longSong)
        XCTAssertLessThanOrEqual(liveSongTitle.frame.height, 112)
        XCTAssertLessThanOrEqual(b("close-performance").frame.height, 50)
        XCTAssertTrue(b("performance-play").isHittable)
        XCTAssertTrue(b("performance-next").isHittable)
        let ready = app.staticTexts["Ready?"]
        XCTAssertTrue(ready.isHittable)
        XCTAssertLessThan(ready.frame.maxY, b("performance-next").frame.minY)
        tap("performance-play"); tap("performance-next")
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        tap("performance-play"); tap("close-performance")
    }

    func testLocalizedBatchFooterFitsInsideTheScreen() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--long-list-test", "-AppleLanguages", "(de)"]
        app.launch()
        tap("settings"); tap("settings-setlists"); tap("new-setlist")
        app.textViews["setlist-name"].typeText("Tour\n"); tap("add-song")
        for index in 1...5 { tap(String(format: "import-song-Track %02d", index)) }
        shot("83-german-add-footer")
        let screen = app.collectionViews.firstMatch.frame
        XCTAssertGreaterThanOrEqual(b("new-song").frame.minX, screen.minX - 1)
        XCTAssertLessThanOrEqual(b("save-setlist").frame.maxX, screen.maxX + 1)
        XCTAssertGreaterThanOrEqual(b("save-setlist").frame.minX - b("new-song").frame.maxX, 16)
        XCTAssertEqual(b("new-song").frame.height, b("save-setlist").frame.height, accuracy: 1)
    }

    func testLongSongRowsRemainCompactWhenBrowsingAndEditing() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--nine-song-setlist-test", "-AppleLanguages", "(en)"]
        app.launch(); openList("载歌在谷歌手赛 2026")
        let title = "昨天我给你打了电话但你没有接，提示你看到了但是我并没有收到什么信息"
        revealCatalogRow("song-" + title)
        XCTAssertLessThanOrEqual(app.staticTexts[title].firstMatch.frame.height, 44)
        tap("edit-setlist")
        XCTAssertLessThanOrEqual(app.staticTexts[title].firstMatch.frame.height, 44)
        XCTAssertTrue(b("remove-song-" + title).isHittable)
        shot("83-long-song-compact-row")
        tap("cancel-setlist")
        XCTAssertTrue(b("song-" + title).isHittable)
    }

    func testLongSongSwipeStaysInsideTheInsetScreen() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--nine-song-setlist-test", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        tap("settings"); tap("settings-songLibrary")
        let title = "昨天我给你打了电话但你没有接，提示你看到了但是我并没有收到什么信息"
        let row = b("library-open-" + title)
        if !row.isHittable { app.collectionViews.firstMatch.swipeUp() }
        row.swipeLeft()
        XCTAssertTrue(b("swipe-library-edit-" + title).isHittable)
        shot("73-long-title-inset")
        app.collectionViews.firstMatch.swipeUp()
        XCTAssertFalse(b("swipe-library-edit-" + title).exists)
    }

    private func setSwitch(_ id: String, on: Bool) {
        let control = app.switches[id]
        let scroll = app.scrollViews["settings-scroll"]
        for _ in 0..<5 where !control.isHittable { scroll.swipeUp() }
        let expected = on ? "1" : "0"
        if control.value as? String != expected { control.tap() }
        XCTAssertEqual(control.value as? String, expected)
    }

    func testLiveScreenPreferenceIsSavedAndReadyViewStillOpens() {
        launch("en")
        tap("settings")
        setSwitch("live-screen", on: true)
        shot("72-live-screen-settings")
        setSwitch("live-screen", on: false)
        tap("settings-setlists"); tap("setlist-Saturday"); tap("song-Gossip")
        XCTAssertTrue(b("performance-play").exists)
        tap("close-performance"); tap("close-panel")
        XCTAssertEqual(app.switches["live-screen"].value as? String, "0")
        setSwitch("live-screen", on: true)
    }

    func testCoverBandReviewsAirDroppedChartsOnPhone() throws {
        try reviewAirDroppedBandCharts(filePrefix: "")
    }

    func testCoverBandReviewsNewlyRecordedAirDroppedChartsOnPhone() throws {
        try reviewAirDroppedBandCharts(filePrefix: "Band QA - ")
    }

    private func reviewAirDroppedBandCharts(filePrefix: String) throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Requires the three AirDropped rehearsal files on the physical iPhone.")
        #else
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--mode-live", "-AppleLanguages", "(en)"]
        app.launchEnvironment["METRONOME_SILENT_QA"] = "1"
        openWonderwallLibrary()
        for song in ["Wonderwall", "简单爱", "A Day in the Life"] {
            tap("library-import-song")
            let filename = filePrefix + song
            let file = app.cells.matching(NSPredicate(format: "identifier BEGINSWITH %@ OR label BEGINSWITH %@", filename, filename)).firstMatch
            if !file.waitForExistence(timeout: 3) {
                let search = app.searchFields.firstMatch
                XCTAssertTrue(search.waitForExistence(timeout: 5), "Files search")
                search.tap()
                search.typeText(filename)
            }
            XCTAssertTrue(file.waitForExistence(timeout: 8), song)
            file.tap()
            let title = app.staticTexts["import-song-title"]
            XCTAssertTrue(title.waitForExistence(timeout: 8))
            XCTAssertEqual(title.label, song)
            let sections = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-section-")).allElementsBoundByIndex.map(\.label)
            if filePrefix.isEmpty {
                XCTAssertFalse(sections.isEmpty)
            } else {
                XCTAssertEqual(sections, ["Intro", "Verse"])
            }
            shot("phone-received-" + song)
            tap("import-song-cancel")
        }
        #endif
    }

    func testCoverBandHandoffWonderwall() throws {
        try coverBandHandoff(song: "Wonderwall", bpm: "87",
                            intro: ["6m", "1", "5", "A7sus4", "6m", "1", "5", "A7sus4"],
                            verse: ["6m", "1", "5", "A7sus4", "4", "5", "6m", "1"])
    }

    func testCoverBandHandoffSimpleLove() throws {
        try coverBandHandoff(song: "简单爱", bpm: "88",
                            intro: ["1", "D/F#", "6m", "5", "4", "G/B", "2m", "5"],
                            verse: ["1", "D/F#", "6m", "5", "4", "G/B", "2m", "5"])
    }

    func testCoverBandHandoffADayInTheLife() throws {
        try coverBandHandoff(song: "A Day in the Life", bpm: "80",
                            intro: ["1", "3m", "6m", "6m", "4", "4", "1", "1"],
                            verse: ["1", "3m", "6m", "4", "1", "3m", "6m", "4"])
    }

    private func coverBandHandoff(song: String, bpm: String, intro: [String], verse: [String]) throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launchEnvironment["METRONOME_SILENT_QA"] = "1"
        openWonderwallLibrary()
        tap("library-new-song")
        let name = app.textFields["song-name"]
        name.tap()
        name.typeText(song + "\n")
        tap("song-tempo")
        enterTempo(bpm)
        tap("song-chart")
        chooseChartNotation("Chord names")
        tap("chart-tonic-7")
        tap("chart-key-done")
        if b("chart-notation").isSelected { tap("chart-notation") }

        for (section, chords) in [("Intro", intro), ("Verse", verse)] {
            tap("chart-add-section")
            if b("chart-draft-section").label != section {
                tap("chart-draft-section")
                tap("chart-section-add-" + section)
            }
            XCTAssertEqual(b("chart-draft-section").label, section)
            for (index, chord) in chords.enumerated() {
                if index == 4 { tap("chart-newline") }
                if ["A7sus4", "D/F#", "G/B"].contains(chord) {
                    openFullChordBuilder()
                    let entry = app.textFields["chart-chord-entry"]
                    XCTAssertTrue(entry.waitForExistence(timeout: 4))
                    entry.tap()
                    entry.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (entry.value as? String ?? "").count) + chord + "\n")
                    XCTAssertTrue(entry.waitForNonExistence(timeout: 4), chord)
                } else {
                    tap("chart-key-" + chord)
                }
            }
        }
        shot("entered-chart")
        tap("save-chart")
        if b("chart-cancel").exists { tap("chart-cancel") }
        tap("save-song")

        let rowID = "library-open-" + song
        revealCatalogRow(rowID)
        tap(rowID)
        XCTAssertEqual(liveSongTitle.label, song)
        XCTAssertTrue(app.staticTexts["performance-tempo"].label.contains(bpm))
        openChartEditorFromLive()

        let chordNames = ["1": "G", "2m": "Am", "3m": "Bm", "4": "C", "5": "D", "6m": "Em"]
        let expected = (intro + verse).map { (chordNames[$0] ?? $0).replacingOccurrences(of: "#", with: "♯") }
        func assertChartContents() {
            let paper = app.scrollViews["chart-paper"]
            let groups = paper.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-group-")).allElementsBoundByIndex
            XCTAssertEqual(groups.count, 2)
            let chords = groups.flatMap {
                $0.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-")).allElementsBoundByIndex
            }
            let actual = chords.map { String($0.label.split(separator: ",", maxSplits: 1)[0]).replacingOccurrences(of: "#", with: "♯") }
            XCTAssertEqual(actual, expected)
        }
        assertChartContents()
        tap("chart-cancel")
        tap("cancel-song")
        tap("close-performance")

        let rows = app.buttons.matching(identifier: rowID)
        rows.firstMatch.swipeLeft()
        tap("swipe-library-share-" + song)
        XCTAssertTrue(app.staticTexts["Save to Files"].firstMatch.waitForExistence(timeout: 8))
        shot("band-share-sheet")
        #else
        throw XCTSkip("The simulated bandmate uses the simulator share sheet.")
        #endif
    }

    func testCoverBandReceivesCopiesInAnotherLibrary() throws {
        #if targetEnvironment(simulator)
        guard let directory = ProcessInfo.processInfo.environment["COVER_BAND_EXPORT_DIR"] else {
            throw XCTSkip("Set COVER_BAND_EXPORT_DIR to run against the three newly exported test files.")
        }
        let fullSongs = ProcessInfo.processInfo.environment["COVER_BAND_FULL_CHARTS"] == "1"
        let sectionCounts = ["Wonderwall": 7, "简单爱": 6, "A Day in the Life": 10]
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launchEnvironment["METRONOME_SILENT_QA"] = "1"
        openWonderwallLibrary()
        for song in ["Wonderwall", "简单爱", "A Day in the Life"] {
            let row = app.buttons.matching(identifier: "library-open-" + song)
            XCTAssertEqual(row.count, 0)
            let file = URL(fileURLWithPath: directory).appendingPathComponent((fullSongs ? "" : "Band QA - ") + song + ".metronome-song")
            app.open(file)
            let title = app.staticTexts["import-song-title"]
            XCTAssertTrue(title.waitForExistence(timeout: 8))
            XCTAssertEqual(title.label, song)
            if !fullSongs {
                XCTAssertTrue(app.scrollViews["chart-paper"].staticTexts["Verse"].exists)
            }
            tap("import-song-cancel")
            XCTAssertEqual(row.count, 0)
            app.open(file)
            tap("import-song-confirm")
            XCTAssertTrue(app.staticTexts["import-song-saved"].exists)
            tap("import-song-done")
            if !b("library-new-song").isHittable {
                tap("live-tab-songs")
                tap("live-all-songs")
            }
            revealCatalogRow("library-open-" + song)
            XCTAssertEqual(row.count, 1)
            row.firstMatch.tap()
            openChartEditorFromLive()
            let paper = app.scrollViews["chart-paper"]
            let groups = paper.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-group-"))
            XCTAssertEqual(groups.count, fullSongs ? try XCTUnwrap(sectionCounts[song]) : 2)
            if !fullSongs {
                for group in groups.allElementsBoundByIndex {
                    let chords = group.descendants(matching: .any)
                        .matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-"))
                    XCTAssertEqual(chords.count, 8)
                }
            }
            shot("band-imported-copy-" + song)
            if fullSongs {
                let symbols = [
                    "Wonderwall": ["b7sus4", "47sus4"],
                    "简单爱": ["5/7", "1/3"],
                    "A Day in the Life": ["6", "3"]
                ]
                let shortcuts = try XCTUnwrap(symbols[song]).map { b("chart-key-" + $0) }
                let positions = shortcuts.map { $0.frame.midX }
                let chordQuery = paper.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-"))
                let originalCount = chordQuery.count
                let names = shortcuts.map(\.label)
                for shortcut in shortcuts { shortcut.tap() }
                XCTAssertEqual(chordQuery.count, originalCount + shortcuts.count)
                XCTAssertEqual(chordQuery.allElementsBoundByIndex.suffix(shortcuts.count).map {
                    String($0.label.split(separator: ",", maxSplits: 1)[0])
                }, names)
                for (shortcut, position) in zip(shortcuts, positions) {
                    XCTAssertEqual(shortcut.frame.midX, position, accuracy: 1)
                }
                let hidden = try XCTUnwrap(["Wonderwall": "b7/2", "简单爱": "5", "A Day in the Life": "3m"][song])
                openFullChordBuilder()
                let reuse = b("chart-song-chord-" + hidden)
                XCTAssertTrue(reuse.isHittable)
                let reusedName = reuse.label.replacingOccurrences(of: "♯", with: "#").replacingOccurrences(of: "♭", with: "b")
                shot("band-song-palette-" + song)
                reuse.tap()
                XCTAssertEqual(chordQuery.count, originalCount + shortcuts.count + 1)
                XCTAssertEqual(chordQuery.allElementsBoundByIndex.last?.label.components(separatedBy: ",").first, reusedName)
                for (shortcut, position) in zip(shortcuts, positions) {
                    XCTAssertEqual(shortcut.frame.midX, position, accuracy: 1)
                }
                shot("band-song-shortcuts-" + song)
                tap("chart-cancel")
                app.alerts.buttons["Discard"].tap()
            } else {
                tap("chart-cancel")
            }
            XCTAssertTrue(app.buttons["chart-cancel"].firstMatch.waitForNonExistence(timeout: 5))
            let cancelSong = app.buttons["cancel-song"].firstMatch
            XCTAssertTrue(cancelSong.waitForExistence(timeout: 5))
            cancelSong.tap()
            tap("close-performance")
        }
        #else
        throw XCTSkip("Uses an isolated simulator recipient library.")
        #endif
    }

    func testSharedSongOpensInImportReviewAndSavesOnlyAfterConfirmation() throws {
        #if targetEnvironment(simulator)
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--live-chart-journey",
                               "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        let song = "Live chart rehearsal"
        let rows = app.buttons.matching(identifier: "library-open-" + song)
        func openSharedFile(capture: Bool = false, copyNumber: Int = 2) {
            rows.firstMatch.swipeLeft()
            XCTAssertTrue(b("swipe-library-share-" + song).waitForExistence(timeout: 3))
            tap("swipe-library-share-" + song)
            let openInMetronome = app.cells.matching(NSPredicate(format: "label == %@", "Music Things")).firstMatch
            XCTAssertTrue(openInMetronome.waitForExistence(timeout: 8))
            if capture { shot("system-song-share") }
            openInMetronome.tap()
            let title = app.staticTexts["import-song-title"]
            XCTAssertTrue(title.waitForExistence(timeout: 10))
            XCTAssertEqual(title.label, song + " (\(copyNumber))")
        }
        openSharedFile(capture: true)
        XCTAssertEqual(app.staticTexts["import-song-notes"].label, "Watch the ending.")
        XCTAssertTrue(app.scrollViews["chart-paper"].staticTexts["Final chorus"].exists)
        shot("song-import-review")
        tap("import-song-cancel")
        XCTAssertEqual(rows.count, 1)

        openSharedFile()
        tap("import-song-confirm")
        XCTAssertTrue(app.staticTexts["import-song-saved"].exists)
        tap("import-song-done")
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(b("library-open-" + song + " (2)").exists)

        // Add a fourth chart, then create a fifth from the Live toolbar.
        openSharedFile(copyNumber: 3)
        tap("import-song-confirm")
        XCTAssertTrue(app.staticTexts["import-song-saved"].exists)
        tap("import-song-done")
        XCTAssertTrue(b("library-open-" + song + " (3)").exists)

        tap("library-open-Notes only")
        if b("live-tools-toggle").label == "Show tools" { tap("live-tools-toggle") }
        tap("live-rail-edit-chart")
        XCTAssertTrue(b("save-chart").waitForExistence(timeout: 5))
        tap("chart-key-1")
        tap("save-chart")
        tap("live-rail-edit-chart")
        XCTAssertTrue(b("save-chart").waitForExistence(timeout: 5))
        let chords = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-"))
        XCTAssertGreaterThan(chords.count, 0)
        tap("chart-cancel")
        #else
        throw XCTSkip("Uses a simulator-only song library.")
        #endif
    }

    func testSharedSongCanBeImportedFromFiles() throws {
        #if targetEnvironment(simulator)
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--live-chart-journey",
                               "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        let song = "Live chart rehearsal"
        b("library-open-" + song).swipeLeft()
        tap("swipe-library-share-" + song)
        exportAndOpenSongFile(named: song)
        XCTAssertTrue(b("import-song-confirm").waitForExistence(timeout: 8))
        tap("import-song-confirm")
        tap("import-song-done")
        XCTAssertTrue(b("library-open-" + song + " (2)").exists)
        #else
        throw XCTSkip("Uses a simulator-only song library.")
        #endif
    }

    private func exportAndOpenSongFile(named song: String) {
        let saveToFiles = app.staticTexts["Save to Files"].firstMatch
        XCTAssertTrue(saveToFiles.waitForExistence(timeout: 8))
        saveToFiles.tap()
        let save = app.buttons["Save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 8))
        shot("song-file-export-picker")
        save.tap()
        let replace = app.buttons["Replace"].firstMatch
        if replace.waitForExistence(timeout: 2) { replace.tap() }
        let importButton = b("library-import-song")
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: importButton)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed)
        importButton.tap()
        let file = app.cells.matching(NSPredicate(format: "identifier BEGINSWITH %@", song + ".metronome-song")).firstMatch
        let browse = app.buttons["Browse"].firstMatch
        if browse.waitForExistence(timeout: 2) { browse.tap() }
        if !file.waitForExistence(timeout: 2) {
            let location = app.staticTexts.matching(NSPredicate(format: "label IN %@", ["On My iPhone", "On My iPad"])).firstMatch
            if location.waitForExistence(timeout: 2) { location.tap() }
        }
        XCTAssertTrue(file.waitForExistence(timeout: 8))
        shot("song-file-import-picker")
        file.tap()
    }

    func testRemoveFromSetlistConfirmationUsesActionNames() {
        launch("en")
        tap("mode-menu"); tap("mode-live"); tap("live-tab-setlists"); tap("live-all-setlists")
        tap("setlist-Saturday")
        let song = b("song-Gossip")
        song.swipeLeft()
        tap("swipe-remove-song-Gossip")
        let remove = b("confirm-remove-setlist-song")
        XCTAssertEqual(remove.label, "Remove")
        shot("setlist-remove-confirmation")
        XCTAssertEqual(b("cancel-catalog-confirmation").label, "Cancel")
        b("cancel-catalog-confirmation").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(song.isHittable)
        song.swipeLeft()
        tap("swipe-remove-song-Gossip")
        remove.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(song.waitForNonExistence(timeout: 3))
    }

    func testCircularSwipeActionsEditCancelRemoveAndDelete() {
        launch("en")
        tap("transport")
        tap("mode-menu"); tap("mode-live"); tap("live-tab-songs"); tap("live-all-songs")
        let beforeSwipe = b("library-open-Gossip").frame
        b("library-open-Gossip").swipeLeft()
        XCTAssertTrue(b("swipe-library-edit-Gossip").waitForExistence(timeout: 3))
        XCTAssertLessThan(b("library-open-Gossip").frame.maxX, beforeSwipe.maxX - 60)
        shot("71-library-swipe")
        tap("swipe-library-edit-Gossip")
        XCTAssertTrue(app.textFields["song-name"].exists)
        tap("cancel-song")
        b("library-open-Gossip").swipeLeft()
        tap("swipe-library-delete-Gossip")
        XCTAssertTrue(b("confirm-delete-library-song").exists)
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(b("library-open-Gossip").exists)
        tap("close-panel"); tap("live-tab-setlists"); tap("live-all-setlists")
        b("setlist-Saturday").swipeLeft()
        shot("71-setlist-swipe")
        tap("swipe-edit-setlist-Saturday")
        tap("cancel-setlist")
        if b("setlist-Saturday").exists { tap("setlist-Saturday") }
        b("song-Gossip").swipeLeft()
        shot("71-song-swipe")
        tap("swipe-remove-song-Gossip")
        app.alerts.buttons["confirm-remove-setlist-song"].tap()
        XCTAssertFalse(b("song-Gossip").exists)
        tap("choose-setlist"); tap("close-panel"); tap("live-tab-songs"); tap("live-all-songs")
        XCTAssertTrue(b("library-open-Gossip").exists)
        b("library-open-Gossip").swipeLeft()
        tap("swipe-library-delete-Gossip")
        app.alerts.buttons["confirm-delete-library-song"].tap()
        XCTAssertFalse(b("library-open-Gossip").exists)
        tap("close-panel"); tap("mode-menu"); tap("mode-metronome")
        XCTAssertEqual(b("transport").label, "Stop metronome")
        tap("transport")
    }

    func testSwipeClosesOnScrollAndOnlyOneRowOpensInDarkMode() {
        launch("en", dark: true)
        tap("settings"); tap("settings-songLibrary")
        let first = b("library-open-Gossip")
        let y = first.frame.midY
        first.swipeLeft()
        XCTAssertTrue(b("swipe-library-delete-Gossip").isHittable)
        shot("71-dark-swipe")
        b("library-open-男孩别哭").swipeLeft()
        XCTAssertFalse(b("swipe-library-delete-Gossip").exists)
        XCTAssertTrue(b("swipe-library-delete-男孩别哭").isHittable)
        app.collectionViews.firstMatch.swipeUp()
        XCTAssertFalse(b("swipe-library-delete-男孩别哭").exists)
        XCTAssertEqual(first.frame.midY, y, accuracy: 4)
        tap("close-panel"); tap("settings-setlists")
        b("setlist-Saturday").swipeLeft()
        tap("swipe-delete-setlist-Saturday")
        XCTAssertTrue(b("confirm-delete-setlist").isHittable)
        tap("Cancel")
        XCTAssertTrue(b("setlist-Saturday").exists)
    }

    func testSongNameTypingWhileLive() throws { try measureSongName(playing: true) }
    func testSongNameTypingWhileStopped() throws { try measureSongName(playing: false) }
    private func measureSongName(playing: Bool) throws {
        guard #available(iOS 26, *) else { throw XCTSkip("Hitch measurements require iOS 26.") }
        launch("en"); openList("Saturday"); tap("song-Gossip"); if playing { tap("performance-play") }; liveSongTitle.tap()
        let name = app.textFields["song-name"]
        name.tap()
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTHitchMetric(application: app), XCTCPUMetric(application: app)], options: options) {
            name.typeText("Crisis" + String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6))
        }
        XCTAssertEqual(name.value as? String, "Gossip")
    }
    func testTypingInExistingPhoneLibraryWithoutSaving() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("This journey measures the physical device.")
        #else
        guard #available(iOS 26, *) else { throw XCTSkip("Requires iOS 26.") }
        app = XCUIApplication()
        app.launch()
        tap("settings"); tap("settings-songLibrary")
        if b("library-start-editing").exists { tap("library-start-editing") }
        let pencil = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "library-edit-")).firstMatch
        if pencil.exists { pencil.tap() } else { tap("library-new-song") }
        let name = app.textFields["song-name"]
        name.tap()
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTHitchMetric(application: app), XCTCPUMetric(application: app)], options: options) {
            name.typeText("Crisis" + String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6))
        }
        swipeKeyboardAway()
        tap("cancel-song")
        #endif
    }
    func testDarkHeaderGestures() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launch()
        tap("live-tab-setlists"); tap("live-all-setlists"); tap("setlist-Saturday"); tap("song-Gossip")
        let title = liveSongTitle
        title.tap()
        XCTAssertTrue(app.textFields["song-name"].exists)
        tap("cancel-song")
        app.staticTexts["performance-meter"].tap()
        XCTAssertTrue(app.textFields["song-name"].exists)
        tap("cancel-song")
        XCTAssertFalse(b("exit-live-mode").exists)
        XCTAssertFalse(b("performance-edit").exists)
        shot("31-live-header")
        tap("performance-play"); app.staticTexts["performance-tempo"].tap()
        XCTAssertTrue(app.textFields["song-name"].exists)
        tap("cancel-song"); XCTAssertEqual(b("performance-play").label, "Stop metronome")
        tap("close-performance"); XCTAssertTrue(b("song-Gossip").exists)
    }
    func testSongMeterAndCategorizedSounds() {
        launch("en"); openList("Saturday"); tap("song-Gossip"); liveSongTitle.tap()
        tap("song-meter"); tap("meter-6-8")
        XCTAssertTrue(b("meter-6-8").isSelected)
        tap("More meters")
        shot("27-song-meter")
        tap("song-picker-back"); tap("song-sound")
        tap("acoustic-sound-5"); XCTAssertTrue(b("acoustic-sound-5").isSelected)
        tap("classic-sound-16"); XCTAssertTrue(b("classic-sound-16").isSelected)
        shot("27-song-sounds")
        tap("song-picker-back"); tap("cancel-song")
        XCTAssertEqual(app.staticTexts["performance-meter"].label, "4/4")
        liveSongTitle.tap(); tap("song-meter"); tap("meter-3-4"); tap("song-picker-back"); saveSharedSong()
        XCTAssertEqual(app.staticTexts["performance-meter"].label, "3/4")
    }
    func testSongLibrarySortChangesOrderAndSurvivesReopening() throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--long-list-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launchEnvironment["METRONOME_SILENT_QA"] = "1"
        openWonderwallLibrary()

        func selectSort(_ name: String) {
            let sort = app.buttons["library-sort"].firstMatch
            XCTAssertTrue(sort.waitForExistence(timeout: 6))
            let center = sort.frame
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: center.midX, dy: center.midY)).tap()
            let option = app.buttons[name].firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 4))
            option.tap()
        }
        selectSort("Recently added")
        XCTAssertTrue(b("library-open-Track 42").isHittable)
        XCTAssertLessThan(b("library-open-Track 42").frame.minY, b("library-open-Track 41").frame.minY)
        tap("library-open-Track 41")
        tap("close-performance")
        selectSort("Recently opened")
        XCTAssertTrue(b("library-open-Track 41").isHittable)
        XCTAssertLessThan(b("library-open-Track 41").frame.minY, b("library-open-Track 01").frame.minY)
        shot("library-sort-recent")
        tap("close-panel")
        XCTAssertTrue(app.buttons["live-all-songs"].waitForExistence(timeout: 6))
        tap("live-all-songs")
        XCTAssertTrue(app.buttons["library-open-Track 41"].waitForExistence(timeout: 6))
        XCTAssertTrue(b("library-open-Track 41").isHittable)
        tap("library-sort")
        shot("library-sort-menu")
        app.buttons["Song name"].firstMatch.tap()
        XCTAssertTrue(b("library-open-Track 01").isHittable)
        let search = app.textFields["song-search"]
        search.tap()
        search.typeText("Track 2\n")
        XCTAssertTrue(b("library-open-Track 20").isHittable)
        selectSort("Recently added")
        XCTAssertTrue(b("library-open-Track 29").isHittable)
        XCTAssertLessThan(b("library-open-Track 29").frame.minY, b("library-open-Track 28").frame.minY)
        #else
        throw XCTSkip("Uses a sample library on the simulator.")
        #endif
    }

    private func launchLongCatalog() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--long-list-test", "-AppleLanguages", "(en)"]
        app.launch()
    }
    func testSaveNamedSetlistWithFiveSelections() {
        launchLongCatalog()
        tap("mode-menu"); tap("mode-live"); tap("live-tab-setlists"); tap("live-all-setlists"); tap("new-setlist")
        XCTAssertFalse(b("save-setlist").isEnabled)
        let name = app.textViews["setlist-name"]
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["setlist-empty-message"].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "edit-song-")).firstMatch.exists)
        shot("61-name-entry")
        name.typeText("November show\n")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        shot("61-named-draft")
        XCTAssertTrue(b("save-setlist").isEnabled)
        tap("add-song")
        for index in 1...5 { tap(String(format: "import-song-Track %02d", index)) }
        XCTAssertEqual(b("save-setlist").frame.height, b("cancel-picking-songs").frame.height, accuracy: 1)
        XCTAssertEqual(b("cancel-picking-songs").frame.width, 44, accuracy: 1)
        XCTAssertEqual(b("new-song").frame.midY, b("save-setlist").frame.midY, accuracy: 1)
        XCTAssertLessThan(b("new-song").frame.maxX, b("save-setlist").frame.minX)
        XCTAssertGreaterThan(b("save-setlist").frame.minY, app.collectionViews.firstMatch.frame.maxY)
        shot("55-save-five")
        tap("save-setlist")
        XCTAssertEqual(app.staticTexts["setlist-title"].label, "November show")
        XCTAssertEqual(app.staticTexts["setlist-count"].label, "5 songs")
    }
    func testAddSongSearchFollowsLibrarySize() {
        launch("zh-Hans")
        tap("settings"); tap("settings-setlists"); tap("new-setlist")
        app.textViews["setlist-name"].tap(); app.textViews["setlist-name"].typeText("Friday"); swipeKeyboardAway()
        tap("add-song")
        XCTAssertTrue(b("import-song-Gossip").isHittable)
        XCTAssertFalse(app.textFields["song-search"].exists)
        tap("import-song-夜来香"); tap("import-song-Gossip"); tap("import-song-男孩别哭"); tap("import-song-男孩别哭")
        XCTAssertTrue(b("import-song-Gossip").isSelected)
        XCTAssertFalse(b("import-song-男孩别哭").isSelected)
        shot("40-picker-short")
        tap("save-setlist")
        XCTAssertEqual(app.staticTexts["song-position-夜来香"].label, "01")
        XCTAssertEqual(app.staticTexts["song-position-Gossip"].label, "02")
        tap("edit-setlist"); tap("add-song")
        XCTAssertFalse(b("import-song-Gossip").isEnabled)
        tap("import-song-男孩别哭"); tap("cancel-picking-songs"); tap("save-setlist")
        XCTAssertFalse(b("song-男孩别哭").exists)

        launchLongCatalog()
        tap("settings"); tap("settings-setlists"); tap("new-setlist")
        app.textViews["setlist-name"].typeText("\n"); tap("add-song")
        let field = app.textFields["song-search"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        let pickerWindow = app.collectionViews.firstMatch.frame
        let searchY = field.frame.midY
        let newSongY = b("new-song").frame.midY
        let saveY = b("save-setlist").frame.midY
        tap("import-song-Track 01")
        revealCatalogRow("import-song-Track 42")
        let scrolledWindow = app.collectionViews.firstMatch.frame
        XCTAssertEqual(scrolledWindow.minY, pickerWindow.minY, accuracy: 0.33)
        XCTAssertEqual(scrolledWindow.maxY, pickerWindow.maxY, accuracy: 0.33)
        XCTAssertEqual(field.frame.midY, searchY, accuracy: 1)
        XCTAssertEqual(b("new-song").frame.midY, newSongY, accuracy: 1)
        XCTAssertEqual(b("save-setlist").frame.midY, saveY, accuracy: 1)
        XCTAssertGreaterThan(newSongY, b("import-song-Track 42").frame.midY)
        shot("40-picker-scrolled")
        tap("new-song"); tap("cancel-song")
        field.tap(); field.typeText("Track 42"); swipeKeyboardAway()
        tap("import-song-Track 42")
        tap("Clear search"); tap("save-setlist")
        XCTAssertTrue(b("edit-song-Track 42").exists)
        app.textViews["setlist-name"].tap(); app.textViews["setlist-name"].typeText("Tour"); swipeKeyboardAway()
        tap("save-setlist")
        XCTAssertEqual(app.staticTexts["song-position-Track 01"].label, "01")
        XCTAssertEqual(app.staticTexts["song-position-Track 42"].label, "02")
    }
    func testLongListsPreserveContext() {
        launchLongCatalog()
        tap("settings"); tap("settings-setlists")
        let newSetlist = b("new-setlist").frame
        XCTAssertGreaterThan(newSetlist.minY, app.collectionViews.firstMatch.frame.maxY)
        revealCatalogRow("setlist-Set 30")
        XCTAssertEqual(b("new-setlist").frame, newSetlist)
        shot("57-setlists-scrolled")
        tap("setlist-Set 30")
        let toolbarY = b("edit-setlist").frame.midY
        revealCatalogRow("song-Track 42")
        XCTAssertEqual(b("edit-setlist").frame.midY, toolbarY, accuracy: 1)
        XCTAssertEqual(app.staticTexts["setlist-count"].label, "42 songs")
        XCTAssertEqual(app.staticTexts["compact-setlist-title"].label, "Set 30")
        shot("33-long-browse")
        tap("song-Track 42"); tap("performance-play"); tap("close-performance")
        XCTAssertTrue(b("song-Track 42").isHittable)
        for finish in ["cancel-setlist", "save-setlist"] {
            tap("edit-setlist")
            XCTAssertTrue(b("add-song").isHittable)
            XCTAssertTrue(b("edit-song-Track 42").isHittable)
            XCTAssertTrue(b("delete-setlist").isHittable)
            XCTAssertEqual(b("delete-setlist").frame.midY, toolbarY, accuracy: 1)
            XCTAssertEqual(b("add-song").frame.midY, toolbarY, accuracy: 1)
            shot("42-sticky-long-edit")
            tap(finish)
            XCTAssertTrue(b("song-Track 42").isHittable)
        }
        tap("choose-setlist")
        XCTAssertTrue(b("setlist-Set 30").isHittable)
        tap("close-panel"); tap("settings-songLibrary")
        let newSongFrame = b("library-new-song").frame
        let libraryWindow = app.collectionViews.firstMatch.frame
        XCTAssertGreaterThan(newSongFrame.minY, libraryWindow.maxY)
        revealCatalogRow("library-open-Track 42")
        XCTAssertEqual(app.collectionViews.firstMatch.frame, libraryWindow)
        XCTAssertEqual(b("library-new-song").frame, newSongFrame)
        XCTAssertTrue(app.textFields["song-search"].isHittable)
        XCTAssertTrue(b("library-new-song").isHittable)
        shot("33-long-library")
        tap("library-start-editing"); tap("library-edit-Track 42"); tap("cancel-song")
        XCTAssertTrue(b("library-open-Track 42").isHittable)
    }
    func testScrollingIntoEditModeKeepsEverySongDraggable() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--nine-song-setlist-test", "-AppleLanguages", "(en)"]
        app.launch()
        openList("载歌在谷歌手赛 2026")
        tap("edit-setlist")
        app.collectionViews.firstMatch.swipeUp()
        shot("65-edit-rows-08-09")
        for name in ["Track 08", "Track 09"] {
            XCTAssertTrue(app.images["drag-song-" + name].isHittable)
            XCTAssertTrue(b("remove-song-" + name).isHittable)
            XCTAssertFalse(b("song-" + name).isHittable)
        }
        let eighth = app.images["drag-song-Track 08"]
        let ninth = app.images["drag-song-Track 09"]
        ninth.press(forDuration: 0, thenDragTo: eighth, withVelocity: .slow, thenHoldForDuration: 0.2)
        settleDrop()
        tap("save-setlist")
        XCTAssertEqual(app.staticTexts["song-position-Track 09"].label, "08")
        XCTAssertEqual(app.staticTexts["song-position-Track 08"].label, "09")
        XCTAssertTrue(b("song-Track 09").isHittable)
        XCTAssertFalse(ninth.isHittable)
    }
    func testDragToEdgeAdvancesThroughLongSetlist() {
        launchLongCatalog()
        tap("settings"); tap("settings-setlists")
        let search = app.textFields["setlist-search"]
        search.tap(); search.typeText("Set 30")
        tap("setlist-Set 30"); tap("edit-setlist")
        let list = app.collectionViews.firstMatch
        let grip = app.images["drag-song-Track 01"].coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        let edge = list.coordinate(withNormalizedOffset: .init(dx: 0.28, dy: 0.985))
        grip.press(forDuration: 0, thenDragTo: edge, withVelocity: .slow, thenHoldForDuration: 2)
        settleDrop()
        let number = app.staticTexts["song-position-Track 01"]
        XCTAssertTrue(number.exists)
        XCTAssertGreaterThan(Int(number.label) ?? 0, 9)
        tap("cancel-setlist")
        // In-place editing keeps the list scrolled to the drop, even when the move is cancelled.
        for _ in 0..<12 {
            if number.exists && number.isHittable { break }
            list.swipeDown()
        }
        XCTAssertEqual(number.label, "01")
    }
    private func revealCatalogRow(_ id: String) {
        let row = app.buttons[id].firstMatch
        for _ in 0..<22 {
            if row.exists && row.isHittable { return }
            app.collectionViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(row.isHittable, "Could not scroll to \(id)")
    }
    func testShortSetlistBrowserFitsRows() {
        launch("en"); tap("settings"); tap("settings-setlists")
        let list = app.collectionViews.firstMatch
        let button = b("new-setlist")
        XCTAssertEqual(button.frame.minY - list.frame.maxY, 12, accuracy: 1)
        XCTAssertLessThan(button.frame.maxY, app.frame.midY)
        XCTAssertFalse(app.textFields["setlist-search"].exists)
        shot("58-short-setlists")
        tap("new-setlist"); tap("cancel-setlist")
        XCTAssertEqual(button.frame.minY - list.frame.maxY, 12, accuracy: 1)
    }
    func testOverflowSearchAndFrequentSetlists() {
        launch("en", manyLists: true)
        tap("settings"); tap("settings-setlists")
        let search = app.textFields["setlist-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 3))
        let footer = b("new-setlist").frame
        search.tap()
        XCTAssertTrue(app.staticTexts["Frequently used"].waitForExistence(timeout: 3))
        for term in ["Tour 14", "Tour 21", "Tour 24"] {
            search.typeText(term)
            XCTAssertEqual(b("new-setlist").frame.midY, footer.midY, accuracy: 1)
            XCTAssertEqual(search.value as? String, term)
            XCTAssertTrue(app.buttons["setlist-\(term)"].waitForExistence(timeout: 2))
            XCTAssertTrue(app.buttons["setlist-Saturday"].waitForNonExistence(timeout: 2))
            if term != "Tour 24" { search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: term.count)) }
        }
        tap("setlist-Tour 24"); tap("song-Gossip")
        XCTAssertEqual(b("close-performance").label, "Tour 24")
        shot("25-live")
        liveSongTitle.tap(); shot("25-editor")
    }
    func testLibraryCancelOnlyDiscardsOrder() {
        launch("en"); tap("settings"); tap("settings-songLibrary")
        let newSong = b("library-new-song").frame
        tap("library-start-editing")
        XCTAssertEqual(b("library-new-song").frame, newSong)
        app.images["library-drag-Gossip"].press(forDuration: 0, thenDragTo: app.images["library-drag-男孩别哭"], withVelocity: .slow, thenHoldForDuration: 0.2)
        settleDrop()
        tap("library-edit-Gossip"); tap("song-tempo"); enterTempo("127"); saveSharedSong()
        tap("library-new-song")
        app.textFields["song-name"].tap(); app.textFields["song-name"].typeText("Encore\n")
        tap("save-song"); tap("cancel-library")
        XCTAssertLessThan(b("library-open-Gossip").frame.minY, b("library-open-男孩别哭").frame.minY)
        XCTAssertTrue(b("library-open-Encore").exists)
        tap("library-start-editing"); tap("library-edit-Gossip")
        XCTAssertTrue(b("song-tempo").label.contains("127"))
    }
    func testLibraryRepeatedDragBothDirections() {
        launch("en"); tap("settings"); tap("settings-songLibrary")
        tap("library-start-editing")
        for iteration in 0..<6 {
            app.images["library-drag-Gossip"].press(forDuration: 0, thenDragTo: app.images["library-drag-男孩别哭"], withVelocity: .slow, thenHoldForDuration: 0.2)
            settleDrop()
            let first = app.otherElements["library-row-Gossip"].frame.minY
            let second = app.otherElements["library-row-男孩别哭"].frame.minY
            if iteration.isMultiple(of: 2) { XCTAssertGreaterThan(first, second) }
            else { XCTAssertLessThan(first, second) }
        }
    }
    func testFilteredLibraryQueueKeepsRecentOrderAndReturnsToSearch() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--long-list-test", "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        tap("library-sort"); app.buttons["Recently opened"].firstMatch.tap()
        let search = app.textFields["song-search"]
        search.tap(); search.typeText("Track 4\n")
        let first = b("library-open-Track 40")
        let originalY = first.frame.minY
        first.tap()
        tap("performance-next"); XCTAssertEqual(liveSongTitle.label, "Track 41")
        tap("performance-next"); XCTAssertEqual(liveSongTitle.label, "Track 42")
        XCTAssertFalse(b("performance-next").isEnabled)
        tap("performance-previous"); XCTAssertEqual(liveSongTitle.label, "Track 41")
        tap("performance-previous"); XCTAssertEqual(liveSongTitle.label, "Track 40")
        XCTAssertFalse(b("performance-previous").isEnabled)
        tap("close-performance")
        XCTAssertEqual(search.value as? String, "Track 4")
        XCTAssertEqual(first.frame.minY, originalY, accuracy: 3)
    }

    func testStandaloneHeaderReturnsAndEditsFromTempo() {
        launch("en")
        tap("mode-menu"); tap("mode-live"); tap("live-tab-songs"); tap("live-all-songs")
        tap("library-open-Gossip")
        let back = b("close-performance")
        XCTAssertEqual(back.label, "Song Library")
        XCTAssertLessThanOrEqual(back.frame.maxY, liveSongTitle.frame.minY + 1)
        shot("standalone-live-header")
        app.staticTexts["performance-tempo"].tap()
        tap("cancel-song")
        tap("close-performance")
        tap("library-open-Gossip")
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.4))
        edge.press(forDuration: 0.1, thenDragTo: edge.withOffset(CGVector(dx: 140, dy: 4)))
        XCTAssertTrue(b("library-open-Gossip").waitForExistence(timeout: 4))
    }

    func testBuild23LibraryStandaloneAndEditorDoNotExpandRows() {
        launch(); tap("settings"); tap("settings-songLibrary")
        let first = app.otherElements["library-row-Gossip"]
        let second = app.otherElements["library-row-男孩别哭"]
        XCTAssertTrue(first.exists); let oldY = second.frame.minY
        XCTAssertFalse(b("library-options-Gossip").exists)
        shot("23-01-library-A")
        tap("library-start-editing"); tap("library-edit-Gossip"); shot("23-02-song-editor")
        tap("editor-add-to-setlist")
        tap("membership-done")
        tap("cancel-song")
        tap("cancel-library")
        XCTAssertEqual(second.frame.minY, oldY, accuracy: 2)
        let search = app.textFields["song-search"]
        search.tap(); swipeKeyboardAway(); XCTAssertFalse(app.keyboards.firstMatch.exists)
        tap("library-open-Gossip")
        XCTAssertEqual(liveSongTitle.label, "Gossip")
        XCTAssertFalse(app.staticTexts["performance-setlist"].exists)
        XCTAssertFalse(app.staticTexts["performance-position"].exists)
        XCTAssertTrue(b("performance-next").exists)
        XCTAssertEqual(b("performance-play").label, "开始播放")
        tap("performance-play"); shot("23-03-standalone-live")
        tap("close-performance"); tap("library-open-男孩别哭")
        XCTAssertEqual(liveSongTitle.label, "男孩别哭")
        XCTAssertEqual(b("performance-play").label, "停止播放")
        tap("close-performance"); tap("library-open-夜来香")
        XCTAssertEqual(b("performance-play").label, "停止播放")
        tap("performance-play"); returnToInstrument()
        XCTAssertTrue(b("settings").waitForExistence(timeout: 3))
    }
    func testBuild23ListBrowseDraftCancelSaveAndContext() {
        launch(); tap("settings"); tap("settings-setlists")
        XCTAssertFalse(b("edit-setlist").exists); XCTAssertFalse(b("manage-song-library").exists)
        shot("23-04-all-setlists")
        tap("setlist-周六演出")
        XCTAssertFalse(b("start-setlist").exists); XCTAssertFalse(b("add-song").exists)
        XCTAssertEqual(app.staticTexts["song-position-Gossip"].label, "01")
        shot("23-05-browse")
        tap("edit-setlist"); shot("23-06-edit-list")
        tap("remove-song-Gossip"); XCTAssertFalse(b("edit-song-Gossip").exists)
        tap("cancel-setlist"); XCTAssertTrue(b("song-Gossip").exists)
        tap("edit-setlist")
        tap("rename-setlist")
        let name = app.textViews["setlist-name"]
        name.typeText("2026 湾区巡演 — Friday night with our friends")
        swipeKeyboardAway()
        tap("remove-song-Gossip"); tap("save-setlist")
        XCTAssertFalse(b("song-Gossip").exists)
        XCTAssertEqual(app.staticTexts["song-position-男孩别哭"].label, "01")
        shot("23-07-long-name")
        tap("song-男孩别哭")
        XCTAssertTrue(b("close-performance").label.contains("Friday night"))
        XCTAssertFalse(b("close-performance").label.contains("2 首"))
        XCTAssertEqual(b("performance-play").label, "开始播放")
        tap("performance-play"); tap("performance-next")
        XCTAssertEqual(liveSongTitle.label, "夜来香")
        XCTAssertEqual(b("performance-play").label, "停止播放")
        shot("23-08-setlist-live")
        tap("performance-previous"); tap("performance-play"); tap("close-performance")
        tap("choose-setlist"); XCTAssertFalse(b("edit-setlist").exists)
        tap("new-setlist"); shot("23-09-new-list")
        XCTAssertFalse(b("save-setlist").isEnabled)
        XCTAssertFalse(b("delete-setlist").exists)
        tap("cancel-setlist"); XCTAssertFalse(app.textViews["setlist-name"].exists)
        tap("new-setlist"); app.textViews["setlist-name"].tap(); app.textViews["setlist-name"].typeText("New show"); swipeKeyboardAway()
        tap("add-song"); shot("28-add-song"); tap("import-song-Gossip")
        XCTAssertTrue(b("import-song-Gossip").isSelected)
        tap("save-setlist"); XCTAssertTrue(b("song-Gossip").exists)
        tap("edit-setlist"); tap("delete-setlist")
        let delete = app.buttons["confirm-delete-setlist"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 3)); delete.tap()
        XCTAssertTrue(b("setlist-周六演出").exists == false) // renamed earlier
        XCTAssertFalse(b("setlist-New show").exists)
        tap("close-panel"); tap("settings-songLibrary")
        XCTAssertTrue(b("library-open-Gossip").exists)
    }
    func testEditOrderMovesBackAndPersistsOnSave() {
        launch("en"); openList("Saturday"); tap("edit-setlist")
        let first = app.images["drag-song-Gossip"]
        let last = app.images["drag-song-夜来香"]
        first.tap()
        XCTAssertEqual(app.staticTexts["song-position-Gossip"].label, "01")
        first.press(forDuration: 0, thenDragTo: last, withVelocity: .slow, thenHoldForDuration: 0.6)
        settleDrop()
        XCTAssertEqual(app.staticTexts["song-position-Gossip"].label, "03")
        first.press(forDuration: 0, thenDragTo: last, withVelocity: .slow, thenHoldForDuration: 0.4)
        settleDrop()
        tap("save-setlist"); tap("choose-setlist"); tap("setlist-Saturday")
        XCTAssertEqual(app.staticTexts["song-position-Gossip"].label, "02")
        tap("song-Gossip"); shot("28-ready-b")
    }
    func testBuild23WholeRowReorderAndEmptyList() {
        launch("en"); tap("settings"); tap("settings-setlists"); tap("setlist-Saturday")
        XCTAssertFalse(app.images["drag-song-Gossip"].exists)
        XCTAssertFalse(app.textFields["setlist-search"].exists)
        shot("24-browse")
        tap("edit-setlist")
        app.images["drag-song-Gossip"].press(forDuration: 0, thenDragTo: app.images["drag-song-夜来香"], withVelocity: .slow, thenHoldForDuration: 0.2)
        settleDrop()
        XCTAssertEqual(app.staticTexts["song-position-Gossip"].label, "03")
        tap("cancel-setlist")
        XCTAssertEqual(app.staticTexts["song-position-Gossip"].label, "01")
        tap("choose-setlist"); tap("new-setlist")
        app.textViews["setlist-name"].tap(); app.textViews["setlist-name"].typeText("Empty"); swipeKeyboardAway(); tap("save-setlist")
        XCTAssertEqual(app.staticTexts["setlist-empty-message"].label, "0 songs")
        XCTAssertGreaterThan(b("add-song").frame.minY, app.collectionViews.firstMatch.frame.maxY)
        shot("23-11-empty-list")
        tap("add-song"); tap("cancel-picking-songs")
        XCTAssertTrue(b("edit-setlist").exists)
        tap("edit-setlist"); tap("cancel-setlist")
        tap("add-song"); tap("new-song")
        app.textFields["song-name"].tap(); app.textFields["song-name"].typeText("Long song title — a whole verse to test wrapping"); swipeKeyboardAway()
        tap("save-song"); tap("save-setlist")
        XCTAssertTrue(b("song-Long song title — a whole verse to test wrapping").exists)
        shot("23-12-long-song")
        tap("song-Long song title — a whole verse to test wrapping")
        XCTAssertEqual(liveSongTitle.label, "Long song title — a whole verse to test wrapping")
        tap("close-performance")
        tap("choose-setlist")
        app.images["drag-setlist-Empty"].press(forDuration: 0, thenDragTo: app.images["drag-setlist-Saturday"], withVelocity: .slow, thenHoldForDuration: 0.2)
        settleDrop()
        XCTAssertLessThan(b("setlist-Empty").frame.minY, b("setlist-Saturday").frame.minY)
        tap("close-panel"); tap("settings-songLibrary"); tap("library-start-editing")
        app.images["library-drag-Gossip"].press(forDuration: 0, thenDragTo: app.images["library-drag-男孩别哭"], withVelocity: .slow, thenHoldForDuration: 0.2)
        settleDrop()
        XCTAssertGreaterThan(app.otherElements["library-row-Gossip"].frame.minY, app.otherElements["library-row-男孩别哭"].frame.minY)
        shot("23-13-library-reordered")
    }
    func testStartSetlistNotesAndExitToInstrument() {
        launch(); tap("settings"); tap("settings-setlists"); shot("01-root")
        tap("setlist-周六演出"); shot("02-song-list")
        tap("song-Gossip"); tap("performance-play")
        XCTAssertEqual(liveSongTitle.label, "Gossip")
        XCTAssertEqual(b("performance-play").label, "停止播放")
        XCTAssertEqual(app.staticTexts["performance-position"].label, "第 1 首")
        let cueHeight = app.otherElements["performance-beat"].frame.height
        XCTAssertEqual(b("close-performance").label, "周六演出")
        liveSongTitle.tap()
        let notes = app.textFields["song-notes"].firstMatch
        notes.tap(); notes.typeText("Intro: wait four bars. Last chorus: stop on one. Watch the drummer before repeating the last four bars.")
        swipeKeyboardAway()
        saveSharedSong(); XCTAssertFalse(app.staticTexts["performance-notes"].exists)
        XCTAssertLessThanOrEqual(app.otherElements["performance-beat"].frame.height, cueHeight + 1)
        XCTAssertTrue(b("view-song-notes").isHittable)
        shot("03-live-with-notes")
        tap("view-song-notes"); shot("04-notes-expanded"); tap("view-song-notes")
        tap("performance-next"); XCTAssertFalse(b("view-song-notes").isEnabled)
        tap("performance-previous"); XCTAssertTrue(b("view-song-notes").exists)
        returnToInstrument()
        XCTAssertTrue(b("settings").waitForExistence(timeout: 3))
        XCTAssertEqual(b("transport").label, "停止播放")
        tap("transport"); tap("presets"); tap("song-Gossip")
        XCTAssertTrue(b("view-song-notes").exists)
        XCTAssertEqual(b("performance-play").label, "开始播放")
        returnToInstrument(); XCTAssertTrue(b("settings").waitForExistence(timeout: 3))
    }
    func testKeyboardEscapeAndUniformSongEditor() {
        launch("en"); tap("settings"); tap("settings-songLibrary")
        let search = app.textFields["song-search"]
        let restingY = search.frame.minY
        search.tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        XCTAssertEqual(search.frame.minY, restingY, accuracy: 2)
        shot("21-empty-search-keyboard"); swipeKeyboardAway()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        search.tap(); search.typeText("Gossip"); swipeKeyboardAway()
        XCTAssertTrue(app.otherElements["library-row-Gossip"].exists)
        search.tap(); search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6)); swipeKeyboardAway()
        tap("library-new-song")
        let name = app.textFields["song-name"]
        name.tap(); name.typeText("A new song with a longer title"); swipeKeyboardAway()
        XCTAssertEqual(name.value as? String, "A new song with a longer title")
        shot("22-uniform-song-editor")
        tap("song-tempo"); enterTempo("123"); XCTAssertTrue(b("song-tempo").label.contains("123"))
        tap("song-sound"); XCTAssertEqual(app.buttons.matching(identifier: "song-picker-back").count, 1)
        XCTAssertFalse(b("choose-setlist").exists); shot("23-single-sound-back")
        tap("song-picker-back"); XCTAssertEqual(name.value as? String, "A new song with a longer title")
        let notes = app.textFields["song-notes"]
        notes.tap(); notes.typeText("Four bars in. Watch the ending."); swipeKeyboardAway()
        XCTAssertEqual(notes.value as? String, "Four bars in. Watch the ending.")
        tap("save-song"); XCTAssertTrue(app.otherElements["library-row-A new song with a longer title"].exists)
        XCTAssertFalse(b("library-reorder").exists); shot("24-library-always-draggable")
    }
    func testDirectSongLibraryEntry() {
        launch(); tap("settings"); shot("05-settings-live-entries")
        tap("settings-songLibrary"); XCTAssertTrue(app.otherElements["library-row-Gossip"].exists)
        XCTAssertFalse(b("choose-setlist").exists); shot("06-song-library")
        XCTAssertFalse(b("library-edit-Gossip").exists)
        XCTAssertFalse(app.images["library-drag-Gossip"].exists)
        tap("library-start-editing")
        XCTAssertTrue(b("library-edit-Gossip").exists)
        XCTAssertFalse(b("library-options-Gossip").exists); shot("07-library-actions")
        tap("library-edit-Gossip"); tap("cancel-song")
        XCTAssertTrue(app.otherElements["library-row-Gossip"].exists)
        tap("cancel-library"); tap("close-panel"); tap("settings-setlists")
        XCTAssertTrue(b("setlist-周六演出").exists)
    }
    func testLibraryMembershipLabelsAndIndependentReorder() {
        launch(); tap("settings"); tap("settings-setlists"); tap("new-setlist")
        app.textViews["setlist-name"].tap(); app.textViews["setlist-name"].typeText("Sunday"); swipeKeyboardAway()
        tap("add-song"); tap("import-song-Gossip"); tap("save-setlist")
        tap("close-panel"); tap("settings-songLibrary")
        XCTAssertTrue(app.staticTexts["membership-Gossip-周六演出"].exists)
        XCTAssertEqual(app.staticTexts["membership-overflow-Gossip"].label, "Sunday")
        tap("library-setlists-Gossip")
        XCTAssertTrue(b("share-to-Sunday").isSelected)
        shot("50-song-setlists")
        tap("share-to-Sunday"); tap("membership-done")
        XCTAssertFalse(app.staticTexts["membership-overflow-Gossip"].exists)
        tap("library-setlists-Gossip"); XCTAssertFalse(b("share-to-Sunday").isSelected)
        tap("share-to-Sunday"); tap("membership-done")
        shot("08-library-memberships"); tap("library-start-editing")
        app.images["library-drag-Gossip"].press(forDuration: 0, thenDragTo: app.images["library-drag-男孩别哭"], withVelocity: .slow, thenHoldForDuration: 0.2)
        settleDrop()
        XCTAssertGreaterThan(app.otherElements["library-row-Gossip"].frame.minY, app.otherElements["library-row-男孩别哭"].frame.minY)
        shot("09-library-reorder"); tap("save-library")
        tap("close-panel"); tap("settings-setlists"); tap("setlist-周六演出")
        XCTAssertLessThan(b("song-Gossip").frame.minY, b("song-男孩别哭").frame.minY)
        tap("close-panel"); tap("settings-songLibrary")
        XCTAssertGreaterThan(app.otherElements["library-row-Gossip"].frame.minY, app.otherElements["library-row-男孩别哭"].frame.minY)
    }
    func testSettledNavigationScreens() {
        launch(); tap("settings"); tap("settings-setlists"); shot("09-root-zh")
        tap("setlist-周六演出"); XCTAssertTrue(b("song-Gossip").exists); shot("10-list-zh")
        tap("song-男孩别哭"); tap("performance-play"); shot("11-live-zh")
        tap("performance-play"); tap("close-performance")
        tap("choose-setlist"); XCTAssertTrue(b("setlist-周六演出").exists)
    }
    func testPerformanceVisualOnlyRepeatedSongsTempoAndReturning() {
        launch(); tap("settings"); setSwitch("general-sound", on: false); tap("close-settings")
        openList("周六演出"); shot("01-songs-zh"); tap("song-男孩别哭")
        XCTAssertEqual(liveSongTitle.label, "男孩别哭")
        XCTAssertFalse(b("performance-sound").exists)
        XCTAssertFalse(b("performance-division").exists)
        XCTAssertFalse(b("performance-plus").exists)
        XCTAssertTrue(app.staticTexts["下一首"].exists)
        tap("performance-play")
        let cue = app.otherElements["performance-beat"]
        XCTAssertTrue(cue.waitForExistence(timeout: 3))
        let beat = cue.value as? String ?? ""
        let changes = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", beat), object: cue)
        XCTAssertEqual(XCTWaiter.wait(for: [changes], timeout: 3), .completed)
        shot("02-live-playing-zh")
        tap("performance-next"); XCTAssertEqual(liveSongTitle.label, "夜来香"); XCTAssertFalse(b("performance-next").isEnabled)
        tap("performance-previous"); XCTAssertEqual(liveSongTitle.label, "男孩别哭")
        tap("performance-previous"); XCTAssertEqual(liveSongTitle.label, "Gossip"); XCTAssertFalse(b("performance-previous").isEnabled)
        tap("performance-next")
        liveSongTitle.tap(); shot("03-live-editor")
        tap("song-tempo"); enterTempo("87"); saveSharedSong()
        XCTAssertEqual(app.staticTexts["performance-tempo"].label, "87 BPM")
        XCTAssertEqual(b("performance-play").label, "停止播放")
        liveSongTitle.tap(); tap("cancel-song")
        XCTAssertEqual(app.staticTexts["performance-tempo"].label, "87 BPM")
        tap("close-performance"); XCTAssertTrue(b("song-男孩别哭").isSelected)
        XCTAssertFalse(b("setlist-play").exists)
        tap("song-夜来香"); XCTAssertEqual(b("performance-play").label, "停止播放")
        tap("close-performance"); tap("song-男孩别哭")
        XCTAssertEqual(app.staticTexts["performance-tempo"].label, "87 BPM")
        XCTAssertEqual(b("performance-play").label, "停止播放")
        tap("close-performance"); tap("close-panel"); tap("close-settings")
        XCTAssertTrue(b("home-muted").exists)
        XCTAssertTrue((b("presets").value as? String ?? "").contains("男孩别哭"))
        tap("home-muted"); XCTAssertFalse(b("home-muted").exists); tap("transport")
    }
    func testNextSongPreviewKeepsLongTitleAndTempo() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--nine-song-setlist-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launch()
        tap("live-tab-setlists"); tap("live-all-setlists"); tap("setlist-载歌在谷歌手赛 2026")
        revealCatalogRow("song-Track 05"); tap("song-Track 05")
        let next = b("performance-next")
        XCTAssertTrue(next.label.contains("Up next"))
        XCTAssertTrue(next.label.contains("昨天我给你打了电话"))
        XCTAssertTrue(next.label.contains("140 BPM"))
        shot("live-next-long-title")
        tap("performance-play"); next.tap()
        XCTAssertTrue(next.label.contains("Track 07"))
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
    }

    func testStoppedNavigationAndControlRows() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        tap("live-tab-setlists"); tap("live-all-setlists"); tap("setlist-周六演出"); tap("song-Gossip")
        XCTAssertFalse(b("performance-previous").isEnabled)
        XCTAssertTrue(b("performance-next").label.contains("男孩别哭"))
        tap("performance-next")
        XCTAssertEqual(liveSongTitle.label, "男孩别哭")
        XCTAssertEqual(b("performance-play").label, "开始播放")
        XCTAssertTrue(b("performance-next").label.contains("夜来香"))
        XCTAssertEqual(b("performance-previous").frame.midY, b("performance-next").frame.midY, accuracy: 2)
        XCTAssertEqual(b("performance-tap").frame.midY, b("performance-play").frame.midY, accuracy: 2)
        XCTAssertEqual(app.staticTexts["performance-tempo"].frame.midY, app.staticTexts["performance-meter"].frame.midY, accuracy: 2)
        XCTAssertFalse(b("performance-tempo").exists); XCTAssertFalse(b("performance-meter").exists)
        shot("04-live-stopped")
        tap("performance-next"); XCTAssertFalse(b("performance-next").isEnabled)
        tap("performance-previous"); tap("performance-previous")
        XCTAssertEqual(liveSongTitle.label, "Gossip")
        XCTAssertEqual(b("performance-play").label, "开始播放")
        tap("performance-tap"); tap("performance-tap")
        XCTAssertTrue(b("performance-play").isHittable)
    }
    func testSettingsStartsAtRootAndHomeKeepsRecentLoadedSong() {
        launch("en"); openList("Saturday"); tap("song-Gossip")
        tap("close-performance"); tap("choose-setlist")
        XCTAssertTrue(b("setlist-Saturday").exists)
        tap("new-setlist")
        app.textViews["setlist-name"].tap(); app.textViews["setlist-name"].typeText("Sunday"); swipeKeyboardAway()
        tap("add-song"); shot("05-add-song-sources")
        tap("new-song"); app.textFields["song-name"].tap(); app.textFields["song-name"].typeText("Warm hands\n"); tap("save-song"); tap("save-setlist")
        XCTAssertTrue(b("song-Warm hands").exists)
        tap("close-panel"); tap("close-settings")
        XCTAssertTrue((b("presets").value as? String ?? "").contains("Gossip"))
        tap("presets"); XCTAssertTrue(b("song-Gossip").exists)
        XCTAssertFalse(b("song-Warm hands").exists); tap("close-panel")
        tap("settings"); tap("settings-setlists")
        XCTAssertTrue(b("setlist-Saturday").exists); XCTAssertTrue(b("setlist-Sunday").exists)
        shot("06-all-setlists")
        tap("setlist-Sunday"); XCTAssertFalse(b("song-Warm hands").isSelected)
        tap("song-Warm hands"); XCTAssertEqual(liveSongTitle.label, "Warm hands")
        tap("close-performance"); tap("close-panel"); tap("close-settings")
        XCTAssertTrue((b("presets").value as? String ?? "").contains("Sunday"))
        tap("presets"); XCTAssertTrue(b("song-Warm hands").exists)
        tap("close-panel"); tap("settings"); tap("settings-setlists")
        XCTAssertTrue(b("setlist-Saturday").exists); XCTAssertTrue(b("setlist-Sunday").exists)
    }
    func testSharedSongAddEditRemoveAndReuse() {
        launch("en"); tap("settings"); tap("settings-setlists"); tap("new-setlist")
        let field = app.textViews["setlist-name"]; field.tap(); field.typeText("Sunday"); swipeKeyboardAway()
        tap("add-song"); tap("import-song-Gossip"); tap("save-setlist"); tap("edit-setlist")
        tap("edit-song-Gossip"); tap("song-tempo")
        enterTempo("141"); saveSharedSong()
        tap("save-setlist"); tap("choose-setlist"); tap("setlist-Saturday")
        XCTAssertTrue(b("song-Gossip").label.contains("141"))
        tap("choose-setlist"); tap("setlist-Sunday"); tap("edit-setlist")
        tap("remove-song-Gossip"); tap("save-setlist"); XCTAssertFalse(b("song-Gossip").exists)
        tap("edit-setlist"); tap("add-song")
        XCTAssertTrue(b("import-song-Gossip").exists)
        tap("import-song-Gossip"); tap("save-setlist")
        XCTAssertTrue(b("song-Gossip").label.contains("141")); shot("05-song-reused")
    }
    func testPracticeEntryAndImmediateInPlacePlayback() {
        launch(); tap("settings"); tap("practice"); shot("06-practice-compact-zh")
        XCTAssertFalse(b("practice-save-preset").exists); XCTAssertTrue(b("practice-transport").exists)
        XCTAssertFalse(b("TOUCH FEEDBACK-on").exists)
        tap("practice-gap"); tap("SOUND / SILENCE-on"); tap("practice-transport")
        XCTAssertEqual(b("practice-transport").label, "停止播放"); shot("07-practice-playing-zh")
        tap("close-panel"); XCTAssertTrue(b("practice-gap").exists)
        tap("practice-ramp"); XCTAssertEqual(b("practice-transport").label, "停止播放")
        tap("practice-transport"); tap("close-panel"); tap("close-panel")
        setSwitch("general-haptics", on: false); setSwitch("general-haptics", on: true); shot("08-general-haptics")
    }
    func testDeleteSongNamesAllAffectedSetlists() {
        launch("zh-Hans")
        tap("settings"); tap("settings-setlists"); tap("new-setlist")
        let name = "2026 秋季巡演 · 西雅图不插电加演场"
        app.textViews["setlist-name"].tap(); app.textViews["setlist-name"].typeText(name); swipeKeyboardAway()
        tap("add-song"); tap("import-song-Gossip"); tap("save-setlist"); tap("close-panel")
        tap("settings-songLibrary"); tap("library-start-editing"); tap("library-edit-Gossip")
        tap("editor-delete-song")
        XCTAssertEqual(app.staticTexts["affected-setlist-周六演出"].label, "周六演出")
        XCTAssertEqual(app.staticTexts["affected-setlist-" + name].label, name)
        shot("38-two-affected-setlists")
        tap("取消"); tap("cancel-song")
        XCTAssertTrue(b("library-open-Gossip").exists)

        launch("en", manyLists: true)
        tap("settings"); tap("settings-songLibrary"); tap("library-start-editing"); tap("library-edit-Gossip")
        tap("editor-delete-song")
        let scroll = app.scrollViews["delete-impact-scroll"]
        XCTAssertTrue(scroll.isHittable)
        let confirm = b("confirm-delete-library-song")
        let y = confirm.frame.midY
        let last = app.staticTexts["affected-setlist-Tour 24"]
        for _ in 0..<8 {
            if last.isHittable { break }
            scroll.swipeUp()
        }
        XCTAssertTrue(last.isHittable)
        XCTAssertEqual(confirm.frame.midY, y, accuracy: 1)
        tap("Cancel")
    }
    func testLibraryCreateSearchEditDeleteAndAddNavigation() {
        launch("en"); tap("settings"); tap("settings-songLibrary"); tap("library-new-song")
        app.textFields["song-name"].tap(); app.textFields["song-name"].typeText("Encore"); swipeKeyboardAway()
        tap("save-song"); XCTAssertTrue(app.otherElements["library-row-Encore"].exists)
        let search = app.textFields["song-search"]; search.tap(); search.typeText("Encore"); swipeKeyboardAway()
        XCTAssertFalse(app.otherElements["library-row-Gossip"].exists)
        tap("library-start-editing"); tap("library-edit-Encore"); tap("song-tempo")
        enterTempo("127")
        tap("editor-add-to-setlist"); tap("share-to-Saturday"); tap("membership-done")
        XCTAssertTrue(b("song-tempo").label.contains("127")); saveSharedSong()
        tap("library-edit-Encore")
        let save = b("save-song")
        let cancel = b("cancel-song")
        XCTAssertGreaterThan(save.frame.midX, cancel.frame.midX)
        XCTAssertEqual(save.frame.midY, cancel.frame.midY, accuracy: 1)
        XCTAssertLessThan(save.frame.maxY, app.textFields["song-name"].frame.minY)
        XCTAssertEqual(b("editor-add-to-setlist").label, "Manage setlists")
        XCTAssertTrue(b("editor-delete-song").isHittable)
        XCTAssertGreaterThan(b("editor-delete-song").frame.minY, b("editor-add-to-setlist").frame.maxY)
        shot("51-editor-single-screen")
        tap("editor-delete-song"); shot("15-library-delete-confirmation")
        let dismissRegion = app.otherElements["PopoverDismissRegion"]
        if dismissRegion.exists { dismissRegion.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.1)).tap() }
        else { tap("Cancel") }
        XCTAssertTrue(b("editor-delete-song").exists)
        tap("editor-delete-song"); tap("confirm-delete-library-song")
        XCTAssertFalse(app.otherElements["library-row-Encore"].exists)
        tap("cancel-library"); tap("close-panel"); tap("settings-setlists"); tap("setlist-Saturday")
        XCTAssertFalse(b("song-Encore").exists)
    }
    func testImmediateReorderOnConnectedPhoneWithoutSaving() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Checks the physical drag handle.")
        #else
        app = XCUIApplication()
        app.launch()
        tap("settings"); tap("settings-setlists")
        let lists = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "setlist-"))
        for list in lists.allElementsBoundByIndex where list.isHittable {
            list.tap()
            tap("edit-setlist")
            let handles = app.images.matching(NSPredicate(format: "identifier BEGINSWITH %@", "drag-song-"))
                .allElementsBoundByIndex.filter { $0.isHittable }
            if handles.count >= 2 {
                let position = "song-position-" + handles[0].identifier.dropFirst("drag-song-".count)
                let number = app.staticTexts[position]
                let original = number.label
                handles[0].press(forDuration: 0, thenDragTo: handles[1], withVelocity: .default, thenHoldForDuration: 0)
                settleDrop()
                XCTAssertNotEqual(number.label, original)
                tap("cancel-setlist")
                XCTAssertEqual(number.label, original)
                tap("close-panel"); tap("close-settings")
                return
            }
            tap("cancel-setlist"); tap("choose-setlist")
        }
        throw XCTSkip("Needs two songs in a setlist.")
        #endif
    }
    func testRenameOnConnectedPhoneWithoutSaving() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Checks the actual pencil hit target on the phone.")
        #else
        app = XCUIApplication()
        app.launch()
        tap("settings"); tap("settings-setlists")
        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "setlist-")).allElementsBoundByIndex.first { $0.isHittable }
        let row = try XCTUnwrap(first)
        row.tap()
        let original = app.staticTexts["setlist-title"].label
        tap("edit-setlist")
        b("rename-setlist").coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        let field = app.textViews["setlist-name"]
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
        field.typeText(" Soundcheck")
        XCTAssertEqual(field.value as? String, original + " Soundcheck")
        app.textViews["setlist-name"].typeText("\n")
        XCTAssertEqual(b("rename-setlist").value as? String, original + " Soundcheck")
        tap("cancel-setlist")
        XCTAssertEqual(app.staticTexts["setlist-title"].label, original)
        tap("close-panel"); tap("close-settings")
        #endif
    }
    func testLibraryEditAndSwipeShareEditingAndDeletion() {
        launch("en"); tap("settings"); tap("settings-songLibrary")
        let row = b("library-open-Gossip")
        row.swipeLeft(); tap("swipe-library-delete-Gossip")
        XCTAssertTrue(b("confirm-delete-library-song").exists)
        tap("Cancel")
        tap("library-start-editing")
        XCTAssertTrue(b("library-edit-Gossip").isHittable)
        XCTAssertTrue(b("library-delete-Gossip").isHittable)
        tap("library-delete-Gossip")
        XCTAssertTrue(b("confirm-delete-library-song").exists)
        tap("Cancel")
        XCTAssertTrue(b("library-delete-Gossip").isHittable)
        tap("library-edit-Gossip"); tap("cancel-song")
        XCTAssertTrue(b("library-delete-Gossip").isHittable)
        shot("79-library-shared-actions")
        tap("library-delete-Gossip"); tap("confirm-delete-library-song")
        XCTAssertFalse(b("library-open-Gossip").exists)
        XCTAssertTrue(b("library-delete-男孩别哭").isHittable)
        tap("cancel-library")
        XCTAssertFalse(b("library-open-Gossip").exists)
    }

    func testNewEmptySetlistKeepsAddBesideTheName() {
        launch("en"); tap("mode-menu"); tap("mode-live"); tap("live-tab-setlists"); tap("live-all-setlists"); tap("new-setlist")
        let name = app.textViews["setlist-name"]
        name.typeText("2026 Friday night concert\n")
        XCTAssertLessThan(b("add-song").frame.minY - name.frame.maxY, 40)
        XCTAssertGreaterThan(b("add-song").frame.minY, name.frame.maxY)
        shot("79-new-setlist-add-below-name")
        tap("add-song"); tap("cancel-picking-songs")
        XCTAssertTrue(b("add-song").isHittable)
        tap("save-setlist")
        XCTAssertEqual(app.staticTexts["setlist-empty-message"].label, "0 songs")
        XCTAssertFalse(app.staticTexts["setlist-count"].exists)
        XCTAssertTrue(b("edit-setlist").isHittable)
    }

    func testLibraryRowsReflowWhenEnteringAndLeavingEditMode() {
        launchLongCatalog(); tap("settings"); tap("settings-songLibrary")
        let list = app.collectionViews.firstMatch
        let window = list.frame
        func check(_ index: Int, editing: Bool) {
            let name = String(format: "Track %02d", index)
            let row = app.otherElements["library-row-" + name].firstMatch
            let cell = list.cells.containing(.other, identifier: "library-row-" + name).firstMatch
            XCTAssertTrue(cell.exists)
            XCTAssertLessThanOrEqual(row.frame.maxY, cell.frame.maxY + 1)
            let tag = b("library-setlists-" + name)
            XCTAssertLessThanOrEqual(tag.frame.maxY, cell.frame.maxY + 1)
            XCTAssertGreaterThanOrEqual(tag.frame.minY, cell.frame.minY - 1)
            if editing {
                XCTAssertEqual(b("library-edit-" + name).frame.width, 44, accuracy: 1)
            }
        }
        check(1, editing: false); check(2, editing: false)
        for finish in ["cancel-library", "save-library"] {
            tap("library-start-editing")
            check(1, editing: true); check(2, editing: true)
            let firstCell = list.cells.containing(.other, identifier: "library-row-Track 01").firstMatch
            let secondCell = list.cells.containing(.other, identifier: "library-row-Track 02").firstMatch
            XCTAssertGreaterThanOrEqual(secondCell.frame.minY, app.otherElements["library-row-Track 01"].firstMatch.frame.maxY - 1)
            XCTAssertGreaterThan(firstCell.frame.height, 70)
            shot("79-library-editor-reflow-" + finish)
            tap("library-edit-Track 01"); tap("cancel-song")
            check(1, editing: true)
            revealCatalogRow("library-open-Track 42")
            check(42, editing: true)
            XCTAssertEqual(list.frame, window)
            tap(finish)
            check(42, editing: false)
            for _ in 0..<22 {
                if b("library-open-Track 01").isHittable { break }
                list.swipeDown(velocity: .fast)
            }
            XCTAssertTrue(b("library-open-Track 01").isHittable)
        }
    }

    func testSetlistNameGrowsAndShrinksWithoutOverlappingRows() {
        launch("en"); openList("Saturday"); tap("edit-setlist"); tap("rename-setlist")
        let name = app.textViews["setlist-name"]
        let singleHeight = name.frame.height
        let original = name.value as! String
        let suffix = " 2027 载歌在谷歌手赛 — Friday night with our friends and the longest encore"
        name.typeText(suffix)
        XCTAssertGreaterThan(name.frame.height, singleHeight + 20)
        shot("78-multiline-name-editing")
        app.textViews["setlist-name"].typeText("\n")
        let well = app.otherElements["setlist-name-well"].firstMatch
        XCTAssertGreaterThanOrEqual(b("edit-song-Gossip").frame.minY, well.frame.maxY)
        shot("78-round-list-controls")
        tap("rename-setlist")
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: suffix.count))
        XCTAssertEqual(name.value as? String, original)
        XCTAssertEqual(name.frame.height, singleHeight, accuracy: 1)
        name.typeText("\n")
        tap("cancel-setlist")
        XCTAssertEqual(app.staticTexts["setlist-title"].label, original)

        tap("choose-setlist"); tap("new-setlist")
        let fresh = app.textViews["setlist-name"]
        let freshHeight = fresh.frame.height
        fresh.typeText("2027 载歌在谷歌手赛 — Friday night with our friends and the longest encore")
        XCTAssertGreaterThan(fresh.frame.height, freshHeight + 20)
        fresh.typeText("\n"); tap("save-setlist")
        XCTAssertTrue(b("edit-setlist").isHittable)
    }

    func testRenameByTappingSetlistTitle() {
        launch("en")
        tap("mode-menu"); tap("mode-live"); tap("live-tab-setlists"); tap("live-all-setlists")
        tap("setlist-Saturday"); tap("edit-setlist")
        let title = b("rename-setlist")
        XCTAssertGreaterThan(title.frame.width, 200)
        shot("setlist-title-tap")
        title.tap()
        let name = app.textViews["setlist-name"]
        XCTAssertFalse(b("finish-rename-setlist").exists)
        shot("setlist-title-focused")
        name.typeText(" Rehearsal")
        app.textViews["setlist-name"].typeText("\n")
        XCTAssertEqual(title.value as? String, "Saturday Rehearsal")
        tap("save-setlist")
        XCTAssertTrue(app.staticTexts["Saturday Rehearsal"].firstMatch.waitForExistence(timeout: 3))
    }

    func testSetlistRenameReorderAndDeleteKeepsLibrary() {
        launch("en"); tap("mode-menu"); tap("mode-live"); tap("live-tab-setlists"); tap("live-all-setlists"); tap("setlist-Saturday")
        tap("edit-setlist")
        XCTAssertFalse(b("save-setlist").isEnabled)
        let title = b("rename-setlist")
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        let name = app.textViews["setlist-name"]
        name.typeText(" Rehearsal")
        shot("45-rename-check")
        app.textViews["setlist-name"].typeText("\n")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertEqual(b("rename-setlist").value as? String, "Saturday Rehearsal")
        tap("rename-setlist"); name.typeText("!\n")
        XCTAssertEqual(b("rename-setlist").value as? String, "Saturday Rehearsal!")
        tap("cancel-setlist"); app.alerts.buttons["Discard"].tap()
        XCTAssertEqual(app.staticTexts["setlist-title"].label, "Saturday")
        tap("edit-setlist")
        b("rename-setlist").coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8))
        XCTAssertFalse(b("finish-rename-setlist").exists)
        XCTAssertFalse(b("save-setlist").isEnabled)
        name.typeText("Friday")
        XCTAssertEqual(name.value as? String, "Friday")
        tap("save-setlist"); XCTAssertEqual(app.staticTexts["setlist-title"].label, "Friday")
        tap("edit-setlist")
        XCTAssertTrue(b("add-song").isHittable)
        XCTAssertTrue(b("delete-setlist").isHittable)
        let deleteFrame = b("delete-setlist").frame
        let addFrame = b("add-song").frame
        XCTAssertEqual(deleteFrame.height, addFrame.height, accuracy: 1)
        XCTAssertEqual(deleteFrame.midY, addFrame.midY, accuracy: 1)
        XCTAssertGreaterThanOrEqual(addFrame.minX - deleteFrame.maxX, 16)
        XCTAssertGreaterThan(addFrame.width, deleteFrame.width)
        shot("42-sticky-short-edit")
        tap("delete-setlist"); tap("cancel-catalog-confirmation")
        XCTAssertTrue(b("edit-song-Gossip").exists)
        tap("delete-setlist"); tap("confirm-delete-setlist")
        XCTAssertFalse(b("setlist-Friday").exists)
        tap("close-panel"); tap("live-tab-songs"); tap("live-all-songs"); XCTAssertTrue(b("library-open-Gossip").exists)
    }
    func testPolyrhythmBothSoundsAndSharedPlaybackAcrossPages() {
        launch(); tap("settings"); tap("practice"); tap("practice-polyrhythm")
        tap("polyrhythm-3-2"); tap("practice-transport")
        tap("poly-lane-0"); tap("poly-sound-1"); tap("poly-sound-5")
        XCTAssertTrue(b("poly-sound-5").isSelected); XCTAssertEqual(b("practice-transport").label, "停止播放")
        shot("16-poly-instrument-picker"); tap("close-panel")
        tap("poly-lane-1"); tap("poly-sound-16"); XCTAssertTrue(b("poly-sound-16").isSelected)
        tap("close-panel"); tap("polyrhythm-4-3"); shot("17-poly-two-instruments")
        tap("close-panel"); tap("practice-polyrhythm"); tap("poly-lane-0")
        XCTAssertTrue(b("poly-sound-5").isSelected); tap("close-panel")
        tap("poly-lane-1"); XCTAssertTrue(b("poly-sound-16").isSelected); tap("close-panel")
        tap("polyrhythm-off"); tap("close-panel"); tap("close-panel"); tap("close-settings")
        tap("home-division"); tap("division-count-2"); tap("division-count-3")
        tap("division-patterns"); tap("pattern-family-3"); tap("pattern-3-5"); tap("pattern-3-6")
        XCTAssertTrue(b("pattern-3-6").isSelected); XCTAssertFalse(b("preview-3-5").exists)
        XCTAssertEqual(b("settings-transport").label, "停止播放"); shot("18-pattern-shared-playback")
        tap("settings-transport"); XCTAssertEqual(b("settings-transport").label, "开始播放")
        tap("settings-transport"); tap("close-panel"); tap("home-division")
        XCTAssertTrue(b("division-patterns").isSelected); tap("close-panel"); tap("transport")
    }
    func testFinalVisualStates() {
        launch(); openList("周六演出"); shot("20-setlist-browse-final")
        tap("edit-setlist"); tap("add-song"); shot("21-add-sources-zh-final"); tap("cancel-picking-songs"); tap("cancel-setlist"); tap("close-panel")
        tap("practice"); tap("practice-polyrhythm"); tap("polyrhythm-3-2"); tap("polyrhythm-4-3")
        tap("practice-transport"); XCTAssertTrue(b("polyrhythm-4-3").isSelected); shot("22-poly-selection-final")
        tap("close-panel"); tap("close-panel"); tap("close-settings"); tap("home-division"); tap("division-patterns")
        XCTAssertTrue(b("division-patterns").isSelected); shot("23-pattern-selection-final"); tap("settings-transport")
    }
    func testWonderwallChartCapture() {
        executionTimeAllowance = 600
        app = XCUIApplication()
        app.launchArguments = ["--mode-live", "-AppleLanguages", "(en)"]
        #if targetEnvironment(simulator)
        app.launchArguments += ["--reference", "--light", "--redesign-ui-test"]
        let songName = "Wonderwall"
        #else
        let songName = "Wonderwall · QA " + String(UUID().uuidString.prefix(4))
        #endif
        openWonderwallLibrary()
        tap("library-new-song")
        let name = app.textFields["song-name"]
        name.tap()
        name.typeText(songName + "\n")
        tap("song-chart")
        chooseChartNotation("Chord names")
        tap("chart-tonic-7")
        tap("Done")
        b("chart-duration-full").press(forDuration: 0.7)
        tap("chart-duration-options")
        tap("chart-duration-untimed")
        tap("chart-add-section")
        XCTAssertEqual(b("chart-draft-section").label, "Intro")

        for symbol in ["6m", "1", "5"] { app.buttons["chart-key-" + symbol].tap() }
        openFullChordBuilder()
        let entry = app.textFields["chart-chord-entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 4))
        entry.tap()
        entry.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (entry.value as? String ?? "").count) + "A7sus4")
        XCTAssertEqual(entry.value as? String, "A7sus4")
        entry.typeText("\n")
        XCTAssertTrue(entry.waitForNonExistence(timeout: 4), "A7sus4 should be accepted")
        b("chart-key-27sus4").press(forDuration: 0.7)
        app.buttons["chart-set-shortcut-2"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        tap("chart-pin-27sus4")
        XCTAssertEqual(b("chart-key-27sus4").label, "A7sus4")
        tap("chart-newline")

        let sections = wonderwallSections
        let degree = ["Em": "6m", "G": "1", "D": "5", "A7sus4": "27sus4", "C": "4"]
        let chordKeys = degree.mapValues { app.buttons["chart-key-" + $0] }
        for (index, section) in sections.enumerated() {
            if index > 0 {
                tap("chart-add-section")
                if section.name == "Verse 1" {
                    tap("chart-draft-section")
                    tap("chart-section-more")
                    tap("chart-section-custom")
                    let custom = app.textFields["chart-section-name"]
                    XCTAssertTrue(custom.waitForExistence(timeout: 4))
                    custom.tap()
                    custom.typeText("Verse 1\n")
                } else if b("chart-draft-section").label != section.name {
                    tap("chart-draft-section")
                    let suggestion = "chart-section-add-" + section.choice
                    if b(suggestion).exists {
                        tap(suggestion)
                    } else {
                        tap("chart-section-more")
                        tap("chart-section-list-" + section.choice)
                    }
                }
                XCTAssertEqual(b("chart-draft-section").label, section.name)
            }
            let lines = index == 0 ? Array(section.lines.dropFirst()) : section.lines
            for (row, line) in lines.enumerated() {
                for chord in line.split(separator: " ") { chordKeys[String(chord)]!.tap() }
                if row < lines.count - 1 { app.buttons["chart-newline"].tap() }
            }
            if index == 0 || index == 2 || index == sections.count - 1 { shot("wonderwall-section-\(index)") }
        }
        tap("save-chart")
        tap("chart-cancel")
        tap("save-song")
        verifyWonderwallChart(named: songName)
    }

    private func openWonderwallLibrary() {
        app.launch()
        XCTAssertTrue(app.buttons["live-tab-songs"].waitForExistence(timeout: 12))
        tap("live-tab-songs")
        tap("live-all-songs")
    }

    private var wonderwallSections: [(name: String, choice: String, lines: [String])] {
        // Each string is one chord-bearing line in the supplied chart. Timing and lyrics are omitted.
        let intro = Array(repeating: "Em G D A7sus4", count: 4)
        let chorus = ["C Em G", "Em C Em G", "Em C Em G", "Em C Em G Em"]
        return [
            ("Intro", "Intro", intro),
            ("Verse 1", "Verse", ["Em G", "D A7sus4", "Em G", "D A7sus4", "Em G", "D A7sus4 C D A7sus4 A7sus4"]),
            ("Verse 2", "Verse", ["Em G", "D A7sus4", "Em G", "D A7sus4", "Em G D", "A7sus4 Em G D A7sus4"]),
            ("Pre-chorus", "Pre-chorus", ["C D Em", "C D Em", "C D", "G D Em", "D A7sus4"]),
            ("Chorus", "Chorus", chorus),
            ("Verse 3", "Verse", ["Em G", "D A7sus4", "Em G", "D A7sus4", "Em G", "D A7sus4", "Em G D A7sus4"]),
            ("Pre-chorus 2", "Pre-chorus", ["C D Em", "C D Em", "C D G D Em", "D A7sus4"]),
            ("Chorus 2", "Chorus", chorus + chorus + ["C Em G", "Em C Em G", "Em C Em G", "Em C Em G Em"]),
        ]
    }

    private func openChartEditorFromLive() {
        liveSongTitle.tap()
        tap("song-chart")
    }

    private func verifyWonderwallChart(named songName: String) {
        let sections = wonderwallSections
        let search = app.textFields["song-search"]
        if search.exists {
            search.tap()
            search.typeText(songName)
        }
        revealCatalogRow("library-open-" + songName)
        tap("library-open-" + songName)
        openChartEditorFromLive()
        XCTAssertEqual(b("chart-notation").value as? String, "Chord names")
        let groups = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-group-")).allElementsBoundByIndex
        XCTAssertEqual(groups.count, sections.count)
        var verifiedChordCount = 0
        for (index, section) in sections.enumerated() {
            let group = groups[index]
            let heading = group.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-section-")).firstMatch
            XCTAssertEqual(heading.label, section.name)
            let expected = section.lines.flatMap { $0.split(separator: " ").map { String($0) + ", Untimed" } }
            let chords = group.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-")).allElementsBoundByIndex
            let labels = chords.map(\.label)
            XCTAssertEqual(labels, expected, section.name)
            verifiedChordCount += labels.count
            if index == sections.count - 1 {
                XCTAssertEqual(Set(chords.suffix(5).map { $0.frame.midY }).count, 1, "Final five-chord line stays together")
            }
            if index == 0 {
                for row in 0..<4 {
                    let line = chords[(row * 4)..<(row * 4 + 4)]
                    XCTAssertEqual(Set(line.map { $0.frame.midY }).count, 1, "Intro line \(row + 1)")
                }
                XCTAssertEqual(Set(stride(from: 0, to: chords.count, by: 4).map { chords[$0].frame.midY }).count, 4)
            }
        }
        XCTAssertEqual(verifiedChordCount, 154)
        shot("wonderwall-reopened")
    }

    func testLiveFullChartWithZeroOrOneSection() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launch()
        tap("live-tab-setlists"); tap("live-all-setlists"); tap("setlist-Saturday"); tap("song-Gossip")
        XCTAssertTrue(b("live-chart-layout-large").isSelected)
        XCTAssertEqual(b("live-rail-edit-chart").label, "Add chart")
        tap("live-chart-layout-full")
        XCTAssertFalse(b("live-chart-sections").exists)
        XCTAssertFalse(app.staticTexts["Full chart"].exists)
        shot("empty-full-chart")
        let add = b("live-rail-edit-chart")
        XCTAssertEqual(add.label, "Add chart")
        tap("live-rail-edit-chart")
        XCTAssertTrue(b("save-chart").waitForExistence(timeout: 5))
        tap("chart-cancel")
        XCTAssertEqual(add.label, "Add chart")
        tap("live-rail-edit-chart"); tap("chart-key-1"); tap("save-chart")
        XCTAssertEqual(add.label, "Edit chart")
        XCTAssertTrue(b("live-chart-layout-full").isSelected)
        XCTAssertTrue(app.buttons["live-chart-bar-0"].isHittable)
        XCTAssertFalse(app.staticTexts["Full chart"].exists)
        XCTAssertFalse(b("live-chart-sections").exists)
        shot("single-section-full-chart")
    }

    func testEditChartDirectlyFromLive() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Uses a simulator song fixture")
        #endif
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launch()
        tap("live-tab-setlists"); tap("live-all-setlists"); tap("setlist-Saturday"); tap("song-Gossip")
        XCTAssertEqual(b("performance-tap").frame.midY, b("performance-play").frame.midY, accuracy: 1)
        XCTAssertLessThan(b("performance-next").frame.maxY, b("performance-play").frame.minY)
        let back = b("close-performance")
        XCTAssertGreaterThanOrEqual(back.frame.width, 44)
        XCTAssertEqual(back.frame.height, 44, accuracy: 1)
        XCTAssertTrue(b("live-chart-layout-large").isSelected)
        tap("live-chart-layout-full")
        tap("live-add-chart")
        XCTAssertTrue(b("save-chart").isHittable)
        XCTAssertFalse(b("save-chart").isEnabled)
        let settingsFrame = b("chart-notation").frame
        let titleFrame = app.staticTexts["Edit chord chart"].firstMatch.frame
        shot("chart-header-clean")
        tap("chart-key-1")
        XCTAssertTrue(b("save-chart").isEnabled)
        XCTAssertEqual(b("chart-notation").frame, settingsFrame)
        XCTAssertEqual(app.staticTexts["Edit chord chart"].firstMatch.frame, titleFrame)
        shot("chart-header-changed")
        tap("chart-backspace"); tap("chart-backspace")
        XCTAssertTrue(b("save-chart").isHittable)
        XCTAssertFalse(b("save-chart").isEnabled)
        tap("chart-key-1"); tap("chart-key-4")
        let cells = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-"))
        cells.element(boundBy: 0).tap()
        tap("chart-newline")
        XCTAssertEqual(b("chart-newline").label, "Next chord")
        shot("selected-last-chord")
        tap("chart-newline")
        XCTAssertEqual(b("chart-newline").label, "New line")
        tap("chart-key-5")
        XCTAssertEqual(cells.count, 3)
        XCTAssertEqual(cells.element(boundBy: 1).frame.midY, cells.element(boundBy: 2).frame.midY, accuracy: 1)
        tap("chart-newline"); tap("chart-key-2m")
        XCTAssertGreaterThan(cells.element(boundBy: 3).frame.midY, cells.element(boundBy: 2).frame.midY)
        tap("save-chart")
        XCTAssertTrue(b("live-chart-layout-full").isSelected)
        liveSongTitle.tap()
        XCTAssertTrue(app.staticTexts["Verse"].firstMatch.waitForExistence(timeout: 3))
        tap("song-chart-options")
        shot("chart-options-menu")
        tap("song-menu-edit-chart")
        tap("chart-cancel")
        XCTAssertTrue(b("song-tempo").exists)
        shot("inline-song-chart")
        tap("song-chart")
        tap("chart-key-5")
        tap("save-chart")
        XCTAssertTrue(b("song-chart").isHittable)
        tap("song-chart-options")
        tap("song-delete-chart")
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(b("song-chart-options").exists)
        tap("song-chart-options")
        tap("song-delete-chart")
        app.alerts.buttons["Delete"].tap()
        XCTAssertEqual(b("song-chart").label, "Add chord chart")
        XCTAssertFalse(b("song-chart-options").exists)
        tap("cancel-song")
        app.alerts.buttons["Discard"].tap()
        tap("live-chart-layout-large")
        shot("direct-live-header")
        XCTAssertTrue(app.staticTexts["performance-position"].exists)
        liveSongTitle.press(forDuration: 1); tap("performance-edit-chart")
        tap("chart-cancel")
        tap("performance-play")
        tap("live-chart-layout-full")
        tap("live-chart-layout-large")
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        tap("live-rail-edit-chart")
        XCTAssertTrue(b("save-chart").waitForExistence(timeout: 5))
        tap("chart-key-1")
        tap("save-chart")
        XCTAssertTrue(b("performance-play").isHittable)
        let running = b("performance-play").label
        XCTAssertEqual(running, "Stop metronome")
        tap("live-rail-edit-chart")
        XCTAssertTrue(b("save-chart").waitForExistence(timeout: 5))
        XCTAssertTrue(b("chart-key-1").isHittable)
        shot("direct-chart-header")
        tap("chart-key-5")
        tap("chart-cancel")
        app.alerts.buttons["Discard"].tap()
        XCTAssertTrue(b("save-chart").waitForNonExistence(timeout: 5))
        XCTAssertTrue(back.waitForExistence(timeout: 3))
        XCTAssertTrue(back.isHittable)
        tap("performance-play")
    }

    private func chooseChartNotation(_ name: String) {
        if !b("chart-notation").isSelected { tap("chart-notation") }
        tap(name == "Numbers" ? "chart-notation-numbers" : "chart-notation-names")
    }

    func testNotationMenuPreservesSelectedChord() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        tap("library-new-song")
        let title = app.textFields["song-name"]
        title.tap()
        title.typeText("Sea rising\n")
        tap("song-chart")
        chooseChartNotation("Chord names")
        tap("chart-tonic-2"); tap("chart-key-done")
        tap("chart-notation")
        tap("chart-duration-half")
        tap("chart-key-1"); tap("chart-key-4")
        tap("chart-duration-full")
        tap("chart-key-5"); tap("chart-key-6m")
        tap("chart-newline"); tap("chart-key-2m")
        let cells = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-"))
        if b("chart-notation").isSelected { tap("chart-notation") }
        cells.element(boundBy: 0).tap()
        chooseChartNotation("Numbers")
        tap("chart-notation")
        XCTAssertEqual(b("chart-key-1").label, "1")
        XCTAssertEqual(b("chart-newline").label, "Next chord")
        chooseChartNotation("Chord names")
        XCTAssertTrue(cells.element(boundBy: 0).label.hasPrefix("D"))
        XCTAssertTrue(b("chart-notation-names").label.contains("Bm"))
        let medium = app.buttons["chart-size-M"]
        tap("chart-size-XL")
        XCTAssertTrue(b("chart-size-XL").isSelected)
        tap("chart-size-L")
        XCTAssertTrue(b("chart-size-L").isSelected)
        XCTAssertTrue(medium.label.contains("Default"))
        app.buttons["chart-bars-2"].tap()
        let first = cells.element(boundBy: 0).frame
        let second = cells.element(boundBy: 1).frame
        XCTAssertLessThan(first.midY, second.maxY)
        XCTAssertGreaterThan(first.midY, second.minY)
        XCTAssertLessThan(first.midX, second.midX)
        XCTAssertGreaterThan(cells.element(boundBy: 3).frame.midY, cells.element(boundBy: 2).frame.midY)
        XCTAssertGreaterThan(cells.element(boundBy: 4).frame.midY, cells.element(boundBy: 3).frame.midY)
        app.buttons["chart-barlines-on"].tap()
        shot("chart-display-panel")
        tap("chart-notation")
        XCTAssertFalse(medium.exists)
        tap("chart-notation")
        XCTAssertTrue(app.buttons["chart-bars-2"].isSelected)
        app.buttons["chart-bars-0"].tap()
        app.buttons["chart-barlines-off"].tap()
        XCTAssertTrue(b("chart-size-L").isSelected)
        medium.tap()
        XCTAssertTrue(medium.isSelected)
        XCTAssertGreaterThan(app.buttons["chart-notation-numbers"].frame.minY, app.staticTexts["chart-title"].frame.maxY)
        XCTAssertEqual(b("chart-notation").frame.midY, b("chart-key").frame.midY, accuracy: 2)
        XCTAssertTrue(b("chart-scope-song").isSelected)
        for id in ["chart-notation-numbers", "chart-size-M", "chart-bars-0", "chart-barlines-off", "chart-scope-song"] {
            XCTAssertTrue(b(id).label.contains("Default"), id)
        }
        XCTAssertTrue(app.buttons["chart-barlines-off"].isSelected)
        XCTAssertEqual(b("chart-bars-0").frame.width, b("chart-bars-2").frame.width, accuracy: 1)
        XCTAssertEqual(b("chart-bars-2").frame.width, b("chart-bars-4").frame.width, accuracy: 1)
        shot("chart-display-fit-width")
        tap("chart-scope-all")
        XCTAssertTrue(app.staticTexts["Apply these settings to all songs?"].exists)
        shot("chart-display-confirm")
        app.buttons["chart-display-cancel-all"].tap()
        tap("chart-scope-all")
        app.buttons["Apply"].tap()
        XCTAssertTrue(b("chart-scope-all").isSelected)
        tap("chart-size-L")
        XCTAssertTrue(b("chart-size-L").isSelected)
        tap("chart-notation")
        XCTAssertFalse(medium.exists)
        tap("chart-notation")
        XCTAssertTrue(b("chart-scope-song").isSelected)
        app.scrollViews["chart-paper"].coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.04)).tap()
        XCTAssertFalse(medium.exists)
        shot("notation-metadata")
    }

    func testChartDisplayDuringLivePlayback() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launch()
        tap("live-tab-songs")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "live-song-")).firstMatch.tap()
        tap("performance-play")
        openChartEditorFromLive()
        tap("chart-notation")
        tap("chart-bars-4")
        tap("chart-bars-2")
        tap("chart-notation")
        tap("chart-notation")
        XCTAssertTrue(b("chart-bars-2").isSelected)
        tap("chart-notation")
        tap("chart-cancel"); tap("cancel-song")
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
    }

    func testChordChartEditingKeepsLivePlayback() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launch()
        XCTAssertTrue(b("live-tab-songs").waitForExistence(timeout: 8))
        tap("live-tab-songs")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "live-song-")).firstMatch.tap()
        tap("performance-play")
        openChartEditorFromLive()

        XCTAssertEqual(b("chart-empty-add").label, b("chart-add-section").label)
        XCTAssertEqual(b("chart-notation").value as? String, "Numbers")
        shot("chart-17e-empty")
        chooseChartNotation("Chord names")
        XCTAssertTrue(b("chart-tonic-0").waitForExistence(timeout: 4))
        tap("chart-tonic-0")
        tap("Done")
        XCTAssertEqual(b("chart-notation").value as? String, "Chord names")
        tap("chart-notation")
        XCTAssertEqual(b("chart-key-1").label, "C")
        chooseChartNotation("Numbers")
        XCTAssertEqual(b("chart-notation").value as? String, "Numbers")
        tap("chart-notation")
        XCTAssertEqual(b("chart-key-1").label, "1")
        tap("chart-add-section")
        XCTAssertEqual(b("chart-draft-section").label, "Intro")
        XCTAssertTrue(b("chart-key-1").value as? String == "Suggested chord")
        tap("chart-key-1")
        XCTAssertFalse(b("chart-draft-section").exists)
        tap("chart-key-6m")
        let firstSix = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "chart-chord-", "6m,")).firstMatch
        XCTAssertTrue(firstSix.isHittable)
        firstSix.tap()
        b("chart-duration-full").press(forDuration: 0.7)
        tap("chart-duration-options")
        app.buttons["Split in half"].tap()
        tap("chart-key-3m")
        tap("chart-key-6m")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "chart-chord-", "3m, 2 beats")).firstMatch.exists)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "chart-chord-", "6m, 2 beats")).firstMatch.exists)
        tap("chart-newline")
        tap("chart-newline")
        tap("chart-duration-full")
        tap("chart-key-4")
        openFullChordBuilder()
        let chordEntry = app.textFields["chart-chord-entry"]
        XCTAssertTrue(chordEntry.waitForExistence(timeout: 5))
        chordEntry.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        chordEntry.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (chordEntry.value as? String ?? "").count) + "b7maj7/3")
        shot("chart-17e-composer")
        XCTAssertEqual(chordEntry.value as? String, "b7maj7/3")
        chordEntry.typeText("\n")
        XCTAssertTrue(chordEntry.waitForNonExistence(timeout: 4))
        b("chart-key-b7maj7/3").press(forDuration: 0.7)
        app.buttons["chart-set-shortcut-7"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        tap("chart-pin-b7maj7/3")
        let longKey = b("chart-key-b7maj7/3")
        XCTAssertTrue(longKey.isHittable)
        XCTAssertEqual(longKey.frame.midY, b("chart-key-1").frame.midY, accuracy: 1)

        tap("chart-add-section")
        XCTAssertEqual(b("chart-draft-section").label, "Verse")
        XCTAssertFalse(b("chart-section-add-Chorus").exists)
        tap("chart-draft-section")
        XCTAssertEqual(b("chart-section-add-Chorus").value as? String, "Suggestion 1")
        XCTAssertTrue(b("chart-section-add-Interlude").exists)
        XCTAssertFalse(b("chart-section-add-Bridge").exists)
        shot("chart-17e-inline-section")
        tap("chart-section-more")
        XCTAssertTrue(b("chart-section-list-Bridge").waitForExistence(timeout: 4))
        tap("chart-section-list-Bridge")
        XCTAssertEqual(b("chart-draft-section").label, "Bridge")
        tap("chart-backspace")
        XCTAssertFalse(b("chart-draft-section").exists)
        tap("chart-add-section")
        tap("chart-draft-section")
        tap("chart-section-add-Chorus")
        tap("chart-key-1")
        let chorus = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "chart-section-", "Chorus")).firstMatch
        XCTAssertTrue(chorus.isHittable)
        chorus.tap()
        tap("Key")
        tap("chart-tonic-2")
        tap("Done")
        XCTAssertEqual(b("chart-key-mark").label, "→ D")
        shot("chart-17e-editing")

        tap("save-chart")
        tap("chart-cancel")
        saveSharedSong()
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        openChartEditorFromLive()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "chart-chord-", "b7maj7/3,")).firstMatch.exists)
        XCTAssertEqual(app.staticTexts["chart-key-mark"].label, "→ D")
        tap("edit-chart")
        tap("chart-key-5")
        tap("chart-cancel")
        app.alerts.buttons["Discard"].tap()
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "chart-chord-", "5,")).firstMatch.exists)
        tap("chart-cancel")
        tap("cancel-song")
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        tap("performance-play")
    }
    func testChartReadingAndSectionTimingControls() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        tap("library-new-song")
        let name = app.textFields["song-name"]
        name.tap(); name.typeText("Soundcheck\n")
        tap("song-chart")
        XCTAssertTrue(app.staticTexts["New section"].exists)
        tap("chart-cancel")
        XCTAssertFalse(b("chart-empty-add").exists)
        XCTAssertFalse(b("chart-add-section").exists)
        chooseChartNotation("Chord names"); tap("chart-tonic-0"); tap("chart-key-done")
        XCTAssertTrue(b("edit-chart").exists)
        tap("edit-chart")
        XCTAssertEqual(b("chart-notation").value as? String, "Numbers")
        tap("chart-empty-add")
        tap("chart-key-1")
        openFullChordBuilder()
        XCTAssertTrue(app.textFields["chart-chord-entry"].exists)
        tap("chart-apply-chord")
        let section = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-section-")).firstMatch
        section.tap(); tap("chart-section-timing")
        let title = app.staticTexts["chart-timing-title"]
        XCTAssertEqual(title.label, "Tempo and meter")
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 1)
        let tempo = app.switches["chart-section-bpm-override"]
        let meter = app.switches["chart-section-meter-override"]
        XCTAssertLessThanOrEqual(meter.frame.maxX, b("chart-section-timing-done").frame.maxX - 5)
        tempo.tap(); meter.tap()
        shot("timing-controls")
        tap("chart-timing-cancel")
        section.tap(); tap("chart-section-timing")
        XCTAssertEqual(tempo.value as? String, "0")
        XCTAssertEqual(meter.value as? String, "0")
        meter.tap(); tap("chart-section-timing-done")
        section.tap(); tap("chart-section-timing")
        XCTAssertEqual(meter.value as? String, "1")
        tap("chart-timing-cancel"); tap("save-chart")
        XCTAssertFalse(section.exists)
        XCTAssertTrue(app.staticTexts["Intro · 4/4"].exists)
        shot("reading-controls")
    }

    func testChartKeyHeaderCancelsAndConfirms() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        tap("library-new-song")
        let name = app.textFields["song-name"]
        name.tap(); name.typeText("Sea rising\n")
        tap("song-chart")
        chooseChartNotation("Chord names")
        let cancel = b("chart-key-cancel")
        let done = b("chart-key-done")
        let title = app.staticTexts["chart-key-title"]
        XCTAssertEqual(title.label, "Key")
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 1)
        XCTAssertEqual(cancel.frame.midY, done.frame.midY, accuracy: 1)
        XCTAssertLessThan(cancel.frame.midX, title.frame.midX)
        XCTAssertGreaterThan(done.frame.midX, title.frame.midX)
        XCTAssertFalse(done.isEnabled)
        tap("chart-tonic-2")
        tap("chart-key-cancel")
        XCTAssertEqual(b("chart-notation").value as? String, "Numbers")
        chooseChartNotation("Chord names")
        XCTAssertFalse(done.isEnabled)
        tap("chart-tonic-0")
        shot("chart-key-header")
        tap("chart-key-done")
        XCTAssertEqual(b("chart-notation").value as? String, "Chord names")
        XCTAssertEqual(b("chart-key-1").label, "C")
        tap("chart-key-1")
        let chord = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-")).firstMatch
        chord.tap()
        chord.press(forDuration: 0.7); app.buttons["Key from here"].tap()
        XCTAssertEqual(title.label, "Key from here")
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 1)
        tap("chart-tonic-7"); tap("chart-key-cancel")
        XCTAssertFalse(b("chart-key-mark").exists)
    }

    func testChartCapoModulationAndStableShortcuts() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        tap("library-new-song")
        let name = app.textFields["song-name"]
        name.tap()
        name.typeText("Every Breath You Take\n")
        tap("song-chart")
        tap("chart-key")
        tap("chart-tonic-8")
        tap("chart-capo-picker")
        tap("chart-capo-1")
        tap("chart-key-done")
        XCTAssertTrue(b("chart-capo-shapes").isSelected)
        XCTAssertEqual(b("chart-key-1").label, "G")

        tap("chart-add-section")
        for degree in ["1", "6m", "4", "5", "1"] { tap("chart-key-" + degree) }
        tap("chart-capo-concert")
        XCTAssertEqual(b("chart-key-1").label, "Ab")
        tap("chart-capo-shapes")
        chooseChartNotation("Numbers")
        XCTAssertTrue(b("chart-key-1").label == "1")
        tap("chart-capo-shapes")
        tap("chart-add-section")
        tap("chart-draft-section")
        tap("chart-section-more")
        tap("chart-section-list-Bridge")
        b("chart-key-6m").press(forDuration: 0.7)
        tap("chart-variant-b6")
        XCTAssertEqual(b("chart-key-6m").label, "Em")
        b("chart-key-7").press(forDuration: 0.7)
        tap("chart-variant-b7")
        tap("chart-key-1")
        shot("chart-bridge-with-capo")

        func chord(_ label: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "chart-chord-", label + ",")).firstMatch
        }

        let bridgeF = chord("F")
        XCTAssertTrue(bridgeF.isHittable)
        bridgeF.press(forDuration: 0.7)
        tap("Key from here")
        tap("chart-tonic-10")
        let transpose = app.switches["chart-transpose"]
        XCTAssertTrue(transpose.isHittable)
        transpose.tap()
        XCTAssertTrue(app.staticTexts["chart-transpose-preview"].exists)
        transpose.tap()
        tap("chart-key-done")
        XCTAssertTrue(bridgeF.isHittable, "A key marker must preserve the sounding chord by default")
        XCTAssertEqual(b("chart-key-mark").label, "→ B♭")
        shot("chart-inline-modulation")

        tap("chart-add-section")
        tap("chart-key-1")
        XCTAssertTrue(chord("A").exists, "The next section inherits the new key at capo one")
        chord("A").tap()
        chord("A").press(forDuration: 0.7); app.buttons["Key from here"].tap()
        tap("chart-tonic-8")
        tap("chart-mode")
        tap("chart-mode-Dorian")
        tap("chart-key-done")
        XCTAssertTrue(chord("A").exists)
        XCTAssertEqual(b("chart-key-4").label, "C")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "chart-key-mark", "→ A♭ Dorian")).firstMatch.exists)
        tap("save-chart")
        tap("chart-cancel")
        tap("save-song")
        revealCatalogRow("library-open-Every Breath You Take")
        tap("library-open-Every Breath You Take")
        openChartEditorFromLive()
        XCTAssertTrue(b("chart-capo-shapes").isSelected)
        XCTAssertTrue(chord("F").exists)
        shot("chart-capo-reopened")
    }

    func testEveryBreathYouTakeChartWithCapo() {
        executionTimeAllowance = 600
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        tap("library-new-song")
        let name = app.textFields["song-name"]
        name.tap()
        name.typeText("Every Breath You Take\n")
        tap("song-chart")
        tap("chart-key")
        tap("chart-tonic-8")
        tap("chart-capo-picker")
        tap("chart-capo-1")
        tap("chart-key-done")
        b("chart-duration-full").press(forDuration: 0.7)
        tap("chart-duration-options")
        tap("chart-duration-untimed")

        let arrangement = [
            ("Intro", ["G Em C D G"]),
            ("Verse", ["G Em C D G", "G Em C D G"]),
            ("Chorus", ["C G", "A7 A D", "G Em C D G"]),
            ("Bridge", ["Eb F", "Eb F", "Eb G"]),
            ("Instrumental", ["Em C D Em", "G Em C D G"]),
            ("Chorus 2", ["C G", "A7 A D", "G Em C D G", "C D G"] + Array(repeating: "G Em C", count: 7))
        ]
        let standard = ["G": "1", "Em": "6m", "C": "4", "D": "5"]
        let variants = ["A7": ("2m", "27"), "A": ("2m", "2"), "Eb": ("6m", "b6"), "F": ("7", "b7")]
        for (section, lines) in arrangement {
            tap("chart-add-section")
            if b("chart-draft-section").label != section {
                let kind = section == "Chorus 2" ? "Chorus" : section
                tap("chart-draft-section")
                let suggestion = "chart-section-add-" + kind
                if b(suggestion).exists { tap(suggestion) }
                else {
                    tap("chart-section-more"); tap("chart-section-list-" + kind)
                }
            }
            XCTAssertEqual(b("chart-draft-section").label, section)
            for (index, line) in lines.enumerated() {
                for token in line.split(separator: " ").map(String.init) {
                    if let degree = standard[token] { app.buttons["chart-key-" + degree].tap() }
                    else if let (degree, variant) = variants[token] {
                        app.buttons["chart-key-" + degree].press(forDuration: 0.7)
                        tap("chart-variant-" + variant)
                    } else { XCTFail("Missing chord " + token) }
                }
                if index < lines.count - 1 { app.buttons["chart-newline"].tap() }
            }
            if section == "Bridge" { shot("chart-every-breath-bridge") }
        }
        tap("save-chart"); tap("chart-cancel"); tap("save-song")
        revealCatalogRow("library-open-Every Breath You Take")
        tap("library-open-Every Breath You Take"); openChartEditorFromLive()
        XCTAssertTrue(b("chart-capo-shapes").isSelected)
        let groups = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-group-")).allElementsBoundByIndex
        XCTAssertEqual(groups.count, arrangement.count)
        var count = 0
        for (group, (section, lines)) in zip(groups, arrangement) {
            let heading = group.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-section-")).firstMatch
            XCTAssertEqual(heading.label, section)
            let chords = group.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-")).allElementsBoundByIndex
            XCTAssertEqual(chords.map(\.label), lines.flatMap { $0.split(separator: " ").map { String($0) + ", Untimed" } })
            count += chords.count
        }
        XCTAssertEqual(count, 74)
        shot("chart-every-breath-reopened")
    }

    func testLiveChartJourneyFromSongEditor() throws {
        #if targetEnvironment(simulator)
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        tap("library-new-song")
        let name = app.textFields["song-name"]
        name.tap(); name.typeText("Stage walkthrough\n")
        tap("song-chart")
        tap("chart-add-section")
        tap("chart-duration-full")
        for degree in ["1", "4", "5", "6m", "1"] {
            tap("chart-key-\(degree)")
        }
        tap("chart-newline")
        for degree in ["4", "5", "6m", "1"] {
            tap("chart-key-\(degree)")
        }
        let writtenChords = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-"))
            .allElementsBoundByIndex
        guard writtenChords.count == 9 else {
            XCTFail("Expected nine written chords, found \(writtenChords.count)")
            return
        }
        let paper = app.scrollViews["chart-paper"]
        let editorFrames = writtenChords.map(\.frame)
        let writtenRowPositions = editorFrames.map(\.midY).sorted()
        XCTAssertEqual(writtenRowPositions[0], writtenRowPositions[3], accuracy: 1)
        XCTAssertGreaterThan(writtenRowPositions[4], writtenRowPositions[3])
        XCTAssertGreaterThan(writtenRowPositions[5], writtenRowPositions[4])
        XCTAssertEqual(writtenRowPositions[5], writtenRowPositions[8], accuracy: 1)
        for frame in editorFrames {
            XCTAssertGreaterThanOrEqual(frame.minX, paper.frame.minX + 19)
            XCTAssertLessThanOrEqual(frame.maxX, paper.frame.maxX - 19)
        }
        paper.swipeLeft()
        XCTAssertEqual(writtenChords.map(\.frame), editorFrames)
        shot("chord-paper-vertical-only")
        tap("save-chart")
        tap("chart-cancel")
        tap("save-song")
        revealCatalogRow("library-open-Stage walkthrough")
        tap("library-open-Stage walkthrough")
        tap("live-chart-layout-large")
        XCTAssertTrue(b("live-chart-layout-large").isSelected)
        let largeKey = b("live-chart-layout-large")
        let chartKey = b("live-chart-layout-full")
        XCTAssertEqual(largeKey.label, "Play along")
        XCTAssertEqual(chartKey.label, "Full chart")
        XCTAssertEqual(largeKey.frame.width, chartKey.frame.width, accuracy: 0.5)
        XCTAssertEqual(largeKey.frame.height, chartKey.frame.height, accuracy: 0.5)
        XCTAssertTrue(app.staticTexts["live-chart-next-chord"].exists)
        tap("live-chart-layout-full")
        XCTAssertTrue(b("live-chart-layout-full").isSelected)
        XCTAssertTrue(app.scrollViews["live-chart-paper"].exists)
        let stage = app.descendants(matching: .any)["live-chart-stage"]
        XCTAssertEqual(stage.frame.minX, b("performance-tap").frame.minX, accuracy: 1)
        XCTAssertEqual(stage.frame.maxX, b("performance-play").frame.maxX, accuracy: 1)
        let livePaper = app.scrollViews["live-chart-paper"]
        let liveBars = (0..<9).map { app.buttons["live-chart-bar-\($0)"] }
        let liveFrames = liveBars.map(\.frame)
        XCTAssertEqual(liveFrames[0].midY, liveFrames[3].midY, accuracy: 1)
        XCTAssertGreaterThan(liveFrames[4].midY, liveFrames[3].midY)
        XCTAssertGreaterThan(liveFrames[5].midY, liveFrames[4].midY)
        XCTAssertEqual(liveFrames[5].midY, liveFrames[8].midY, accuracy: 1)
        XCTAssertEqual(liveFrames[5].minX, liveFrames[0].minX, accuracy: 1)
        XCTAssertGreaterThan(liveFrames[5].midY - liveFrames[4].midY, liveFrames[4].midY - liveFrames[3].midY)
        for bar in liveFrames {
            XCTAssertGreaterThanOrEqual(bar.minX, livePaper.frame.minX - 0.5)
            XCTAssertLessThanOrEqual(bar.maxX, livePaper.frame.maxX + 0.5)
        }
        livePaper.swipeLeft()
        XCTAssertEqual(liveBars.map(\.frame), liveFrames)
        tap("live-chart-layout-large")
        XCTAssertTrue(largeKey.isSelected)
        tap("performance-play")
        shot("live-follow-playing")
        tap("live-chart-layout-full")
        XCTAssertTrue(app.scrollViews["live-chart-paper"].exists)
        app.buttons["live-chart-bar-1"].tap()
        app.buttons["live-chart-return"].tap()
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        shot("chart-live-journey-editor")
        tap("live-chart-layout-large")
        tap("live-chart-layout-full")
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        tap("performance-play")
        liveSongTitle.tap()
        app.buttons["song-chart"].tap()
        XCTAssertTrue(app.staticTexts["chart-title"].exists)
        app.buttons["chart-cancel"].tap()
        app.buttons["cancel-song"].tap()
        #else
        throw XCTSkip("Uses a simulator-only song library.")
        #endif
    }

    func testLongSongEditorBottomMargin() throws {
        #if targetEnvironment(simulator)
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--live-chart-journey",
                               "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        revealCatalogRow("library-open-Long chart rehearsal")
        tap("library-open-Long chart rehearsal")
        liveSongTitle.tap()
        let scroll = app.scrollViews.firstMatch
        let headings = [
            app.staticTexts["song-group-Song name"],
            b("song-details-setup"),
            app.staticTexts["song-group-Chord chart"],
            app.staticTexts["song-group-Notes"]
        ]
        for heading in headings {
            XCTAssertTrue(heading.isHittable)
            XCTAssertLessThanOrEqual(heading.frame.maxY, scroll.frame.maxY + 1)
        }
        shot("song-editor-first-screen")
        let preview = app.scrollViews["song-chart-preview"]
        XCTAssertLessThanOrEqual(preview.frame.height, 141)
        XCTAssertLessThan(preview.frame.maxY, app.staticTexts["song-group-Notes"].frame.minY)
        let notes = app.staticTexts["song-group-Notes"]
        let notesPosition = notes.frame.minY
        let previewPosition = preview.frame.minY
        let start = preview.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82))
        let end = preview.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18))
        start.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertEqual(notes.frame.minY, notesPosition, accuracy: 2)
        XCTAssertEqual(preview.frame.minY, previewPosition, accuracy: 2)
        XCTAssertFalse(b("chart-notation").exists)
        shot("song-editor-chart-scrolled")
        preview.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(b("chart-notation").waitForExistence(timeout: 4))
        #else
        throw XCTSkip("Uses a simulator song fixture")
        #endif
    }

    func testPaperCornerStaysAccessibleWhileScrolling() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--live-chart-journey",
                               "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        revealCatalogRow("library-open-Long chart rehearsal")
        tap("library-open-Long chart rehearsal")
        tap("live-chart-layout-large")
        let key = app.staticTexts["live-chart-key"]
        XCTAssertEqual(key.label, "Key C")
        XCTAssertEqual(key.frame.midY, app.staticTexts["performance-meter"].frame.midY, accuracy: 2)
        shot("live-clean-metadata")
        liveSongTitle.press(forDuration: 1); tap("performance-edit-chart")
        let corner = b("chart-notation")
        let position = corner.frame
        XCTAssertGreaterThanOrEqual(position.width, 44)
        XCTAssertGreaterThanOrEqual(position.height, 44 - 0.001)
        XCTAssertEqual(position.midY, b("chart-key").frame.midY, accuracy: 1)
        XCTAssertLessThan(position.maxY, b("chart-backspace").frame.minY)
        app.scrollViews["chart-paper"].swipeUp()
        XCTAssertEqual(corner.frame, position)
        corner.tap()
        XCTAssertTrue(app.buttons["chart-size-M"].isHittable)
        XCTAssertEqual(corner.frame, position)
        shot("shallow-notch-on-long-chart")
        corner.tap()
        XCTAssertFalse(app.buttons["chart-size-M"].exists)
        shot("curl-on-long-chart")
    }

    func testLiveChartScrollsFromSelectedMeasure() throws {
        #if targetEnvironment(simulator)
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--live-chart-journey",
                               "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        revealCatalogRow("library-open-Long chart rehearsal")
        tap("library-open-Long chart rehearsal")
        tap("live-chart-layout-full")
        let paper = app.scrollViews["live-chart-paper"]
        XCTAssertFalse(app.staticTexts["Full chart"].exists)
        XCTAssertFalse(app.staticTexts["Sections"].exists)
        shot("full-chart-section-navigation")
        let measure = app.buttons["live-chart-bar-7"]
        let start = measure.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        XCTAssertTrue(paper.frame.contains(start.screenPoint))
        start.tap()
        XCTAssertTrue(measure.isSelected)
        let before = measure.frame.midY
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -140)))
        XCTAssertLessThan(measure.frame.midY, before - 65, "A vertical drag starting on the selected bar scrolls the paper")
        XCTAssertTrue(measure.isSelected)
        shot("chart-browse-selected")
        app.buttons.matching(identifier: "live-chart-sections").allElementsBoundByIndex.first(where: { $0.isHittable })!.tap()
        app.scrollViews["live-chart-section-list"].swipeUp()
        app.buttons["live-chart-section-14"].tap()
        let outro = app.buttons["live-chart-bar-35"]
        XCTAssertTrue(outro.waitForExistence(timeout: 4))
        XCTAssertTrue(paper.frame.intersects(outro.frame))
        XCTAssertFalse(app.buttons["live-chart-continue"].exists)
        outro.tap()
        XCTAssertTrue(outro.isSelected)
        outro.tap()
        XCTAssertFalse(outro.isSelected)
        outro.tap()
        app.buttons["live-chart-continue"].tap()
        XCTAssertEqual(app.staticTexts["live-chart-status"].label, "Start here on play")
        tap("performance-play")
        tap("live-chart-layout-large")
        XCTAssertTrue(app.staticTexts["Outro"].exists)
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        tap("performance-play")
        #else
        throw XCTSkip("Uses a simulator-only song library.")
        #endif
    }


    func testPerformanceInlineNotePreview() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--live-chart-journey", "--mode-live", "-AppleLanguages", "(en)"]
        app.launch()
        tap("live-tab-setlists"); tap("live-all-setlists"); tap("setlist-Follow rehearsal"); tap("song-Notes only")
        tap("view-song-notes")
        let preview = app.staticTexts["inline-song-note"]
        XCTAssertEqual(preview.label, "Capo 2.")
        XCTAssertGreaterThan(preview.frame.minY, app.staticTexts["performance-tempo"].frame.midY)
        XCTAssertGreaterThanOrEqual(preview.frame.minY, b("live-chart-layout-large").frame.maxY - 1)
        tap("live-chart-layout-full")
        XCTAssertTrue(preview.isHittable)
        tap("live-chart-layout-large")
        shot("inline-performance-note")
        tap("performance-play"); tap("live-tools-toggle")
        XCTAssertFalse(b("view-song-notes").exists)
        tap("live-tools-toggle")
        XCTAssertEqual(preview.label, "Capo 2.")
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        tap("performance-previous")
        XCTAssertEqual(liveSongTitle.label, "Live chart rehearsal")
        XCTAssertLessThan(liveSongTitle.frame.height, 42)
        let picker = b("live-chart-layout-full")
        let y = picker.frame.minY
        tap("live-chart-layout-full")
        XCTAssertEqual(picker.frame.minY, y, accuracy: 1)
        tap("view-song-notes")
        XCTAssertEqual(preview.label, "Watch the ending.")
        let grip = b("live-tools-toggle")
        let notes = b("view-song-notes")
        XCTAssertGreaterThanOrEqual(grip.frame.minY - notes.frame.maxY, 3)
        let notesBottom = notes.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92))
        notesBottom.tap()
        XCTAssertFalse(preview.exists)
        XCTAssertTrue(picker.isHittable)
        notesBottom.tap()
        XCTAssertTrue(preview.isHittable)
        let gripTop = grip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
        gripTop.withOffset(CGVector(dx: 56, dy: 34)).tap()
        XCTAssertFalse(picker.exists)
        XCTAssertTrue(preview.isHittable)
        gripTop.withOffset(CGVector(dx: -54, dy: 19)).tap()
        XCTAssertTrue(picker.isSelected)
        gripTop.withOffset(CGVector(dx: -56, dy: 34)).tap()
        XCTAssertFalse(picker.exists)
        tap("live-tools-toggle")
        XCTAssertTrue(picker.isSelected)
        shot("full-short-note")
        func slide(_ element: XCUIElement, x: CGFloat, dx: CGFloat = 0, dy: CGFloat = 0) {
            let start = element.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5))
            let end = start.withOffset(CGVector(dx: dx, dy: dy))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        slide(grip, x: 0.68, dy: -24)
        XCTAssertTrue(preview.isHittable)
        XCTAssertFalse(picker.exists)
        shot("full-folded-note")
        slide(grip, x: 0.32, dy: 24)
        XCTAssertTrue(picker.isSelected)
        slide(picker, x: 0.5, dx: -24)
        let follow = b("live-chart-layout-large")
        XCTAssertTrue(follow.isSelected)
        slide(follow, x: 0.5, dx: 24)
        XCTAssertTrue(picker.isSelected)
        app.scrollViews["live-chart-paper"].swipeUp()
        XCTAssertTrue(grip.exists && picker.exists)
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        tap("view-song-notes")
        XCTAssertFalse(preview.exists)
        shot("full-open-tools")
        tap("live-rail-edit-chart")
        XCTAssertTrue(b("save-chart").waitForExistence(timeout: 5))
        tap("chart-cancel")

    }

    func testLiveChartDarkSetlistKeepsPlayingWhileBrowsing() throws {
        #if targetEnvironment(simulator)
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--dark", "--redesign-ui-test", "--live-chart-journey",
                               "--mode-live", "-AppleLanguages", "(en)"]
        app.launch()
        tap("live-tab-setlists")
        tap("live-all-setlists")
        tap("setlist-Follow rehearsal")
        tap("song-Long chart rehearsal")
        let notesKey = b("view-song-notes")
        XCTAssertGreaterThan(notesKey.frame.minY, app.staticTexts["performance-tempo"].frame.midY)
        tap("live-chart-layout-full")
        let follow = b("live-chart-return")
        app.buttons["live-chart-bar-0"].tap()
        XCTAssertEqual(follow.label, "Back to live")
        XCTAssertEqual(follow.frame.width, 44, accuracy: 1)
        follow.tap()
        XCTAssertFalse(follow.exists)
        tap("performance-play")
        app.buttons["live-chart-bar-2"].tap()
        follow.tap()
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        app.buttons.matching(identifier: "live-chart-sections").allElementsBoundByIndex.first(where: { $0.isHittable })!.tap()
        app.scrollViews["live-chart-section-list"].swipeUp()
        app.buttons["live-chart-section-14"].tap()
        let outro = app.buttons["live-chart-bar-35"]
        let paper = app.scrollViews["live-chart-paper"]
        XCTAssertTrue(outro.waitForExistence(timeout: 4) && paper.frame.intersects(outro.frame))
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        outro.tap()
        XCTAssertTrue(outro.isSelected)
        shot("chart-dark-setlist-browse")
        app.buttons["live-chart-continue"].tap()
        XCTAssertTrue(paper.frame.intersects(outro.frame), "Cueing the outro keeps it on-screen")
        tap("live-chart-layout-large")
        XCTAssertTrue(app.staticTexts["Outro"].waitForExistence(timeout: 5))
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        notesKey.tap()
        let notesScroll = app.scrollViews["performance-notes-content"]
        let fullText = notesScroll.staticTexts.firstMatch
        let start = fullText.frame.minY
        notesScroll.swipeUp()
        XCTAssertLessThan(fullText.frame.minY, start - 10)
        notesKey.tap()
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        tap("close-performance")
        tap("choose-setlist")
        tap("close-panel")
        tap("live-last-played")
        XCTAssertTrue(app.staticTexts["Outro"].waitForExistence(timeout: 3),
                      "Reopening the running song should preserve the cued outro.")
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        tap("performance-play")
        #else
        throw XCTSkip("Uses a simulator-only song library.")
        #endif
    }

    func testLiveChartJourneyDuringRehearsal() throws {
        #if targetEnvironment(simulator)
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--live-chart-journey",
                               "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        revealCatalogRow("library-open-Live chart rehearsal")
        tap("library-open-Live chart rehearsal")
        tap("live-chart-layout-large")
        let chord = app.staticTexts["live-chart-current-chord"]
        func waitForChord(_ name: String, timeout: TimeInterval = 6) {
            let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND label == %@", name), object: chord)
            XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: timeout), .completed, name)
        }
        waitForChord("C")
        tap("view-song-notes")
        tap("performance-play")
        let secondHalf = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@ AND value IN %@", "D", ["3", "4"]), object: chord)
        XCTAssertEqual(XCTWaiter.wait(for: [secondHalf], timeout: 6), .completed)
        let pass2 = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Pass 2 of 2"),
                                             object: app.staticTexts["live-chart-pass"])
        XCTAssertEqual(XCTWaiter.wait(for: [pass2], timeout: 5), .completed)
        waitForChord("E")
        shot("chart-live-journey-large")
        XCTAssertEqual(app.staticTexts["inline-song-note"].label, "Watch the ending.")
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        XCTAssertTrue(app.descendants(matching: .any)["performance-beat"].waitForExistence(timeout: 10))
        tap("live-chart-layout-full")
        let manual = app.staticTexts["live-chart-status"]
        let untimed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Manual chart"), object: manual)
        XCTAssertEqual(XCTWaiter.wait(for: [untimed], timeout: 10), .completed)
        app.buttons["live-chart-bar-7"].tap()
        tap("live-chart-continue")
        tap("live-chart-layout-large")
        waitForChord("G")
        XCTAssertEqual(app.staticTexts["live-chart-key"].label, "Key C Dorian")
        XCTAssertTrue(b("live-chart-restart").waitForExistence(timeout: 12))
        XCTAssertEqual(manual.label, "Chart ended")
        XCTAssertEqual(chord.label, "Am")
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        shot("chart-live-journey-end")
        tap("live-chart-restart")
        waitForChord("C")
        tap("performance-play")
        XCTAssertEqual(b("performance-play").label, "Start metronome")
        tap("performance-play")
        waitForChord("C")
        tap("performance-play")
        tap("close-performance")
        revealCatalogRow("library-open-Notes only")
        tap("library-open-Notes only")
        XCTAssertTrue(app.descendants(matching: .any)["performance-beat"].exists)
        XCTAssertFalse(b("live-chart-layout-beats").exists)
        XCTAssertTrue(b("live-chart-layout-full").isHittable)
        XCTAssertTrue(b("live-chart-layout-large").isSelected)
        tap("view-song-notes")
        shot("live-notes-only")
        XCTAssertEqual(app.staticTexts["inline-song-note"].label, "Capo 2.")
        #else
        throw XCTSkip("Uses a simulator-only song library.")
        #endif
    }

    func testChartSkinsInEditAndReadModes() throws {
        #if targetEnvironment(simulator)
        for skin in ["sculpted", "flat"] {
            for tone in ["light", "dark"] {
                app = XCUIApplication()
                app.launchArguments = ["--reference", "--" + tone, "--redesign-ui-test", "--mode-live",
                                       "-appearance.controlSkin", skin, "-AppleLanguages", "(en)"]
                openWonderwallLibrary()
                tap("library-new-song")
                let name = app.textFields["song-name"]
                name.tap()
                name.typeText("Soundcheck\n")
                XCTAssertEqual(b("cancel-song").label, "Cancel")
                XCTAssertEqual(b("save-song").label, "Save")
                shot("song-" + skin + "-" + tone + "-editing")
                tap("song-chart")
                tap("chart-add-section")
                for chord in ["1", "6m", "4", "5"] { tap("chart-key-" + chord) }
                shot("paper-" + skin + "-" + tone + "-editing")
                tap("save-chart")
                XCTAssertTrue(b("edit-chart").isHittable)
                XCTAssertFalse(b("chart-key-1").exists)
                shot("paper-" + skin + "-" + tone + "-reading")
                tap("edit-chart")
                XCTAssertTrue(b("chart-key-1").isHittable)
                app.terminate()
            }
        }
        #else
        throw XCTSkip("Uses a simulator-only song library fixture.")
        #endif
    }

    private func openFullChordBuilder() {
        tap("chart-other")
        tap("chart-drawer-builder")
    }

    func testSlideToChordVariationThenTapSameRoot() throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launchEnvironment["METRONOME_SILENT_QA"] = "1"
        openWonderwallLibrary()
        tap("library-new-song")
        let name = app.textFields["song-name"]
        name.tap(); name.typeText("Gesture rehearsal\n")
        tap("song-chart"); chooseChartNotation("Chord names")
        tap("chart-tonic-7"); tap("chart-key-done")
        if b("chart-notation").isSelected { tap("chart-notation") }
        let chords = app.scrollViews["chart-paper"].buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-"))
        let key = app.buttons["chart-key-5"].firstMatch
        let center = key.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        func drag(_ dy: CGFloat) {
            center.press(forDuration: 0.06, thenDragTo: center.withOffset(CGVector(dx: 0, dy: dy)),
                         withVelocity: .slow, thenHoldForDuration: 0.12)
        }
        key.tap(); drag(-54); key.tap()
        func symbols() -> [String] { chords.allElementsBoundByIndex.map { String($0.label.prefix { $0 != "," }) } }
        XCTAssertEqual(symbols(), ["D","D/F#","D"])
        tap("chart-other")
        let slash = b("chart-drawer-5/7")
        XCTAssertTrue(slash.isHittable); shot("swipe-root-variants"); slash.tap()
        XCTAssertEqual(symbols().last, "D/F#")
        tap("chart-other")
        XCTAssertTrue(b("chart-drawer-5/7").isHittable)
        tap("chart-drawer-builder")
        XCTAssertTrue(app.textFields["chart-chord-entry"].waitForExistence(timeout: 3))
        tap("Close")
        drag(-21)
        XCTAssertTrue(b("chart-drawer-5/7").isHittable)
        XCTAssertEqual(symbols().count, 4)
        slash.tap()
        drag(-112)
        XCTAssertEqual(symbols().count, 5)
        XCTAssertFalse(slash.exists)
        shot("swipe-chord-chart")
        #else
        throw XCTSkip("Uses a temporary simulator song.")
        #endif
    }

    func testInlineChordAndSectionCompletionJourney() throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launchEnvironment["METRONOME_SILENT_QA"] = "1"
        openWonderwallLibrary()
        tap("library-new-song")
        let name = app.textFields["song-name"]
        name.tap(); name.typeText("Rehearsal in G\n")
        tap("song-chart"); chooseChartNotation("Chord names")
        tap("chart-tonic-7"); tap("chart-key-done")
        if b("chart-notation").isSelected { tap("chart-notation") }
        let fill = b("chart-fill-section"), ghost = b("chart-inline-chord")
        let chords = app.scrollViews["chart-paper"].buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-"))
        // First verse. The second pass both tests whole-section reuse and diverging from it.
        for symbol in ["2m","4"] { tap("chart-key-" + symbol) }
        tap("chart-newline")
        for symbol in ["5","1"] { tap("chart-key-" + symbol) }
        tap("chart-add-section"); tap("chart-draft-section"); tap("chart-section-more"); tap("chart-section-list-Verse")
        XCTAssertTrue(fill.isHittable); shot("autocomplete-whole")
        fill.press(forDuration: 0.8)
        tap("chart-fill-line")
        XCTAssertEqual(chords.count, 6)
        tap("chart-undo-completion")
        fill.tap()
        let repeatCue = app.descendants(matching: .any)["chart-repeat-reference"].firstMatch
        XCTAssertTrue(repeatCue.exists)
        XCTAssertEqual(repeatCue.label, "Repeats Verse")
        XCTAssertEqual(chords.count, 8)
        let insertion = b("chart-cursor").exists ? b("chart-cursor") : ghost
        XCTAssertTrue(insertion.isHittable)
        XCTAssertGreaterThan(insertion.frame.midY, chords.allElementsBoundByIndex.last!.frame.maxY)
        shot("repeated-section-expanded")
        tap("chart-fold-Verse")
        XCTAssertEqual(chords.count, 4)
        tap("chart-fold-Verse")
        XCTAssertEqual(chords.count, 8)
        tap("chart-fold-Verse 2")
        XCTAssertEqual(chords.count, 4)
        tap("chart-fold-Verse 2")
        XCTAssertEqual(chords.count, 8)
        tap("chart-undo-completion")
        XCTAssertEqual(chords.count, 4)
        tap("chart-key-2m")
        let typed = chords.allElementsBoundByIndex.last!
        XCTAssertGreaterThanOrEqual(fill.frame.minX, typed.frame.maxX)
        XCTAssertLessThan(abs(fill.frame.midY - typed.frame.midY), 10)
        shot("autocomplete-inline-after-one")
        tap("chart-key-4")
        XCTAssertTrue(fill.label.contains("2 bars")); shot("autocomplete-remaining"); fill.tap()
        XCTAssertEqual(chords.count, 8)
        tap("chart-undo-completion")
        XCTAssertEqual(chords.count, 6)
        tap("chart-key-6m")
        XCTAssertFalse(fill.exists)
        XCTAssertFalse(repeatCue.exists)
        XCTAssertTrue(b("chart-fold-Verse 2").exists)
        for _ in 0..<7 {
            for symbol in ["2m","4","5","1"] { tap("chart-key-" + symbol) }
        }
        tap("chart-key-3m"); tap("chart-key-2m")
        openFullChordBuilder()
        let entry = app.textFields["chart-chord-entry"]
        entry.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
        let erase = String(repeating: XCUIKeyboardKey.delete.rawValue, count: (entry.value as? String ?? "").count)
        entry.typeText(erase + "D/F#")
        XCTAssertEqual(entry.value as? String, "D/F#")
        tap("chart-apply-chord")
        XCTAssertTrue(entry.waitForNonExistence(timeout: 4))
        XCTAssertTrue(b("chart-key-5").isHittable)
        for _ in 0..<2 {
            tap("chart-key-3m"); tap("chart-key-2m")
            b("chart-key-5").press(forDuration: 0.7)
            app.buttons["chart-variant-5/7"].firstMatch.tap()
        }
        tap("chart-key-3m"); tap("chart-key-2m")
        XCTAssertEqual(ghost.label, "Insert D/F#"); shot("autocomplete-single")
        let count = chords.count
        ghost.tap()
        XCTAssertEqual(chords.count, count + 1)
        XCTAssertTrue(chords.allElementsBoundByIndex.last!.label.hasPrefix("D/F#,"))
        tap("chart-undo-completion")
        XCTAssertEqual(chords.count, count)
        tap("chart-key-6m")
        XCTAssertTrue(chords.allElementsBoundByIndex.last!.label.hasPrefix("Em,"))
        XCTAssertFalse(ghost.exists)
        tap("save-chart")
        tap("song-chart")
        XCTAssertEqual(chords.count, count + 1)
        #else
        throw XCTSkip("Uses an isolated rehearsal library.")
        #endif
    }

    func testChartDurationShortcutAndTitleBackspace() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Uses a simulator-only song library fixture.")
        #endif
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--dark", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        tap("library-new-song")
        let song = app.textFields["song-name"]
        song.tap(); song.typeText("Keyboard check\n")
        tap("song-chart")
        let suggestions = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND value == %@", "chart-key-", "Suggested chord"))
        XCTAssertGreaterThan(suggestions.count, 1)
        shot("chart-recommendation-keyboard")
        let half = b("chart-duration-half")
        half.press(forDuration: 0.8)
        app.buttons["Set shortcut"].firstMatch.tap()
        app.buttons["¼ bar"].firstMatch.tap()
        XCTAssertEqual(half.label, "¼ bar")
        tap("chart-duration-full")
        half.tap()
        XCTAssertTrue(half.isSelected)
        half.press(forDuration: 0.8)
        app.buttons["Set shortcut"].firstMatch.tap()
        app.buttons["½ bar"].firstMatch.tap()
        tap("chart-add-section")
        tap("chart-key-1")
        tap("chart-backspace")
        XCTAssertEqual(b("chart-backspace").label, "Delete section")
        tap("chart-backspace")
        XCTAssertFalse(b("chart-backspace").isEnabled)
    }

    func testChartSectionPickerKeepsVerseAndCustomNameReachable() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Uses a simulator-only song library fixture.")
        #endif
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        tap("library-new-song")
        let song = app.textFields["song-name"]
        song.tap(); song.typeText("Section test\n")
        tap("song-chart")
        let paper = app.scrollViews["chart-paper"]
        XCTAssertGreaterThanOrEqual(paper.frame.minY - b("chart-cancel").frame.maxY, 10)
        let notation = b("chart-notation")
        let degree = b("chart-key-1")
        let erase = b("chart-backspace")
        let newLine = b("chart-newline")
        XCTAssertLessThan(paper.frame.maxY, degree.frame.minY)
        XCTAssertLessThan(notation.frame.midY, paper.frame.minY)
        XCTAssertTrue(app.staticTexts["Edit chord chart"].isHittable)
        XCTAssertLessThan(notation.frame.maxY, paper.frame.maxY)
        let half = b("chart-duration-half")
        let full = b("chart-duration-full")
        let seventh = b("chart-key-7")
        let degreeGap = seventh.frame.minX - b("chart-key-6m").frame.maxX
        XCTAssertEqual(degreeGap, 0, accuracy: 1)
        XCTAssertGreaterThanOrEqual(erase.frame.minX - seventh.frame.maxX, degreeGap + 4)
        XCTAssertEqual(erase.frame.midY, degree.frame.midY, accuracy: 1)
        XCTAssertEqual(erase.frame.midX, newLine.frame.midX, accuracy: 1)
        XCTAssertEqual(full.frame.midY, newLine.frame.midY, accuracy: 1)
        XCTAssertLessThan(full.frame.maxX, b("chart-other").frame.minX)
        XCTAssertEqual(b("chart-other").frame.maxX, seventh.frame.maxX, accuracy: 1)
        tap("chart-duration-half")
        XCTAssertTrue(half.isSelected)
        XCTAssertLessThan(b("chart-add-section").frame.maxX, half.frame.minX)
        tap("chart-duration-full")
        XCTAssertTrue(full.isSelected)
        chooseChartNotation("Chord names"); tap("chart-tonic-0"); tap("chart-key-done")
        XCTAssertEqual(b("chart-notation").value as? String, "Chord names")
        chooseChartNotation("Numbers")
        XCTAssertEqual(notation.value as? String, "Numbers")
        shot("chart-notation-header-edit")

        tap("chart-add-section")
        tap("chart-key-1")
        let chords = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-"))
        tap("chart-newline")
        tap("chart-backspace")
        XCTAssertEqual(chords.count, 1)
        tap("chart-backspace")
        XCTAssertEqual(chords.count, 0)
        tap("chart-key-1")
        tap("chart-add-section")
        XCTAssertEqual(b("chart-draft-section").label, "Verse")
        tap("chart-draft-section")
        XCTAssertTrue(b("chart-section-add-Chorus").isHittable)
        XCTAssertTrue(b("chart-section-add-Interlude").isHittable)
        shot("chart-section-candidates")
        tap("chart-section-more")
        let verse = b("chart-section-list-Verse")
        let custom = b("chart-section-custom")
        XCTAssertTrue(verse.isHittable)
        XCTAssertTrue(verse.isSelected)
        XCTAssertLessThan(verse.frame.midY, b("chart-section-list-Chorus").frame.midY)
        XCTAssertTrue(custom.isHittable)
        shot("chart-sections-pinned-custom")
        tap("chart-section-list-Verse")
        XCTAssertEqual(b("chart-draft-section").label, "Verse")
        tap("chart-draft-section"); tap("chart-section-more")
        let list = app.scrollViews["chart-section-options"]
        settleDrop()
        let customY = custom.frame.midY
        list.swipeUp()
        settleDrop()
        XCTAssertTrue(custom.isHittable)
        XCTAssertEqual(custom.frame.midY, customY, accuracy: 1)
        tap("chart-section-custom")
        let field = app.textFields["chart-section-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        XCTAssertFalse(b("chart-section-name-done").isEnabled)
        field.tap(); field.typeText("Beat switch")
        tap("chart-section-name-done")
        XCTAssertEqual(b("chart-draft-section").label, "Beat switch")
        for _ in 0..<9 {
            app.buttons["chart-key-1"].tap()
            app.buttons["chart-newline"].tap()
        }
        paper.swipeDown(velocity: .fast)
        let start = paper.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.48))
        let finish = paper.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.37))
        start.press(forDuration: 0.05, thenDragTo: finish)
        XCTAssertGreaterThanOrEqual(paper.frame.minY - b("chart-cancel").frame.maxY, 10)
        shot("chart-paper-scrolled-inset")
        tap("save-chart")
        paper.swipeDown(velocity: .fast)
        XCTAssertLessThan(notation.frame.midY, paper.frame.minY)
        XCTAssertLessThan(notation.frame.maxY, paper.frame.maxY)
        XCTAssertTrue(notation.isHittable)
        shot("chart-notation-header-reading")
    }

    func testSharedSongSaveNamesReflectPendingMembershipChanges() {
        launch("en", manyLists: true)
        tap("mode-menu"); tap("mode-live"); tap("live-tab-songs"); tap("live-all-songs")
        tap("library-start-editing"); tap("library-edit-Gossip")
        tap("editor-add-to-setlist"); tap("share-to-Saturday"); tap("membership-done")
        tap("song-tempo"); enterTempo("127"); tap("save-song")
        let expected = ["This song will be updated in:"] + (1...24).map { "Tour \($0)" }
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 3))
        let messages = alert.staticTexts.allElementsBoundByIndex.map { $0.label.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        XCTAssertTrue(messages.contains(expected.joined(separator: " ")), "Unexpected alert: \(messages)")
        shot("shared-song-save-many-setlists")
        alert.buttons["Keep editing"].firstMatch.tap()
        XCTAssertTrue(b("save-song").isHittable)
    }

    func testUnlistedSongSavesDirectly() {
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        openWonderwallLibrary()
        tap("library-new-song")
        let name = app.textFields["song-name"]
        name.tap(); name.typeText("Solo study\n")
        tap("save-song")
        XCTAssertTrue(b("library-open-Solo study").exists)
        tap("library-open-Solo study")
        liveSongTitle.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap(); name.typeText(" II\n")
        tap("save-song")
        XCTAssertTrue(liveSongTitle.label.contains("II"))
        XCTAssertFalse(app.buttons["confirm-shared-song-save"].exists)
    }

    func testDarkPerformanceEditCancelSaveAndReopenKeepsPlaying() {
        launch("en", dark: true)
        tap("mode-menu"); tap("mode-live"); tap("live-tab-setlists"); tap("live-all-setlists")
        tap("setlist-Saturday"); tap("song-Gossip"); tap("performance-play")
        func selectDivision(_ count: Int) {
            let key = app.buttons["division-count-\(count)"].firstMatch
            XCTAssertTrue(key.waitForExistence(timeout: 4))
            key.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            XCTAssertTrue(key.isSelected)
        }
        liveSongTitle.tap()
        XCTAssertFalse(b("save-song").isEnabled)
        shot("song-save-idle")
        let name = app.textFields["song-name"]
        name.tap(); name.typeText("x")
        XCTAssertTrue(b("save-song").isEnabled)
        name.typeText(XCUIKeyboardKey.delete.rawValue + "\n")
        XCTAssertFalse(b("save-song").isEnabled)
        tap("song-division"); selectDivision(3); tap("song-picker-back")
        XCTAssertTrue(b("save-song").isEnabled)
        let header = app.staticTexts["Edit song"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        header.press(forDuration: 0.1, thenDragTo: header.withOffset(CGVector(dx: 0, dy: 155)))
        app.alerts.buttons["Keep editing"].tap()
        shot("song-save-edited")
        tap("cancel-song")
        app.alerts.buttons["Discard"].tap()
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        liveSongTitle.tap()
        let notice = "This song will be updated in:\nSaturday"
        XCTAssertFalse(app.staticTexts[notice].exists)
        tap("song-division"); selectDivision(3); tap("song-picker-back"); tap("save-song")
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.staticTexts[notice].exists)
        shot("shared-song-save-notice")
        alert.buttons["Keep editing"].firstMatch.tap()
        tap("song-division")
        XCTAssertTrue(b("division-count-3").isSelected)
        tap("song-picker-back"); tap("save-song")
        app.alerts.buttons["confirm-shared-song-save"].firstMatch.tap()
        XCTAssertEqual(b("performance-play").label, "Stop metronome")
        liveSongTitle.tap(); tap("song-division")
        XCTAssertTrue(b("division-count-3").isSelected)
        tap("song-picker-back"); XCTAssertFalse(b("save-song").isEnabled); tap("cancel-song")
        XCTAssertFalse(alert.exists)
        shot("08-live-dark"); tap("performance-play"); tap("close-performance")
    }
}

#if targetEnvironment(simulator)
extension PerformanceUITests {
    private func auditNewSong(_ title: String, key: Int, extraArguments: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"] + extraArguments
        app.launchEnvironment["METRONOME_SILENT_QA"] = "1"
        openWonderwallLibrary()
        tap("library-new-song")
        let field = app.textFields["song-name"]
        field.tap()
        field.typeText(title + "\n")
        tap("song-chart")
        chooseChartNotation("Chord names")
        tap("chart-tonic-" + String(key))
        tap("chart-key-done")
        if b("chart-notation").isSelected { tap("chart-notation") }
    }

    private func auditTypeChord(_ value: String, open: Bool = true) {
        if open { openFullChordBuilder() }
        let entry = app.textFields["chart-chord-entry"]
        entry.coordinate(withNormalizedOffset: CGVector(dx: 0.84, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
        entry.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (entry.value as? String ?? "").count) + value)
        XCTAssertEqual(entry.value as? String, value)
        tap("chart-apply-chord")
    }

    private var auditSymbols: [String] {
        app.scrollViews["chart-paper"].buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-chord-"))
            .allElementsBoundByIndex.map { String($0.label.prefix { $0 != "," }) }
    }


    func testCreateSongWithRhythmAndHarmony() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--reference", "--light", "--redesign-ui-test", "--mode-live", "-AppleLanguages", "(en)"]
        app.launchEnvironment["METRONOME_SILENT_QA"] = "1"
        openWonderwallLibrary()
        tap("library-new-song")
        XCTAssertFalse(b("song-division").exists)
        XCTAssertFalse(b("song-mode").exists)
        XCTAssertTrue(app.textFields["song-notes"].exists || app.descendants(matching: .any)["song-notes"].firstMatch.exists)
        XCTAssertTrue(b("song-chart").isHittable)
        let disclosure = b("song-details-setup")
        XCTAssertTrue(disclosure.isHittable)
        XCTAssertTrue(b("song-tempo").isHittable)
        XCTAssertTrue(b("song-meter").isHittable)
        XCTAssertTrue(b("song-key").isHittable)
        XCTAssertEqual(disclosure.frame.maxY + 2, b("song-tempo").frame.minY, accuracy: 1)
        let title = app.textFields["song-name"]
        title.tap(); title.typeText("Amber rehearsal\n")
        tap("song-tempo"); enterTempo("108")
        tap("song-key"); tap("D")
        tap("song-key"); tap("A")
        tap("song-details-setup")
        XCTAssertEqual(b("song-mode").value as? String, "Major")
        tap("song-mode"); tap("Natural minor")
        tap("song-notation"); tap("Nashville numbers")
        tap("song-details-setup")
        XCTAssertEqual(b("song-key").value as? String, "Am")
        let setupHeaderY = b("song-details-setup").frame.minY
        tap("song-details-setup")
        XCTAssertTrue(b("song-division").exists && b("song-sound").exists)
        XCTAssertEqual(b("song-details-setup").frame.minY, setupHeaderY, accuracy: 1)
        shot("song-setup-expanded")
        tap("song-details-setup")
        shot("new-song-compact")
        tap("save-song")
        tap("library-start-editing"); tap("library-edit-Amber rehearsal")
        XCTAssertEqual(b("song-key").value as? String, "Am")
        XCTAssertTrue(b("song-tempo").label.contains("108"))
        tap("song-chart"); tap("chart-key-1m"); tap("save-chart")
        tap("song-details-setup")
        tap("song-notation"); tap("Chord names"); tap("song-chart")
        XCTAssertEqual(auditSymbols, ["Am"])
        tap("chart-cancel"); tap("save-song")
        tap("library-edit-Amber rehearsal"); tap("song-details-setup")
        XCTAssertEqual(b("song-notation").value as? String, "Chord names")
        tap("song-key"); tap("D"); tap("cancel-song"); tap("Discard")
        tap("library-edit-Amber rehearsal")
        XCTAssertEqual(b("song-key").value as? String, "Am")
    }

    func testMinorNumberingRehearsal() {
        auditNewSong("Minor numbering rehearsal", key: 9, extraArguments: ["-chart.newSong.sixBasedMinor", "YES"])
        tap("chart-key")
        tap("chart-mode")
        tap("chart-mode-Natural minor")
        tap("chart-key-done")
        chooseChartNotation("Numbers")
        XCTAssertTrue(b("chart-minor-six").isSelected)
        shot("minor-numbering-options")
        tap("chart-notation")
        XCTAssertEqual(b("chart-key-1m").label, "6m")
        tap("chart-key-1m")
        auditTypeChord("6m/1")
        XCTAssertEqual(auditSymbols, ["6m", "6m/1"])
        chooseChartNotation("Chord names")
        tap("chart-notation")
        XCTAssertEqual(auditSymbols, ["Am", "Am/C"])
        chooseChartNotation("Numbers")
        tap("chart-minor-one")
        tap("chart-notation")
        XCTAssertEqual(auditSymbols, ["1m", "1m/b3"])
        tap("save-chart")
        tap("song-chart")
        XCTAssertEqual(auditSymbols, ["1m", "1m/b3"])
    }

    func testAssembleAndTypeOneChord() {
        auditNewSong("Mixed chord entry", key: 0)
        openFullChordBuilder()
        let entry = app.textFields["chart-chord-entry"]
        tap("chart-builder-root-2")
        tap("chart-builder-quality-m")
        XCTAssertEqual(entry.value as? String, "Dm")
        entry.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
        entry.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2) + "d/f#")
        tap("chart-builder-quality-m7")
        XCTAssertEqual(entry.value as? String, "Dm7/F#")
        shot("mixed-builder-preview")
        tap("chart-apply-chord")
        XCTAssertEqual(auditSymbols, ["Dm7/F#"])
        openFullChordBuilder()
        tap("chart-builder-root-2")
        tap("chart-builder-quality-")
        tap("chart-builder-options")
        tap("chart-builder-bass-3")
        tap("chart-builder-bass-accidental-b")
        XCTAssertEqual(entry.value as? String, "D/Eb")
        tap("chart-apply-chord")
        XCTAssertEqual(auditSymbols.last, "D/Eb")
        tap("save-chart"); tap("song-chart")
        XCTAssertEqual(auditSymbols, ["Dm7/F#", "D/Eb"])
    }

    func testBuilderAndSwipeKeepTheTappedKey() {
        auditNewSong("Rehearsal keys", key: 0)
        tap("chart-key-1")
        auditTypeChord("C/B")
        tap("chart-key-1")
        let key = b("chart-key-1")
        let center = key.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center.press(forDuration: 0.06, thenDragTo: center.withOffset(CGVector(dx: 0, dy: -54)),
                     withVelocity: .slow, thenHoldForDuration: 0.12)
        auditTypeChord("Am7b5")
        XCTAssertEqual(auditSymbols, ["C", "C/B", "C", "C/B", "Am7b5"])
        tap("save-chart")
        tap("song-chart")
        XCTAssertEqual(b("chart-key-1").label, "C")
        XCTAssertEqual(auditSymbols.last, "Am7b5")
        shot("stable-key-and-half-diminished")
    }
    func testSectionNineEightGroupingPersists() {
        auditNewSong("Blue Rondo a la Turk", key: 5)
        tap("chart-key-1")
        let sections = app.scrollViews["chart-paper"].buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chart-section-"))
        sections.firstMatch.tap()
        tap("chart-section-timing")
        shot("rondo-before-toggle")
        let toggle = app.switches["chart-section-meter-override"]
        if toggle.value as? String == "0" { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5)).tap() }
        shot("rondo-after-toggle")
        app.descendants(matching: .any)["chart-section-numerator"].firstMatch.tap()
        app.buttons["9"].firstMatch.tap()
        app.descendants(matching: .any)["chart-section-denominator"].firstMatch.tap()
        app.buttons["8"].firstMatch.tap()
        let bigBeat = app.switches["Big beat"]
        bigBeat.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5)).tap()
        tap("2+2+2+3")
        shot("section-nine-eight-grouping")
        tap("chart-section-timing-done")
        tap("chart-add-section")
        tap("chart-key-4")
        tap("save-chart")
        tap("song-chart")
        XCTAssertEqual(auditSymbols, ["F","Bb"])
        sections.element(boundBy: 0).tap()
        tap("chart-section-timing")
        XCTAssertTrue(b("2+2+2+3").isSelected)
        XCTAssertEqual(app.switches["chart-section-meter-override"].value as? String, "1")
        XCTAssertTrue(b("chart-section-numerator").label.contains("9") || String(describing: b("chart-section-numerator").value).contains("9"))
    }
}
#endif
