import XCTest

/// Scrolls the editor and the preview side by side on an iPhone Duo, open
/// flat or as a laptop, and reads where each pane stands: the preview by the
/// frames of its headings, the editor by the line under a point of it.
final class SideBySideScrollingUITests: XCTestCase {
    /// Lines 1 to 3 are front matter, as in the corpus's FAQ. The first
    /// twelve sections end in blank lines the preview folds away, so there
    /// the editor runs taller than the preview and a scroll by proportion
    /// would leave the line.
    private let longText = (["---\nTitle: Sync notes\n---", "# Sync notes"] + (1...30).map { number in
        "## Section \(number)\n\nNotes for part \(number)." + String(repeating: "\n", count: number <= 12 ? 4 : 0)
    }).joined(separator: "\n\n")
    private let fieldNotes = "# Field notes\n\nA short document with **bold** text.\n\n- the first item\nthe second\n\n## A second section\n\nThe end."
    private let marker = "QZX"

    override func setUp() {
        continueAfterFailure = false
    }

    /// IPHONE-10.1: the block of the editor's top line comes to the top of
    /// the preview, the editor back at the top brings the preview to the
    /// top, and the bar has no button to unlink the panes.
    func testScrollingTheEditorBringsThePreviewAlong() throws {
        let app = try openSideBySide()
        let editor = typeLongDocument(app)
        fling(editor, toTheEnd: false)
        drag(editor, times: 3)
        let preview = try previewTopSection(app)
        keep(app, "sync-editor-leads")
        let line = editorSection(app, atY: visibleTop(of: editor, app) + 14)
        assertSameSection(editor: line, preview: preview, "scrolling the editor")

        fling(editor, toTheEnd: false)
        keep(app, "sync-editor-back-at-top")
        assertPreviewAtTop(app, "the editor back at the top brings the preview to the top")

        let bar = app.buttons["Outline"].frame
        let known: Set = ["Outline", "Editor Only", "Editor and Preview", "Preview Only"]
        let others = app.buttons.allElementsBoundByIndex
            .filter { (bar.minY...bar.maxY).contains($0.frame.midY) }
            .filter { $0.identifier != "BackButton" && !$0.label.hasPrefix("Untitled") && !known.contains($0.label) }
            .map(\.label)
        XCTAssertEqual(others, [], "the bar has no button to unlink the panes")
    }

    /// IPHONE-10.2: the line of the preview's top block comes to the top of
    /// the editor, and the preview back at the top brings the editor to its
    /// first line, with the front matter in sight.
    func testScrollingThePreviewBringsTheEditorAlong() throws {
        let app = try openSideBySide()
        let editor = typeLongDocument(app)
        let web = app.webViews.firstMatch
        fling(web, toTheEnd: false)
        drag(web, times: 3)
        let preview = try previewTopSection(app)
        keep(app, "sync-preview-leads")
        let line = editorSection(app, atY: visibleTop(of: editor, app) + 14)
        assertSameSection(editor: line, preview: preview, "scrolling the preview")

        fling(web, toTheEnd: false)
        keep(app, "sync-preview-back-at-top")
        let top = markedLine(app, atY: visibleTop(of: editor, app) + 14)
        XCTAssertEqual(top.number, 0, "the preview back at the top brings the editor to its first line, not \"\(top.lines[top.number])\"")
    }

    /// IPHONE-10.3: either pane at its end brings the other to its end, the
    /// last paragraph in the preview and the last line in the editor.
    func testTheEndOfEitherPaneBringsTheOtherToItsEnd() throws {
        let app = try openSideBySide()
        let editor = typeLongDocument(app)
        let web = app.webViews.firstMatch
        fling(editor, toTheEnd: false)
        fling(editor, toTheEnd: true)
        assertLastParagraphShows(app, "the editor at its end brings the preview to its end")
        keep(app, "sync-editor-at-the-end")
        XCTAssertEqual(editorSection(app, atY: visibleBottom(of: editor, app) - 16), 30, "the editor is at its end")

        fling(editor, toTheEnd: false)
        assertPreviewAtTop(app, "the preview follows the editor back to the top")
        fling(web, toTheEnd: true)
        assertLastParagraphShows(app, "the preview is at its end")
        keep(app, "sync-preview-at-the-end")
        XCTAssertEqual(editorSection(app, atY: visibleBottom(of: editor, app) - 16), 30, "the preview at its end brings the editor to its end")
    }

