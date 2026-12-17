import XCTest

final class PaneChainUITests: XCTestCase {
    private let longText = (["---\nTitle: Chain notes\n---", "# Chain notes"] + (1...30).map { number in
        "## Section \(number)\n\nNotes for part \(number)." + String(repeating: "\n", count: number <= 12 ? 4 : 0)
    }).joined(separator: "\n\n")
    private let fieldNotes = "# Field notes\n\nA short document with **bold** text.\n\n- the first item\nthe second\n\n## A second section\n\nThe end."
    private let tallHeadings = (1...14).map { number in
        "# Heading \(number < 10 ? "0" : "")\(number) runs long across the preview"
    }.joined(separator: "\n")
    private let marker = "QZX"
    private let chainWhileLinked = "Scroll the panes separately"
    private let chainWhileLoose = "Scroll the panes together"
    private let rowKeys = ["Heading", "Bold", "Italic", "Link", "Code", "Quote", "Bulleted list", "Task list", "Hide keyboard"]
    private let deckOnlyKeys = ["List", "Tasks", "Outdent", "Indent", "Undo", "Redo"]

    override func setUp() {
        continueAfterFailure = false
    }

    /// IPHONE-10.5.
    func testChainStandsOnTheFoldWhileBothPanesScroll() throws {
        let app = try openSideBySide()
        typeLongDocument(app)
        let chain = app.buttons[chainWhileLinked]
        XCTAssertTrue(chain.waitForExistence(timeout: 5), "with both panes scrolling, the chain shows")

        choose("Editor Only", in: app)
        XCTAssertTrue(chain.waitForNonExistence(timeout: 5), "Editor Only has no chain")
        XCTAssertFalse(app.buttons[chainWhileLoose].exists, "Editor Only has no chain")

        choose("Editor and Preview", in: app)
        XCTAssertTrue(chain.waitForExistence(timeout: 5), "side by side again, the chain shows")
        sleep(5)
        keep(app, "chain-on-the-fold")
        XCTAssertTrue(chain.isHittable, "the chain stays in sight without a touch")
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(chain.frame.midX, window.midX, accuracy: 1.5, "the chain stands on the fold")
        XCTAssertEqual(chain.frame.midY, lineMiddle(app), accuracy: 2, "the chain stands in the middle of the line between the panes")
        XCTAssertEqual(chain.frame.width, chain.frame.height, accuracy: 1, "the chain is a round button")
    }

    /// IPHONE-10.5.
    func testChainStandsBetweenThePanesOnTheLaptop() throws {
        let app = try openSideBySide(laptop: true)
        typeLongDocument(app)
        let chain = app.buttons[chainWhileLinked]
        XCTAssertTrue(chain.waitForExistence(timeout: 5), "with both panes scrolling, the chain shows")
        sleep(2)
        keep(app, "chain-on-the-laptop")
        XCTAssertTrue(chain.isHittable, "the chain is in sight")
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(chain.frame.midX, window.midX, accuracy: 1.5, "the chain stands on the line between the panes")
        XCTAssertLessThanOrEqual(chain.frame.maxY, window.midY - 20, "the chain is on the standing half, above the fold")
        XCTAssertEqual(chain.frame.midY, lineMiddle(app), accuracy: 2, "the chain stands in the middle of the line between the panes")
    }

