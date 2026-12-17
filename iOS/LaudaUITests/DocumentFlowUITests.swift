import XCTest

/// Writes a new document from the list of documents, reads it in the
/// preview and jumps through the outline, keeping a picture of each step in
/// the results, in light and in dark.
final class DocumentFlowUITests: XCTestCase {
    private let text = "# Field notes\n\nA short document with **bold** text.\n\n- the first item\nthe second\n\n## A second section\n\nThe end."

    override func setUp() {
        continueAfterFailure = false
    }

    func testWriteReadAndJumpInLight() {
        XCUIDevice.shared.appearance = .light
        walkThroughADocument(appearance: "light")
    }

    func testWriteReadAndJumpInDark() {
        XCUIDevice.shared.appearance = .dark
        walkThroughADocument(appearance: "dark")
    }

    /// On a phone that unfolds, the open screen has room for both panes, so
    /// the three modes show, compact and apart from the Outline button, with
    /// the chosen one marked. The fold runs down the middle of the screen,
    /// and the panes divide on it, under the middle line of the split icon,
    /// even with the status bar as a rail at one side.
    func testPanesAndModesMeetTheFoldUnfolded() throws {
        guard let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("only a phone that unfolds has the open screen")
        }
        hinge.angle = .pi
        addTeardownBlock { hinge.angle = 0 }
        let app = openNewDocument()

        let split = app.buttons["Editor and Preview"]
        XCTAssertTrue(split.waitForExistence(timeout: 5), "the open screen shows the three modes")
        split.tap()
        XCTAssertTrue(split.isSelected, "the chosen mode is marked")
        keep(app, "unfolded-modes")
        let modes = app.buttons["Editor Only"].frame.union(app.buttons["Preview Only"].frame)
        let outline = app.buttons["Outline"].frame
        XCTAssertLessThan(modes.width, 200, "the modes keep their own width")
        XCTAssertGreaterThan(outline.minX - modes.maxX, 100, "the Outline button stands apart")