    /// IPHONE-10.3: "Field notes" fits whole in both panes on the open Duo,
    /// so neither scrolls and both stay at the top.
    func testADocumentThatFitsStaysAtTheTop() throws {
        let app = try openSideBySide()
        let editor = write(fieldNotes, in: app)
        let web = app.webViews.firstMatch
        let title = app.webViews.staticTexts["Field notes"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the preview shows the document")
        sleep(2)
        let resting = title.frame.minY
        XCTAssertGreaterThanOrEqual(resting, visibleTop(of: web, app) - 1, "the preview starts at the top")

        drag(editor, times: 1)
        drag(web, times: 1)
        keep(app, "sync-fits-whole")
        XCTAssertEqual(title.frame.minY, resting, accuracy: 2, "the preview stays at the top")
        let top = markedLine(app, atY: visibleTop(of: editor, app) + 14)
        XCTAssertEqual(top.number, 0, "the editor stays at its first line, not \"\(top.lines[top.number])\"")
    }

    /// IPHONE-10.4: the pane that joins comes to the block of the pane that
    /// was showing, from "Editor Only", from "Preview Only" and from the Duo
    /// closed on the editor.
    func testThePaneThatJoinsComesToTheSameBlock() throws {
        let app = try openSideBySide(mode: "Editor Only")
        let editor = typeLongDocument(app)
        let web = app.webViews.firstMatch
        let split = app.buttons["Editor and Preview"]
        fling(editor, toTheEnd: false)
        drag(editor, times: 3)
        split.tap()
        sleep(2)
        let joined = try previewTopSection(app)
        keep(app, "sync-joined-from-the-editor")
        let line = editorSection(app, atY: visibleTop(of: editor, app) + 14)
        assertSameSection(editor: line, preview: joined, "from Editor Only")

        app.buttons["Preview Only"].tap()
        fling(web, toTheEnd: false)
        drag(web, times: 3)
        let showing = try previewTopSection(app)
        split.tap()
        sleep(2)
        keep(app, "sync-joined-from-the-preview")
        let lineFromPreview = editorSection(app, atY: visibleTop(of: editor, app) + 14)
        assertSameSection(editor: lineFromPreview, preview: showing, "from Preview Only")

        XCUIDevice.shared.hinge?.angle = 0
        XCTAssertTrue(split.waitForNonExistence(timeout: 10), "closed, one pane")
        drag(editor, times: 3)
        XCUIDevice.shared.hinge?.angle = .pi
        XCTAssertTrue(split.waitForExistence(timeout: 10), "open again, both panes")
        sleep(2)
        let opened = try previewTopSection(app)
        keep(app, "sync-joined-on-opening")
        let lineOnOpening = editorSection(app, atY: visibleTop(of: editor, app) + 14)
        XCTAssertNotEqual(lineOnOpening, lineFromPreview, "the editor scrolled while closed")
        assertSameSection(editor: lineOnOpening, preview: opened, "from the Duo closed")
    }

    /// IPHONE-10.1 and 10.2 without a loop: a second after the panes
    /// settle, the preview has not moved, whichever pane was scrolled.
    func testThePanesStayPutOnceSettled() throws {
        let app = try openSideBySide()
        let editor = typeLongDocument(app)
        fling(editor, toTheEnd: false)
        drag(editor, times: 3)
        try assertStill(app, "after scrolling the editor")
        drag(app.webViews.firstMatch, times: 3)
        try assertStill(app, "after scrolling the preview")
    }

    /// IPHONE-10.1 on the laptop: the two panes on the standing half scroll
    /// together as on the Duo open flat.
    func testScrollingTheEditorBringsThePreviewAlongOnTheLaptop() throws {
        let app = try openSideBySide(laptop: true)
        let editor = typeLongDocument(app)
        let web = app.webViews.firstMatch
        let screen = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(web.frame.maxY, screen.midY, "the panes are on the standing half")
        XCTAssertGreaterThanOrEqual(web.frame.minX, editor.frame.maxX - 1, "the panes are side by side")
        fling(editor, toTheEnd: false)
        drag(editor, times: 3)
        let preview = try previewTopSection(app)
        keep(app, "sync-laptop-editor-leads")
        let line = editorSection(app, atY: visibleTop(of: editor, app) + 14)
        assertSameSection(editor: line, preview: preview, "scrolling the editor on the laptop")
    }

    /// IPHONE-05.3 side by side: a heading picked in the outline comes to
    /// the top of the editor and of the preview.
    func testTheOutlineTakesBothPanesToTheHeading() throws {
        let app = try openSideBySide()
        let editor = typeLongDocument(app)
        let web = app.webViews.firstMatch
        app.buttons["Outline"].tap()
        let row = app.buttons["Section 4"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the outline lists the sections")
        row.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "the outline closes")
        sleep(2)
        keep(app, "sync-outline-jump")
        let heading = app.webViews.staticTexts["Section 4"].firstMatch.frame
        let top = visibleTop(of: web, app)
        XCTAssertGreaterThanOrEqual(heading.minY, top - 2, "Section 4 shows in the preview")
        XCTAssertLessThanOrEqual(heading.minY, top + web.frame.height / 3, "Section 4 is in the top third of the preview")
        XCTAssertEqual(editorSection(app, atY: visibleTop(of: editor, app) + 14), 4, "the heading's line is at the top of the editor")
    }

    private func assertSameSection(editor: Int, preview: Int, _ moment: String) {
        XCTAssertGreaterThanOrEqual(max(editor, preview), 2, "\(moment): the pane left the top")
        XCTAssertLessThanOrEqual(abs(editor - preview), 1, "\(moment): Section \(editor) tops the editor, Section \(preview) the preview")
    }

    private func assertPreviewAtTop(_ app: XCUIApplication, _ message: String) {
        let title = app.webViews.staticTexts["Sync notes"].firstMatch.frame
        XCTAssertGreaterThanOrEqual(title.minY, visibleTop(of: app.webViews.firstMatch, app) - 1, message)
    }

    private func assertLastParagraphShows(_ app: XCUIApplication, _ message: String) {
        let web = app.webViews.firstMatch
        let last = app.webViews.staticTexts["Notes for part 30."].firstMatch.frame
        XCTAssertGreaterThanOrEqual(last.minY, visibleTop(of: web, app) - 1, message)
        XCTAssertLessThanOrEqual(last.maxY, visibleBottom(of: web, app) + 1, message)
    }

    private func assertStill(_ app: XCUIApplication, _ moment: String) throws {
        let settled = try previewHeadings(app)
        XCTAssertFalse(settled.isEmpty, "the preview shows its headings")
        sleep(1)
        let later = try previewHeadings(app)
        let moved = settled.filter { abs($0.value.minY - (later[$0.key]?.minY ?? .infinity)) > 1 }.keys.sorted()
        XCTAssertEqual(moved, [], "the preview moved on its own \(moment)")
    }

    /// The "Section" headings of the preview and where they stand, from one
    /// snapshot of the web view.
    private func previewHeadings(_ app: XCUIApplication) throws -> [Int: CGRect] {
        var headings: [Int: CGRect] = [:]
        var pending: [any XCUIElementSnapshot] = try [app.webViews.firstMatch.snapshot()]
        while let node = pending.popLast() {
            pending += node.children
            if node.elementType == .staticText, node.label.hasPrefix("Section "), let number = Int(node.label.dropFirst("Section ".count)) {
                headings[number] = node.frame
            }
        }
        return headings
    }

    /// The last heading at or above the preview's top, give or take the
    /// heading's own margin.
    private func previewTopSection(_ app: XCUIApplication) throws -> Int {
        let top = visibleTop(of: app.webViews.firstMatch, app)
        return try previewHeadings(app).filter { $0.value.minY <= top + 40 }.keys.max() ?? 0
    }

    private func editorSection(_ app: XCUIApplication, atY y: CGFloat) -> Int {
        let mark = markedLine(app, atY: y)
        let heading = mark.lines[...mark.number].last { $0.hasPrefix("## Section ") }
        return heading.flatMap { Int($0.dropFirst("## Section ".count)) } ?? 0
    }

    /// The line of the editor under a height, found by typing a marker there
    /// and taking it out: the text view tells its text, not its scroll.
    private func markedLine(_ app: XCUIApplication, atY y: CGFloat) -> (number: Int, lines: [String]) {
        let editor = app.textViews.firstMatch
        editor.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 40, dy: y - editor.frame.minY)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the editor takes the keyboard")
        editor.typeText(marker)
        let text = editor.value as? String ?? ""
        editor.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: marker.count))
        hideKeyboard(app)
        let before = text.components(separatedBy: marker).first ?? text
        XCTAssertNotEqual(before, text, "the marker lands in the text")
        let lines = text.replacingOccurrences(of: marker, with: "").components(separatedBy: "\n")
        return (before.filter { $0 == "\n" }.count, lines)
    }

    /// Under the bar, whether or not the pane runs beneath it. Open flat
    /// like a book, the bar's buttons stand in the rail at the side, and
    /// nothing is over the pane.
    private func visibleTop(of pane: XCUIElement, _ app: XCUIApplication) -> CGFloat {
        let window = app.windows.firstMatch.frame
        guard window.height > window.width else { return pane.frame.minY }
        return max(pane.frame.minY, app.buttons["Outline"].frame.maxY + 6)
    }

    /// Above the counts, whether or not they sit over the pane.
    private func visibleBottom(of pane: XCUIElement, _ app: XCUIApplication) -> CGFloat {
        let counts = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'characters'")).firstMatch
        return counts.exists ? min(pane.frame.maxY, counts.frame.minY) : pane.frame.maxY
    }

    /// Off the middle of the screen, where the open Duo has its fold, and
    /// held at the end so the pane stops where the finger does.
    private func drag(_ pane: XCUIElement, times: Int) {
        let low = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8))
        let high = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.35))
        for _ in 0..<times {
            low.press(forDuration: 0.1, thenDragTo: high, withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        sleep(2)
    }

    private func fling(_ pane: XCUIElement, toTheEnd: Bool) {
        let low = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8))
        let high = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.35))
        for _ in 0..<8 {
            (toTheEnd ? low : high).press(forDuration: 0.05, thenDragTo: toTheEnd ? high : low, withVelocity: .fast, thenHoldForDuration: 0)
        }
        sleep(2)
    }

    private func typeLongDocument(_ app: XCUIApplication) -> XCUIElement {
        let editor = write(longText, in: app)
        XCTAssertEqual(editor.value as? String, longText, "the document reads as typed")
        return editor
    }

    private func write(_ text: String, in app: XCUIApplication) -> XCUIElement {
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the editor takes the keyboard")
        editor.typeText(text)
        hideKeyboard(app)
        return editor
    }

    private func hideKeyboard(_ app: XCUIApplication) {
        app.buttons["Hide keyboard"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard goes down")
        sleep(1)
    }

    /// Open flat, or half folded and held upright as a laptop, in the given
    /// mode.
    private func openSideBySide(laptop: Bool = false, mode: String = "Editor and Preview") throws -> XCUIApplication {
        guard let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("only a phone that unfolds shows the panes side by side")
        }
        addTeardownBlock {
            hinge.angle = 0
            XCUIDevice.shared.orientation = .portrait
        }
        let app = openNewDocument()
        hinge.angle = laptop ? .pi / 2 : .pi
        if laptop {
            for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight, .portrait] {
                XCUIDevice.shared.orientation = orientation
                sleep(2)
                let frame = app.windows.firstMatch.frame
                if frame.height > frame.width { break }
            }
            let screen = app.windows.firstMatch.frame
            XCTAssertGreaterThan(screen.height, screen.width, "held upright, half folded")
        }
        let button = app.buttons[mode]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "the open screen shows the three modes")
        button.tap()
        XCTAssertTrue(button.isSelected, "\(mode) is chosen")
        return app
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

    private func keep(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