    /// IPHONE-10.5.
    func testNoChainWhileAPaneHasNothingToScroll() throws {
        let app = try openSideBySide()
        write(fieldNotes, in: app)
        XCTAssertTrue(app.webViews.staticTexts["Field notes"].firstMatch.waitForExistence(timeout: 10), "the preview shows the document")
        sleep(2)
        keep(app, "no-chain-field-notes")
        assertNoChain(app, "Field notes fits whole in both panes")

        goBack(app)
        app.buttons["New Document"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout: 10), "the new document opens")
        choose("Editor and Preview", in: app)
        write(tallHeadings, in: app)
        let web = app.webViews.firstMatch
        let first = app.webViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Heading 01'")).firstMatch
        let last = app.webViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Heading 14'")).firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 10), "the preview shows the headings")
        sleep(2)
        let overflows = first.frame.minY < visibleTop(of: web, app) - 1 || last.frame.maxY > visibleBottom(of: web, app) + 1
        XCTAssertTrue(overflows, "the preview has more than fits in it")
        keep(app, "no-chain-only-the-preview-scrolls")
        assertNoChain(app, "only the preview has more than fits")
    }

    /// IPHONE-10.6.
    func testChainIsNamedForWhatATapDoes() throws {
        let app = try openSideBySide()
        typeLongDocument(app)
        let linked = app.buttons[chainWhileLinked]
        XCTAssertTrue(linked.waitForExistence(timeout: 5), "linked, the chain reads \"\(chainWhileLinked)\"")
        XCTAssertFalse(app.buttons[chainWhileLoose].exists, "linked, only one name")
        linked.tap()
        XCTAssertTrue(app.buttons[chainWhileLoose].waitForExistence(timeout: 5), "loose, the chain reads \"\(chainWhileLoose)\"")
        XCTAssertFalse(linked.exists, "loose, only one name")
        keep(app, "chain-named-loose")
    }

    /// IPHONE-10.7.
    func testLoosePanesScrollAlone() throws {
        let app = try openSideBySide()
        let editor = typeLongDocument(app)
        let web = app.webViews.firstMatch
        fling(editor, toTheEnd: false)
        assertPreviewAtTop(app, "both panes start at the top")
        unlink(app)

        drag(editor, times: 3)
        keep(app, "loose-editor-scrolled")
        assertPreviewAtTop(app, "the preview stays at the top while the editor scrolls alone")
        XCTAssertTrue(app.buttons[chainWhileLoose].exists, "the chain stays open")
        let line = editorSection(app, atY: visibleTop(of: editor, app) + 14)
        XCTAssertGreaterThanOrEqual(line, 2, "the editor left the top")

        fling(web, toTheEnd: true)
        keep(app, "loose-preview-at-the-end")
        assertLastParagraphShows(app, "the preview is at its end")
        XCTAssertEqual(editorSection(app, atY: visibleTop(of: editor, app) + 14), line, "the editor stays at Section \(line) while the preview scrolls alone")
    }

    /// IPHONE-10.8.
    func testLinkingAgainBringsTheEditorToThePreview() throws {
        let app = try openSideBySide()
        let editor = typeLongDocument(app)
        let web = app.webViews.firstMatch
        fling(editor, toTheEnd: false)
        unlink(app)
        drag(web, times: 3)
        fling(editor, toTheEnd: true)
        let preview = try previewTopSection(app)
        let before = editorSection(app, atY: visibleTop(of: editor, app) + 14)
        XCTAssertGreaterThan(before - preview, 1, "the editor stands at Section \(before), past the preview's Section \(preview)")
        let resting = try previewHeadings(app)
        keep(app, "loose-before-linking")

        app.buttons[chainWhileLoose].tap()
        XCTAssertTrue(app.buttons[chainWhileLinked].waitForExistence(timeout: 5), "the chain closes")
        sleep(2)
        keep(app, "linked-again")
        let after = try previewHeadings(app)
        let moved = resting.filter { abs($0.value.minY - (after[$0.key]?.minY ?? .infinity)) > 2 }.keys.sorted()
        XCTAssertEqual(moved, [], "the preview stays where it was")
        let line = editorSection(app, atY: visibleTop(of: editor, app) + 14)
        XCTAssertLessThanOrEqual(abs(line - preview), 1, "the editor comes to Section \(preview), the preview's top block, and stands at Section \(line)")

        drag(editor, times: 3)
        let followed = try previewTopSection(app)
        XCTAssertNotEqual(followed, preview, "the preview follows the editor")
        assertSameSection(editor: editorSection(app, atY: visibleTop(of: editor, app) + 14), preview: followed, "scrolling the editor once linked again")
    }

    /// IPHONE-10.9.
    func testPanesOpenLinkedAndStayAsTheChainLeftThem() throws {
        let app = try openSideBySide()
        typeLongDocument(app)
        XCTAssertTrue(app.buttons[chainWhileLinked].waitForExistence(timeout: 5), "the document starts with the panes linked")
        unlink(app)

        choose("Editor Only", in: app)
        choose("Editor and Preview", in: app)
        XCTAssertTrue(app.buttons[chainWhileLoose].waitForExistence(timeout: 5), "still loose after changing the mode")
        XCTAssertFalse(app.buttons[chainWhileLinked].exists, "still loose after changing the mode")

        let split = app.buttons["Editor and Preview"]
        XCUIDevice.shared.hinge?.angle = 0
        XCTAssertTrue(split.waitForNonExistence(timeout: 10), "closed, one pane")
        assertNoChain(app, "closed, one pane")
        XCUIDevice.shared.hinge?.angle = .pi
        XCTAssertTrue(split.waitForExistence(timeout: 10), "open again, both panes")
        XCTAssertTrue(app.buttons[chainWhileLoose].waitForExistence(timeout: 5), "still loose after closing and opening the Duo")
        keep(app, "loose-after-folding")

        goBack(app)
        let edit = app.buttons["Edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10), "the document is still the selected one")
        edit.tap()
        XCTAssertTrue(app.buttons["Outline"].waitForExistence(timeout: 10), "the document opens again")
        XCTAssertTrue((app.textViews.firstMatch.value as? String ?? "").hasSuffix("Notes for part 30."), "the same document opens")
        XCTAssertTrue(app.buttons[chainWhileLinked].waitForExistence(timeout: 10), "opened again, the panes are linked")
        keep(app, "linked-on-opening-again")
    }

    /// IPHONE-10.4.
    func testLoosePanesLeaveThePreviewWhereItWas() throws {
        let app = try openSideBySide()
        let editor = typeLongDocument(app)
        fling(editor, toTheEnd: false)
        assertPreviewAtTop(app, "both panes start at the top")
        unlink(app)

        choose("Editor Only", in: app)
        drag(editor, times: 4)
        let line = editorSection(app, atY: visibleTop(of: editor, app) + 14)
        XCTAssertGreaterThanOrEqual(line, 2, "the editor left the top")
        choose("Editor and Preview", in: app)
        sleep(2)
        keep(app, "loose-side-by-side-from-the-editor")
        assertPreviewAtTop(app, "loose, the preview stays where it was instead of going to Section \(line)")
        XCTAssertTrue(app.buttons[chainWhileLoose].exists, "the panes are still loose")
        XCTAssertLessThanOrEqual(abs(editorSection(app, atY: visibleTop(of: editor, app) + 14) - line), 1, "the editor keeps its scroll")
    }

    /// IPHONE-05.3.
    func testOutlineTakesLoosePanesToTheHeading() throws {
        let app = try openSideBySide()
        let editor = typeLongDocument(app)
        let web = app.webViews.firstMatch
        fling(editor, toTheEnd: false)
        unlink(app)

        jump(app, to: "Section 20")
        keep(app, "loose-outline-jump")
        let heading = app.webViews.staticTexts["Section 20"].firstMatch
        XCTAssertGreaterThanOrEqual(heading.frame.minY, visibleTop(of: web, app) - 2, "Section 20 shows in the preview")
        XCTAssertLessThanOrEqual(heading.frame.maxY, visibleBottom(of: web, app) + 2, "Section 20 shows in the preview")
        XCTAssertTrue(app.buttons[chainWhileLoose].exists, "the panes stay loose")
        XCTAssertEqual(editorSection(app, atY: visibleTop(of: editor, app) + 14), 20, "the heading's line is at the top of the editor")

        let resting = heading.frame.minY
        drag(editor, times: 2)
        XCTAssertEqual(heading.frame.minY, resting, accuracy: 2, "the preview stays put while the editor scrolls alone")
    }

    /// IPHONE-02.5.
    func testOnePaneShowsThePaneThatAppearsAtTheBlockInSight() throws {
        XCUIDevice.shared.hinge?.angle = 0
        let app = openNewDocument()
        choose("Editor Only", in: app)
        let editor = typeLongDocument(app)
        let web = app.webViews.firstMatch
        fling(editor, toTheEnd: false)
        drag(editor, times: 3)
        let line = editorSection(app, atY: visibleTop(of: editor, app) + 14)

        choose("Preview Only", in: app)
        sleep(2)
        keep(app, "one-pane-preview-from-the-editor")
        let preview = try previewTopSection(app)
        assertSameSection(editor: line, preview: preview, "from Editor Only to Preview Only")

        drag(web, times: 3)
        let further = try previewTopSection(app)
        XCTAssertGreaterThan(further, preview, "the preview scrolled on")
        choose("Editor Only", in: app)
        sleep(2)
        keep(app, "one-pane-editor-from-the-preview")
        assertSameSection(editor: editorSection(app, atY: visibleTop(of: editor, app) + 14), preview: further, "from Preview Only to Editor Only")
    }

    /// IPHONE-02.5.
    func testTwoPanesShowThePaneThatAppearsAtTheBlockInSight() throws {
        let app = try openSideBySide()
        let editor = typeLongDocument(app)
        let web = app.webViews.firstMatch
        fling(editor, toTheEnd: false)

        choose("Preview Only", in: app)
        drag(web, times: 3)
        let preview = try previewTopSection(app)
        choose("Editor Only", in: app)
        sleep(2)
        keep(app, "two-panes-editor-from-the-preview")
        assertSameSection(editor: editorSection(app, atY: visibleTop(of: editor, app) + 14), preview: preview, "from Preview Only to Editor Only")

        choose("Editor and Preview", in: app)
        drag(editor, times: 3)
        let line = editorSection(app, atY: visibleTop(of: editor, app) + 14)
        XCTAssertGreaterThan(line, preview, "the editor scrolled on")
        choose("Preview Only", in: app)
        sleep(2)
        keep(app, "two-panes-preview-from-side-by-side")
        assertSameSection(editor: line, preview: try previewTopSection(app), "from Editor and Preview to Preview Only")
    }

    /// IPHONE-02.5.
    func testLoosePanesShowThePaneThatAppearsWhereItWas() throws {
        let app = try openSideBySide()
        let editor = typeLongDocument(app)
        let web = app.webViews.firstMatch
        fling(editor, toTheEnd: false)
        unlink(app)
        drag(editor, times: 3)
        let line = editorSection(app, atY: visibleTop(of: editor, app) + 14)
        XCTAssertGreaterThanOrEqual(line, 2, "the editor left the top")
        assertPreviewAtTop(app, "loose, the preview stays at the top")

        let split = app.buttons["Editor and Preview"]
        XCUIDevice.shared.hinge?.angle = 0
        XCTAssertTrue(split.waitForNonExistence(timeout: 10), "closed, one pane")
        choose("Preview Only", in: app)
        sleep(2)
        keep(app, "loose-preview-after-folding")
        let title = app.webViews.staticTexts["Chain notes"].firstMatch
        let shown = title.frame.minY
        fling(web, toTheEnd: false)
        XCTAssertEqual(shown, title.frame.minY, accuracy: 2, "loose, the preview shows at its top, where it was, and not at Section \(line)")

        choose("Editor Only", in: app)
        sleep(2)
        keep(app, "loose-editor-after-folding")
        XCTAssertLessThanOrEqual(abs(editorSection(app, atY: visibleTop(of: editor, app) + 14) - line), 1, "loose, the editor shows at Section \(line), where it was")
    }

    /// IPHONE-02.5.
    func testUndoOutlivesTheModeChange() throws {
        let app = try openSideBySide(laptop: true)
        let editor = write(fieldNotes, in: app)
        let before = editor.value as? String ?? ""
        focusEditor(app)
        editor.typeText("x")
        hideKeyboard(app)
        XCTAssertNotEqual(editor.value as? String, before, "the x is in the text")

        choose("Preview Only", in: app)
        choose("Editor Only", in: app)
        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "with the keyboard down, the twelve keys show")
        XCTAssertTrue(undo.isEnabled, "after the mode change there is still something to undo")
        undo.tap()
        keep(app, "undo-after-the-mode-change")
        XCTAssertEqual(editor.value as? String, before, "undo takes the x out")
    }

    /// IPHONE-02.8.
    func testBarStaysWhileOnePaneScrolls() throws {
        XCUIDevice.shared.hinge?.angle = 0
        let app = openNewDocument()
        choose("Editor Only", in: app)
        let editor = typeLongDocument(app)
        fling(editor, toTheEnd: false)
        let editorBar = barFrames(app, modes: ["Editor Only", "Preview Only"])
        drag(editor, times: 4)
        keep(app, "bar-one-pane-editor")
        assertBarInPlace(app, editorBar, "scrolling the editor down")
        jump(app, to: "Section 20")
        keep(app, "bar-one-pane-jump")
        assertBarInPlace(app, editorBar, "after the outline's jump")

        choose("Preview Only", in: app)
        let web = app.webViews.firstMatch
        XCTAssertTrue(app.webViews.staticTexts["Chain notes"].firstMatch.waitForExistence(timeout: 10), "the preview shows the document")
        fling(web, toTheEnd: false)
        let previewBar = barFrames(app, modes: ["Editor Only", "Preview Only"])
        drag(web, times: 4)
        keep(app, "bar-one-pane-preview")
        assertBarInPlace(app, previewBar, "scrolling the preview down")
    }

    /// IPHONE-02.8.
    func testBarStaysWhileThePanesScrollSideBySide() throws {
        let app = try openSideBySide()
        let editor = typeLongDocument(app)
        let web = app.webViews.firstMatch
        fling(editor, toTheEnd: false)
        let bar = barFrames(app, modes: ["Editor Only", "Editor and Preview", "Preview Only"])
        drag(web, times: 4)
        keep(app, "bar-side-by-side-preview")
        assertBarInPlace(app, bar, "scrolling the preview")
        drag(editor, times: 4)
        assertBarInPlace(app, bar, "scrolling the editor")
        jump(app, to: "Section 20")
        keep(app, "bar-side-by-side-jump")
        assertBarInPlace(app, bar, "after the outline's jump")
    }

    /// IPHONE-09.7.
    func testRowStandsAboveTheFoldWithTheKeyboardUp() throws {
        let app = try openSideBySide(laptop: true)
        let editor = focusEditor(app)
        try requireScreenKeyboard(app)
        editor.typeText(fieldNotes)
        sleep(1)
        keep(app, "laptop-row-above-the-fold")
        let screen = app.windows.firstMatch.frame
        let foldTop = screen.midY - 20
        let foldBottom = screen.midY + 20
        let keyboard = app.keyboards.firstMatch
        XCTAssertGreaterThanOrEqual(keyboard.frame.minY, foldBottom - 1, "the keyboard keeps to the base")
        for name in deckOnlyKeys {
            XCTAssertFalse(app.buttons[name].exists, "the twelve keys make way for the keyboard, and \(name) still shows")
        }

        let keys = rowKeys.map { app.buttons[$0].firstMatch }
        for (name, key) in zip(rowKeys, keys) {
            XCTAssertTrue(key.isHittable, "\(name) is in sight")
            XCTAssertLessThanOrEqual(key.frame.maxY, foldTop + 1, "\(name) is above the fold")
        }
        for (left, right) in zip(keys, keys.dropFirst()) {
            XCTAssertLessThan(left.frame.midX, right.frame.midX, "\(left.label) comes before \(right.label)")
        }
        let rowTop = keys.map(\.frame.minY).min() ?? 0
        let rowBottom = keys.map(\.frame.maxY).max() ?? 0
        XCTAssertLessThanOrEqual(foldTop - rowBottom, 24, "the row stands right above the fold, \(foldTop - rowBottom) points from it")
        let counts = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'characters'")).firstMatch
        XCTAssertTrue(counts.exists, "the counts stay")
        XCTAssertLessThanOrEqual(counts.frame.maxY, rowTop + 1, "the row stands under the counts, clear of them")
        XCTAssertLessThanOrEqual(app.webViews.firstMatch.frame.maxY, rowTop + 1, "the row leaves the preview clear")
        XCTAssertLessThanOrEqual(editor.frame.maxY, rowTop + 1, "the row leaves the editor clear")

        app.buttons["Hide keyboard"].tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "the keyboard goes down")
        XCTAssertTrue(app.buttons["Hide keyboard"].waitForNonExistence(timeout: 5), "the row leaves the standing half")
        XCTAssertFalse(app.buttons["Bulleted list"].exists, "the row leaves the standing half")
        XCTAssertTrue(app.buttons["Tasks"].waitForExistence(timeout: 5), "the twelve keys come back")
        let heading = app.buttons["Heading"].firstMatch
        XCTAssertGreaterThanOrEqual(heading.frame.minY, foldBottom - 1, "the twelve keys are below the fold")
        XCTAssertLessThanOrEqual(heading.frame.minY - foldBottom, 24, "the twelve keys are right below the fold")
        keep(app, "laptop-deck-back")
    }

    /// IPHONE-09.7.
    func testRowStaysAboveTheFoldOverTheEmojiKeyboard() throws {
        let app = try openSideBySide(laptop: true)
        focusEditor(app)
        try requireScreenKeyboard(app)
        guard let emoji = ["Emoji", "Next keyboard"].map({ app.keyboards.buttons[$0] }).first(where: \.exists) else {
            throw XCTSkip("the keyboard shows no key to the emoji keyboard")
        }
        // On the laptop the system tells the keyboard's keys from the fold
        // down, whatever the keyboard's height, and the emoji key's frame
        // lands below the screen, where no tap reaches it.
        guard emoji.frame.maxY <= app.windows.firstMatch.frame.maxY else {
            throw XCTSkip("the laptop's emoji key is reported off the screen, at \(emoji.frame.minY) points")
        }
        addTeardownBlock {
            let keyboard = XCUIApplication().keyboards.firstMatch
            for name in ["ABC", "Next keyboard"] where keyboard.buttons[name].exists {
                keyboard.buttons[name].tap()
                break
            }
        }
        emoji.tap()
        sleep(1)
        keep(app, "laptop-row-over-emoji")
        let foldTop = app.windows.firstMatch.frame.midY - 20
        for name in rowKeys {
            let key = app.buttons[name].firstMatch
            XCTAssertTrue(key.isHittable, "over the emoji keyboard, \(name) is in sight")
            XCTAssertLessThanOrEqual(key.frame.maxY, foldTop + 1, "over the emoji keyboard, \(name) is above the fold")
        }
    }

    /// IPHONE-09.8.
    func testLaptopKeyboardIsTheOneOfTheOtherModes() throws {
        guard let hinge = XCUIDevice.shared.hinge else {
            throw XCTSkip("only a phone that folds has the laptop posture")
        }
        addTeardownBlock {
            hinge.angle = 0
            XCUIDevice.shared.orientation = .portrait
        }
        let app = openNewDocument()
        hinge.angle = .pi
        holdUpright(app)
        choose("Editor and Preview", in: app)
        let editor = focusEditor(app)
        try requireScreenKeyboard(app)
        sleep(1)
        keep(app, "keyboard-open-flat-upright")
        editor.typeText("Notes on teh ")
        let flatText = editor.value as? String ?? ""
        // Typed by a test, a word goes in as keys the system doesn't take
        // for the reader's typing, and isn't corrected even open flat: then
        // the laptop's correction can't be seen here either.
        guard flatText.hasSuffix("the ") else {
            throw XCTSkip("a word typed by the test isn't corrected even open flat, and the editor reads \"\(flatText)\"")
        }
        hideKeyboard(app)

        hinge.angle = .pi / 2
        holdUpright(app)
        focusEditor(app)
        sleep(1)
        keep(app, "keyboard-laptop")

        editor.typeText("\nNotes on teh ")
        let text = editor.value as? String ?? ""
        XCTAssertTrue(text.hasSuffix("the "), "on the laptop, the keyboard corrects \"teh\", and the editor reads \"\(text)\"")
    }

    private func unlink(_ app: XCUIApplication) {
        let chain = app.buttons[chainWhileLinked]
        XCTAssertTrue(chain.waitForExistence(timeout: 5), "the chain shows, closed")
        chain.tap()
        XCTAssertTrue(app.buttons[chainWhileLoose].waitForExistence(timeout: 5), "the chain opens")
    }

    private func assertNoChain(_ app: XCUIApplication, _ moment: String) {
        XCTAssertFalse(app.buttons[chainWhileLinked].exists, "\(moment): no chain")
        XCTAssertFalse(app.buttons[chainWhileLoose].exists, "\(moment): no chain")
    }

    /// The middle of the line between the panes, which runs from under the
    /// bar, where the modes are, down to the counts. The page itself runs on
    /// under the bar.
    private func lineMiddle(_ app: XCUIApplication) -> CGFloat {
        let barBottom = app.buttons["Editor and Preview"].frame.maxY
        let counts = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'characters'")).firstMatch
        return (barBottom + counts.frame.minY) / 2
    }

    /// Picks `heading` in the outline, scrolling its list to the heading
    /// first: on a folded Duo the sheet opens half high, and the list only
    /// makes the rows in sight.
    private func jump(_ app: XCUIApplication, to heading: String) {
        app.buttons["Outline"].tap()
        let row = app.buttons[heading].firstMatch
        let list = app.collectionViews.firstMatch
        var swipes = 0
        while !row.waitForExistence(timeout: 2) || !row.isHittable, swipes < 8 {
            list.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(row.exists, "the outline lists \(heading)")
        row.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "the outline closes")
        sleep(2)
    }

    private func titleButton(_ app: XCUIApplication) -> XCUIElement? {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Untitled'")).allElementsBoundByIndex.first { $0.isHittable }
    }

    private func barFrames(_ app: XCUIApplication, modes: [String]) -> [String: CGRect] {
        var frames: [String: CGRect] = [:]
        for name in ["BackButton", "Outline"] + modes {
            let button = app.buttons[name].firstMatch
            XCTAssertTrue(button.isHittable, "the bar shows \(name)")
            frames[name] = button.frame
        }
        let title = titleButton(app)
        XCTAssertNotNil(title, "the bar shows the document's name")
        frames["title"] = title?.frame
        return frames
    }

    private func assertBarInPlace(_ app: XCUIApplication, _ before: [String: CGRect], _ moment: String) {
        for (name, frame) in before {
            let button = name == "title" ? titleButton(app) : app.buttons[name].firstMatch
            XCTAssertTrue(button?.isHittable ?? false, "\(moment): \(name) is in sight")
            let now = button?.frame ?? .null
            XCTAssertEqual(now.midX, frame.midX, accuracy: 1, "\(moment): \(name) stays in place")
            XCTAssertEqual(now.midY, frame.midY, accuracy: 1, "\(moment): \(name) stays in place")
        }
    }

    private func assertSameSection(editor: Int, preview: Int, _ moment: String) {
        XCTAssertGreaterThanOrEqual(max(editor, preview), 2, "\(moment): the pane left the top")
        XCTAssertLessThanOrEqual(abs(editor - preview), 1, "\(moment): Section \(editor) tops the editor, Section \(preview) the preview")
    }

    private func assertPreviewAtTop(_ app: XCUIApplication, _ message: String) {
        let title = app.webViews.staticTexts["Chain notes"].firstMatch.frame
        XCTAssertGreaterThanOrEqual(title.minY, visibleTop(of: app.webViews.firstMatch, app) - 1, message)
    }

    private func assertLastParagraphShows(_ app: XCUIApplication, _ message: String) {
        let web = app.webViews.firstMatch
        let last = app.webViews.staticTexts["Notes for part 30."].firstMatch.frame
        XCTAssertGreaterThanOrEqual(last.minY, visibleTop(of: web, app) - 1, message)
        XCTAssertLessThanOrEqual(last.maxY, visibleBottom(of: web, app) + 1, message)
    }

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

    private func previewTopSection(_ app: XCUIApplication) throws -> Int {
        let top = visibleTop(of: app.webViews.firstMatch, app)
        return try previewHeadings(app).filter { $0.value.minY <= top + 40 }.keys.max() ?? 0
    }

    private func editorSection(_ app: XCUIApplication, atY y: CGFloat) -> Int {
        let mark = markedLine(app, atY: y)
        let heading = mark.lines[...mark.number].last { $0.hasPrefix("## Section ") }
        return heading.flatMap { Int($0.dropFirst("## Section ".count)) } ?? 0
    }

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

    /// Under the bar, which stays up in every posture (IPHONE-02.8). The
    /// modes sit in it at the top, also where the outline and the back
    /// button stand in the rail at the side, as on the folded Duo.
    private func visibleTop(of pane: XCUIElement, _ app: XCUIApplication) -> CGFloat {
        max(pane.frame.minY, app.buttons["Preview Only"].frame.maxY + 6)
    }

    private func visibleBottom(of pane: XCUIElement, _ app: XCUIApplication) -> CGFloat {
        let counts = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'characters'")).firstMatch
        return counts.exists ? min(pane.frame.maxY, counts.frame.minY) : pane.frame.maxY
    }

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

    @discardableResult
    private func typeLongDocument(_ app: XCUIApplication) -> XCUIElement {
        let editor = write(longText, in: app)
        XCTAssertEqual(editor.value as? String, longText, "the document reads as typed")
        return editor
    }

    @discardableResult
    private func write(_ text: String, in app: XCUIApplication) -> XCUIElement {
        let editor = focusEditor(app)
        editor.typeText(text)
        hideKeyboard(app)
        return editor
    }

    @discardableResult
    private func focusEditor(_ app: XCUIApplication) -> XCUIElement {
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the editor takes the keyboard")
        return editor
    }

    /// Takes the keyboard down by the row's key. With the simulator's own
    /// keyboard attached, the screen's keyboard stays down, and the laptop
    /// shows its deck in place of the row: there is nothing to take down.
    private func hideKeyboard(_ app: XCUIApplication) {
        let hide = app.buttons["Hide keyboard"]
        guard hide.exists else { return }
        hide.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard goes down")
        sleep(1)
    }

    /// The screen's keyboard, on the screen. A simulator with its own
    /// keyboard attached, as one running without the Simulator app is,
    /// keeps it down, and what the laptop does around it can't be seen.
    private func requireScreenKeyboard(_ app: XCUIApplication) throws {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.waitForExistence(timeout: 5), keyboard.frame.minY < app.windows.firstMatch.frame.maxY else {
            throw XCTSkip("the simulator has its own keyboard attached, and the screen's keyboard stays down")
        }
    }

    private func choose(_ mode: String, in app: XCUIApplication) {
        let button = app.buttons[mode]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "the bar shows \(mode)")
        if !button.isSelected {
            button.tap()
        }
        XCTAssertTrue(button.isSelected, "\(mode) is chosen")
    }

    private func openSideBySide(laptop: Bool = false) throws -> XCUIApplication {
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
            holdUpright(app)
            let screen = app.windows.firstMatch.frame
            XCTAssertGreaterThan(screen.height, screen.width, "held upright, half folded")
        }
        choose("Editor and Preview", in: app)
        return app
    }

    private func holdUpright(_ app: XCUIApplication) {
        for orientation in [UIDeviceOrientation.landscapeLeft, .landscapeRight, .portrait] {
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            let frame = app.windows.firstMatch.frame
            if frame.height > frame.width { break }
        }
    }

    private func goBack(_ app: XCUIApplication) {
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Documents"].waitForExistence(timeout: 10), "back on the list")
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
