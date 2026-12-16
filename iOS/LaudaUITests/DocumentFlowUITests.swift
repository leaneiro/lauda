import XCTest

/// Writes a new document from the Files browser, reads it in the preview and
/// jumps through the outline, keeping a picture of each step in the results,
/// in light and in dark.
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
        hinge.angle = 180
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

    private func openNewDocument() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()

        // A tap while the browser is still settling can go nowhere: tap again
        // until the new document opens.
        let create = app.buttons["Create Document"]
        XCTAssertTrue(create.waitForExistence(timeout: 15), "the document browser shows its create button")
        let outline = app.buttons["Outline"]
        for _ in 0..<3 where !outline.exists {
            create.tap()
            _ = outline.waitForExistence(timeout: 5)
        }
        XCTAssertTrue(outline.exists, "the new document opens")
        return app
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