        let fold = app.windows.firstMatch.frame.midX
        XCTAssertEqual(split.frame.midX, fold, accuracy: 1, "the split icon's middle line meets the fold")
        XCTAssertEqual(app.textViews.firstMatch.frame.maxX, fold, accuracy: 1, "the panes divide at the fold")
    }

    private func walkThroughADocument(appearance: String) {
        let app = openNewDocument()

        // The view mode is remembered between launches: start in the editor.
        // On a phone "Editor Only" is the button back from the preview, on an
        // iPad a segment of the picker.
        let toEditor = app.buttons["Editor Only"]
        for _ in 0..<3 where toEditor.exists && !toEditor.isSelected {
            toEditor.tap()
            _ = app.buttons["Preview Only"].waitForExistence(timeout: 2)
        }
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the editor takes the keyboard")
        editor.typeText(text)
        // Return after "the first item" continued the list (ListContinuation).
        XCTAssertTrue((editor.value as? String ?? "").contains("- the second"))
        keep(app, "\(appearance)-1-editor")

        // Where both panes fit (an iPad), the Mac's split.
        let split = app.buttons["Editor and Preview"]
        if split.exists {
            split.tap()
            XCTAssertTrue(app.webViews.staticTexts["Field notes"].waitForExistence(timeout: 10))
            keep(app, "\(appearance)-1b-split")
        }

        app.buttons["Preview Only"].tap()
        let heading = app.webViews.staticTexts["Field notes"]
        XCTAssertTrue(heading.waitForExistence(timeout: 10), "the preview shows the heading")
        XCTAssertTrue(app.staticTexts["18 words"].waitForExistence(timeout: 5))
        keep(app, "\(appearance)-2-preview")

        app.buttons["Outline"].tap()
        let section = app.buttons["A second section"]
        XCTAssertTrue(section.waitForExistence(timeout: 5))
        keep(app, "\(appearance)-3-outline")
        section.tap()
        XCTAssertTrue(app.webViews.staticTexts["A second section"].waitForExistence(timeout: 5))
        keep(app, "\(appearance)-4-jumped")
    }

    /// LIBRARY-05.2: back from the editor, the list shows what was saved,
    /// the new document on top with its first line of text.
    func testTheListShowsWhatWasSaved() {
        let app = openNewDocument()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        editor.typeText("# Ideas\n\nA line written just now.")
        goBack(app)

        let excerpt = app.staticTexts["A line written just now."]
        XCTAssertTrue(excerpt.waitForExistence(timeout: 10), "the list reloads after the document is saved")
        keep(app, "list-after-saving")
    }

    /// LIBRARY-02.3, 02.4, 02.5 and 03.2 on an unfolded phone: the newest
    /// document starts selected, a tap on another selects it, and a second
    /// tap opens it. Back, it is still the selected one (LIBRARY-05.1).
    func testTwoPanesSelectThenOpen() throws {
        guard let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("only a phone that unfolds has two panes here")
        }
        hinge.angle = .pi
        addTeardownBlock { hinge.angle = 0 }
        let app = openNewDocument()
        app.textViews.firstMatch.tap()
        app.textViews.firstMatch.typeText("# First\n\nThe older one.")
        goBack(app)
        app.buttons["New Document"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout: 10))
        app.textViews.firstMatch.tap()
        app.textViews.firstMatch.typeText("# Second\n\nThe newer one.")
        goBack(app)

        // The row, by the first line of text in its label: the preview
        // shows that line too, and other tests leave documents behind.
        let older = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "The older one.")).firstMatch
        XCTAssertTrue(older.waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == 'Open'")).count, 1, "one row is selected, with its Open button")
        older.tap()
        XCTAssertFalse(app.buttons["Outline"].waitForExistence(timeout: 2), "a first tap only selects")
        keep(app, "two-panes-selected")
        older.tap()
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout: 10), "a second tap opens the editor")
        XCTAssertTrue((app.textViews.firstMatch.value as? String ?? "").contains("The older one."))
        goBack(app)
        XCTAssertTrue(older.waitForExistence(timeout: 10))
        keep(app, "two-panes-back")
    }

    /// IPHONE-07.2 and 07.4: the title menu renames the file in place and
    /// duplicates it, the copy opening in the original's place and both
    /// in the list afterwards.
    func testRenameAndDuplicateFromTheTitle() {
        let app = openNewDocument()
        let editor = app.textViews.firstMatch
        editor.tap()
        editor.typeText("# Notes\n\nKept in the copy.")
        rename(app, to: "notes")

        app.buttons["notes"].firstMatch.tap()
        app.buttons["Duplicate"].tap()
        XCTAssertTrue(app.buttons["notes copy"].waitForExistence(timeout: 10), "the copy opens in the original's place")
        XCTAssertTrue((app.textViews.firstMatch.value as? String ?? "").contains("Kept in the copy."))
        goBack(app)
        XCTAssertTrue(app.staticTexts["notes copy"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["notes"].exists)
        keep(app, "renamed-and-duplicated")
    }

    /// IPHONE-02.7 and 07.1: held upright and open flat, a long name ends
    /// in "…" and the modes stay in the middle, within a point.
    func testALongNameKeepsTheModesInTheMiddle() throws {
        guard let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("only a phone that unfolds has the open screen")
        }
        hinge.angle = .pi
        addTeardownBlock {
            hinge.angle = 0
            XCUIDevice.shared.orientation = .portrait
        }
        let app = openNewDocument()
        rename(app, to: "gfm-tables-tasks")
        for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight, .portrait] {
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            let frame = app.windows.firstMatch.frame
            if frame.height > frame.width { break }
        }
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(window.height, window.width, "held upright")
        let split = app.buttons["Editor and Preview"]
        XCTAssertTrue(split.waitForExistence(timeout: 5))
        XCTAssertEqual(split.frame.midX, window.midX, accuracy: 1, "the modes stay in the middle with \"gfm-tables-tasks\"")
        keep(app, "upright-gfm-tables-tasks")

        let long = "a much longer name than the bar can hold"
        rename(app, to: long)
        keep(app, "upright-longer-name")
        XCTAssertEqual(split.frame.midX, window.midX, accuracy: 1, "the modes stay in the middle with a longer name")
        // The title the reader sees starts at the left, after the back
        // button: the system's own title, out of sight, keeps its name too.
        let title = app.buttons.matching(NSPredicate(format: "label == %@", long)).allElementsBoundByIndex
            .first { $0.frame.minX < 120 }
        XCTAssertNotNil(title, "the name shows at the left")
        XCTAssertLessThan(title?.frame.maxX ?? .infinity, app.buttons["Editor Only"].frame.minX, "the name ends before the modes")
    }

    /// IPHONE-08.1 and 08.2 to 08.5: the keys over the keyboard put the
    /// marks in, and Hide keyboard puts the keyboard away.
    func testTheKeysOverTheKeyboardMarkTheText() {
        let app = openNewDocument()
        let editor = app.textViews.firstMatch
        editor.tap()
        editor.typeText("short")
        let italic = app.buttons["Italic"]
        XCTAssertTrue(italic.waitForExistence(timeout: 5), "the keys sit over the keyboard")
        italic.tap()
        XCTAssertEqual(editor.value as? String, "*short*")
        app.buttons["Quote"].tap()
        XCTAssertEqual(editor.value as? String, "> *short*")
        keep(app, "keys-over-the-keyboard")
        app.buttons["Hide keyboard"].tap()
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 2), "the keyboard goes away")
    }

    /// IPHONE-09.1 and 09.2: half folded and held upright, twelve keys with
    /// labels sit on the base and work with the keyboard down.
    func testTheLaptopDeckWorksWithTheKeyboardDown() throws {
        guard let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("only a phone that folds has the laptop posture")
        }
        let app = openNewDocument()
        let editor = app.textViews.firstMatch
        editor.tap()
        editor.typeText("short")
        app.buttons["Hide keyboard"].tap()
        hinge.angle = .pi / 2
        addTeardownBlock {
            hinge.angle = 0
            XCUIDevice.shared.orientation = .portrait
        }
        for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight, .portrait] {
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            let frame = app.windows.firstMatch.frame
            if frame.height > frame.width { break }
        }
        let tasks = app.buttons["Tasks"]
        XCTAssertTrue(tasks.waitForExistence(timeout: 5), "the deck shows on the base")
        XCTAssertGreaterThan(tasks.frame.minY, app.windows.firstMatch.frame.midY, "below the fold")
        app.buttons["Bold"].tap()
        XCTAssertEqual(editor.value as? String, "**short**")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "the keyboard stays down")
        keep(app, "laptop-deck")
    }

    /// IPHONE-09.7 and 09.8: with the keyboard up on the laptop, the row of
    /// keys stands on the base right above the keyboard, which has no row
    /// of suggestions, and the counts stay on the standing half with
    /// nothing over them.
    func testTheLaptopRowStandsOnTheKeyboard() throws {
        guard let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("only a phone that folds has the laptop posture")
        }
        let app = openNewDocument()
        hinge.angle = .pi / 2
        addTeardownBlock {
            hinge.angle = 0
            XCUIDevice.shared.orientation = .portrait
        }
        for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight, .portrait] {
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            let frame = app.windows.firstMatch.frame
            if frame.height > frame.width { break }
        }
        let editor = app.textViews.firstMatch
        editor.tap()
        editor.typeText("short")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let bold = app.buttons["Bold"]
        XCTAssertTrue(bold.waitForExistence(timeout: 5))
        sleep(1)
        let screen = app.windows.firstMatch.frame
        XCTAssertGreaterThan(bold.frame.minY, screen.midY, "the row is on the base, below the fold")
        let gap = keyboard.frame.minY - bold.frame.maxY
        XCTAssertTrue((0...20).contains(gap), "the row stands right on the keyboard, \(gap) points above it")
        XCTAssertFalse(app.buttons["Tasks"].exists, "the deck makes way")
        let counts = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'character'")).firstMatch
        XCTAssertTrue(counts.exists)
        XCTAssertLessThan(counts.frame.maxY, screen.midY, "the counts stay on the standing half, clear of the row")
        keep(app, "laptop-row")
        app.buttons["Italic"].tap()
        XCTAssertEqual(editor.value as? String, "*short*", "the row's keys work on the base")
        app.buttons["Hide keyboard"].tap()
        XCTAssertTrue(app.buttons["Tasks"].waitForExistence(timeout: 5), "the deck comes back with the keyboard down")
    }

    /// IPHONE-06.3: a new document is "Not saved yet" until the editor
    /// writes it.
    func testTheCountsLineTellsTheSaveStatus() {
        let app = openNewDocument()
        XCTAssertTrue(app.staticTexts["Not saved yet"].waitForExistence(timeout: 5))
        let editor = app.textViews.firstMatch
        editor.tap()
        editor.typeText("# Saved soon")
        app.buttons["Hide keyboard"].tap()
        let saved = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Saved · '")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 45), "the document saves on its own and says when")
    }

    /// Closed, and open lying flat, the clock stands in a rail at the right.
    /// The header keeps to the line the system's own bars take there, the
    /// one through the camera, and the preview's actions stand in the rail,
    /// under the clock, from where they still open the document.
    func testTheHeaderAndTheActionsKeepToTheStatusRail() throws {
        guard let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("only an iPhone Duo has the rail")
        }
        hinge.angle = 0
        addTeardownBlock { hinge.angle = 0 }
        let app = openNewDocument()
        app.textViews.firstMatch.tap()
        app.textViews.firstMatch.typeText("# Rail\n\nKept clear of the rail.")
        goBack(app)
        let header = app.staticTexts["Documents"]
        XCTAssertEqual(header.frame.midY, 48, accuracy: 1.5, "closed, the header is on the camera's line")

        hinge.angle = .pi
        let edit = app.buttons["Edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10))
        sleep(2)
        XCTAssertEqual(header.frame.midY, 48, accuracy: 1.5, "open flat, the header keeps the same line")
        let screen = app.windows.firstMatch.frame
        XCTAssertGreaterThan(screen.width, screen.height, "open flat")
        XCTAssertEqual(screen.maxX - edit.frame.midX, 48, accuracy: 1.5, "Edit stands in the rail, under the clock")
        keep(app, "status-rail")
        edit.tap()
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout: 10), "Edit opens the document from the rail")
        goBack(app)
    }

    /// IPHONE-10.1 to 10.4 on the unfolded phone: side by side, the preview
    /// follows the editor and the editor the preview, also after a fling,
    /// both reach the end and the top together, and coming side by side the
    /// pane that shows goes to the block of the one that was on screen.
    func testSideBySideThePanesScrollTogetherUnfolded() throws {
        guard let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("only a phone that unfolds has two panes side by side")
        }
        hinge.angle = .pi
        addTeardownBlock { hinge.angle = 0 }
        let app = openNewDocument()
        let editor = app.textViews.firstMatch
        writeLongText(in: editor, app)
        scrollToTheTop(editor)
        app.buttons["Editor and Preview"].tap()
        let preview = app.webViews.firstMatch
        XCTAssertTrue(preview.staticTexts["Section 20"].waitForExistence(timeout: 10))

        editor.swipeUp(velocity: .slow)
        editor.swipeUp(velocity: .slow)
        sleep(2)
        let followedTheEditor = sectionAtThePreviewsTop(app)
        keep(app, "side-by-side-editor-leads")
        XCTAssertGreaterThan(followedTheEditor, 1, "the preview followed the editor")
        XCTAssertEqual(sectionAtTheEditorsTop(app), followedTheEditor, accuracy: 1, "the same block at the top of both")

        preview.swipeUp(velocity: .fast)
        sleep(3)
        let flung = sectionAtThePreviewsTop(app)
        keep(app, "side-by-side-preview-leads")
        XCTAssertGreaterThan(flung, followedTheEditor, "the preview was flung further down")
        XCTAssertEqual(sectionAtTheEditorsTop(app), flung, accuracy: 1, "the editor followed the preview")

        for _ in 0..<8 {
            editor.swipeUp(velocity: .fast)
        }
        sleep(3)
        keep(app, "side-by-side-at-the-end")
        let last = try XCTUnwrap(texts(in: preview).last { $0.label == "Text 20." })
        XCTAssertLessThanOrEqual(last.frame.maxY, preview.frame.maxY + 1, "the preview shows its last paragraph")

        for _ in 0..<8 {
            preview.swipeDown(velocity: .fast)
        }
        sleep(3)
        keep(app, "side-by-side-at-the-top")
        XCTAssertEqual(sectionAtThePreviewsTop(app), 0, "the preview is back at the top")
        XCTAssertEqual(sectionAtTheEditorsTop(app), 0, "and the editor too")

        app.buttons["Editor Only"].tap()
        editor.swipeUp(velocity: .slow)
        editor.swipeUp(velocity: .slow)
        editor.swipeUp(velocity: .slow)
        // With one pane the bar tucks itself away going down, and comes
        // back going up.
        editor.swipeDown(velocity: .slow)
        sleep(2)
        app.buttons["Editor and Preview"].tap()
        sleep(2)
        let cameSideBySide = sectionAtThePreviewsTop(app)
        keep(app, "side-by-side-again")
        XCTAssertGreaterThan(cameSideBySide, 1, "the preview went to the editor's block")
        XCTAssertEqual(sectionAtTheEditorsTop(app), cameSideBySide, accuracy: 1, "the same block at the top of both")
    }

    /// IPHONE-10.1 and 10.2 on the laptop, with the panes on the standing
    /// half.
    func testSideBySideThePanesScrollTogetherOnTheLaptop() throws {
        guard let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("only a phone that folds has the laptop posture")
        }
        let app = openNewDocument()
        let editor = app.textViews.firstMatch
        writeLongText(in: editor, app)
        hinge.angle = .pi / 2
        addTeardownBlock {
            hinge.angle = 0
            XCUIDevice.shared.orientation = .portrait
        }
        for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight, .portrait] {
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            let frame = app.windows.firstMatch.frame
            if frame.height > frame.width { break }
        }
        XCTAssertTrue(app.buttons["Tasks"].waitForExistence(timeout: 5), "held as a laptop")
        scrollToTheTop(editor)
        app.buttons["Editor and Preview"].tap()
        let preview = app.webViews.firstMatch
        XCTAssertTrue(preview.staticTexts["Section 20"].waitForExistence(timeout: 10))

        editor.swipeUp(velocity: .slow)
        editor.swipeUp(velocity: .slow)
        sleep(2)
        let followedTheEditor = sectionAtThePreviewsTop(app)
        keep(app, "laptop-editor-leads")
        XCTAssertGreaterThan(followedTheEditor, 1, "the preview followed the editor")
        XCTAssertEqual(sectionAtTheEditorsTop(app), followedTheEditor, accuracy: 1, "the same block at the top of both")

        preview.swipeUp(velocity: .slow)
        preview.swipeUp(velocity: .slow)
        sleep(2)
        let followedThePreview = sectionAtThePreviewsTop(app)
        keep(app, "laptop-preview-leads")
        XCTAssertGreaterThan(followedThePreview, followedTheEditor)
        XCTAssertEqual(sectionAtTheEditorsTop(app), followedThePreview, accuracy: 1, "the editor followed the preview")
    }

    /// Twenty sections of a heading and a line of text, several screens in
    /// either pane, laid out at other heights in the preview by its
    /// headings' margins. Typed, and never pasted: the simulator shares its
    /// pasteboard with the Mac's.
    private let longText = "# Scrolling\n\n" + (1...20).map { "## Section \($0)\n\nText \($0).\n\n" }.joined()

    /// In the editor, whichever mode was left from before, and with the
    /// keyboard down at the end.
    private func writeLongText(in editor: XCUIElement, _ app: XCUIApplication) {
        let toEditor = app.buttons["Editor Only"]
        if toEditor.waitForExistence(timeout: 5), !toEditor.isSelected {
            toEditor.tap()
        }
        editor.tap()
        editor.typeText(longText)
        XCTAssertEqual(editor.value as? String, longText)
        app.buttons["Hide keyboard"].tap()
    }

    /// Writing leaves the editor at the end, and the bar hidden as the text
    /// went up: scrolling back to the top brings the bar back.
    private func scrollToTheTop(_ editor: XCUIElement) {
        for _ in 0..<4 {
            editor.swipeDown(velocity: .fast)
        }
        sleep(2)
    }

    /// The static texts of `element`, read in one pass.
    private func texts(in element: XCUIElement) -> [(label: String, frame: CGRect)] {
        guard let snapshot = try? element.snapshot() else { return [] }
        var found: [(label: String, frame: CGRect)] = []
        func walk(_ node: XCUIElementSnapshot) {
            if node.elementType == .staticText {
                found.append((node.label, node.frame))
            }
            node.children.forEach(walk)
        }
        walk(snapshot)
        return found
    }

    /// The section whose block is at the top of the preview: the last
    /// heading at or above its top edge, 0 for the title's. The page runs
    /// on under the bar, so its top edge is the editor's, and a heading's
    /// text starts a little below the top of its block.
    private func sectionAtThePreviewsTop(_ app: XCUIApplication) -> Int {
        let preview = app.webViews.firstMatch
        let top = app.textViews.firstMatch.frame.minY + 16
        return texts(in: preview)
            .filter { $0.label.hasPrefix("Section ") && $0.frame.minY <= top }
            .compactMap { Int($0.label.dropFirst("Section ".count)) }
            .max() ?? 0
    }

    /// The section whose block is at the top of the editor: a tap there puts
    /// the caret in its first line, and a mark typed there tells which line
    /// that is. The mark comes out again.
    private func sectionAtTheEditorsTop(_ app: XCUIApplication) -> Int {
        let editor = app.textViews.firstMatch
        let keyboard = app.keyboards.firstMatch
        editor.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 60, dy: 30)).tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        editor.typeText("@")
        let lines = (editor.value as? String ?? "").components(separatedBy: "\n")
        editor.typeText(XCUIKeyboardKey.delete.rawValue)
        app.buttons["Hide keyboard"].tap()
        wait(for: [expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: keyboard)], timeout: 5)
        guard let marked = lines.firstIndex(where: { $0.contains("@") }) else { return -1 }
        return lines[...marked]
            .map { $0.replacingOccurrences(of: "@", with: "") }
            .last { $0.hasPrefix("## Section ") }
            .flatMap { Int($0.dropFirst("## Section ".count)) } ?? 0
    }

    /// Through the title's menu. The title is the only button that opens
    /// it: other tests leave "Untitled" documents behind, so the new one's
    /// number varies.
    private func rename(_ app: XCUIApplication, to new: String) {
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Untitled' OR label == 'gfm-tables-tasks'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the title shows the document's name")
        title.tap()
        app.buttons["Rename"].tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the name becomes a field")
        field.typeText(new + "\n")
        XCTAssertTrue(app.buttons[new].firstMatch.waitForExistence(timeout: 10), "the title shows \(new)")
    }

    private func openNewDocument() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        let create = app.buttons["New Document"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 15), "the list shows its New Document button")
        create.tap()
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout: 10), "the new document opens")
        return app
    }

    /// The system's back button, in the bar or, on a folded Duo, in the
    /// rail at the side.
    private func goBack(_ app: XCUIApplication) {
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Documents"].waitForExistence(timeout: 10), "back on the list")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
