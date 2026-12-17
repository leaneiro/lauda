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
