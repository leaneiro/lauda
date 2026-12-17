import Testing
import LaudaCore
@testable import LaudaPhone

/// Which pane a position shared through the link moves.
struct ScrollLinkTests {
    /// A link whose panes write down where they were taken.
    private func makeLink() -> (ScrollLink, Moves) {
        let link = ScrollLink()
        let moves = Moves()
        link.moveEditor = { moves.editor.append($0) }
        link.movePreview = { moves.preview.append($0) }
        return (link, moves)
    }

    private final class Moves {
        var editor: [ScrollSync] = []
        var preview: [ScrollSync] = []
    }

    private func position(line: Double, from source: ScrollSync.Source) -> ScrollSync {
        ScrollSync(line: line, fraction: line / 120, endLine: 100, toEndDistance: 900, source: source)
    }

    /// IPHONE-05.3: a heading picked in the outline takes both panes to it,
    /// side by side or not.
    @Test(arguments: [true, false])
    func aJumpTakesBothPanes(sideBySide: Bool) {
        let (link, moves) = makeLink()
        link.showPanes(editor: true, preview: sideBySide)
        moves.preview.removeAll()
        let jump = ScrollSync.navigation(toLine: 66, lineCount: 120)
        link.jump(jump)
        #expect(moves.editor == [jump])
        #expect(moves.preview == [jump])
        #expect(link.position == jump)
    }

    /// With one pane, each keeps its own scrolling (IPHONE-02.5), but the
    /// link remembers where the one on screen is.
    @Test func apartNeitherPaneFollows() {
        let (link, moves) = makeLink()
        let scrolled = position(line: 66, from: .editor)
        link.publish(scrolled)
        link.publish(position(line: 14, from: .preview))
        #expect(moves.editor.isEmpty)
        #expect(moves.preview.isEmpty)
        #expect(link.position.line == 14)
    }

    /// IPHONE-10.1.
    @Test func sideBySideThePreviewFollowsTheEditor() {
        let (link, moves) = makeLink()
        link.showPanes(editor: true, preview: true)
        moves.preview.removeAll()
        let scrolled = position(line: 66, from: .editor)
        link.publish(scrolled)
        #expect(moves.preview == [scrolled])
        #expect(moves.editor.isEmpty, "the editor never hears its own position back")
    }

    /// IPHONE-10.2.
    @Test func sideBySideTheEditorFollowsThePreview() {
        let (link, moves) = makeLink()
        link.showPanes(editor: true, preview: true)
        moves.preview.removeAll()
        let scrolled = position(line: 14, from: .preview)
        link.publish(scrolled)
        #expect(moves.editor == [scrolled])
        #expect(moves.preview.isEmpty, "the preview never hears its own position back")
    }

    @Test func aPositionThatDidntMoveIsNotPassedOn() {
        let (link, moves) = makeLink()
        link.showPanes(editor: true, preview: true)
        link.publish(position(line: 14, from: .preview))
        link.publish(position(line: 14.001, from: .preview))
        #expect(moves.editor.count == 1)
    }

    /// IPHONE-10.4: coming side by side, the pane that was on screen leads.
    @Test func comingSideBySideThePreviewGoesToTheEditorsBlock() {
        let (link, moves) = makeLink()
        link.showPanes(editor: true, preview: false)
        let scrolled = position(line: 66, from: .editor)
        link.publish(scrolled)
        link.showPanes(editor: true, preview: true)
        #expect(moves.preview == [scrolled])
        #expect(moves.editor.isEmpty)
    }

    @Test func comingSideBySideTheEditorGoesToThePreviewsBlock() {
        let (link, moves) = makeLink()
        link.showPanes(editor: false, preview: true)
        let scrolled = position(line: 14, from: .preview)
        link.publish(scrolled)
        link.showPanes(editor: true, preview: true)
        #expect(moves.editor == [scrolled])
        #expect(moves.preview.isEmpty)
    }

    @Test func partingOrStayingTogetherMovesNothing() {
        let (link, moves) = makeLink()
        link.showPanes(editor: true, preview: false)
        link.publish(position(line: 66, from: .editor))
        link.showPanes(editor: true, preview: true)
        link.showPanes(editor: true, preview: true)
        link.showPanes(editor: true, preview: false)
        #expect(moves.preview.count == 1)
        #expect(moves.editor.isEmpty)
        #expect(!link.isOn)
    }

    /// IPHONE-10.9: a document opens with the panes joined.
    @Test func thePanesStartJoined() {
        #expect(ScrollLink().isLinked)
    }

    /// IPHONE-10.7: parted by the chain, side by side, each pane scrolls on
    /// its own.
    @Test func partedNeitherPaneFollows() {
        let (link, moves) = makeLink()
        link.showPanes(editor: true, preview: true)
        link.setLinked(false)
        link.publish(position(line: 66, from: .editor))
        link.publish(position(line: 14, from: .preview))
        #expect(moves.editor.isEmpty)
        #expect(moves.preview.isEmpty)
        #expect(!link.isLinked)
    }

    /// IPHONE-10.8: joined again, the editor comes to where the preview is,
    /// and the preview stays.
    @Test func joinedAgainTheEditorComesToThePreview() {
        let (link, moves) = makeLink()
        let page = position(line: 14, from: .preview)
        link.previewPosition = { page }
        link.showPanes(editor: true, preview: true)
        link.setLinked(false)
        link.publish(position(line: 66, from: .editor))
        link.setLinked(true)
        #expect(moves.editor == [page])
        #expect(moves.preview.isEmpty)
        #expect(link.position == page)
    }

    /// The chain is only between panes side by side: joined again with one
    /// pane, nothing moves.
    @Test func joinedAgainWithOnePaneNothingMoves() {
        let (link, moves) = makeLink()
        let page = position(line: 14, from: .preview)
        link.previewPosition = { page }
        link.setLinked(false)
        link.setLinked(true)
        #expect(moves.editor.isEmpty)
        #expect(moves.preview.isEmpty)
    }

    /// IPHONE-10.4 only while joined: parted, coming side by side moves
    /// neither pane.
    @Test func partedComingSideBySideMovesNothing() {
        let (link, moves) = makeLink()
        link.showPanes(editor: true, preview: false)
        link.setLinked(false)
        link.publish(position(line: 66, from: .editor))
        link.showPanes(editor: true, preview: true)
        #expect(moves.editor.isEmpty)
        #expect(moves.preview.isEmpty)
    }

    /// IPHONE-05.3: parted, the outline still takes both panes to the
    /// heading, and they stay parted.
    @Test func partedAJumpTakesBothPanes() {
        let (link, moves) = makeLink()
        link.showPanes(editor: true, preview: true)
        link.setLinked(false)
        let jump = ScrollSync.navigation(toLine: 66, lineCount: 120)
        link.jump(jump)
        #expect(moves.editor == [jump])
        #expect(moves.preview == [jump])
        #expect(!link.isLinked)
    }

    /// IPHONE-02.5: from the editor alone to the preview alone, the preview
    /// comes to the editor's block.
    @Test func thePreviewAloneComesToTheEditorsBlock() {
        let (link, moves) = makeLink()
        link.showPanes(editor: true, preview: false)
        let scrolled = position(line: 66, from: .editor)
        link.publish(scrolled)
        link.showPanes(editor: false, preview: true)
        #expect(moves.preview == [scrolled])
        #expect(moves.editor.isEmpty)
    }

    @Test func theEditorAloneComesToThePreviewsBlock() {
        let (link, moves) = makeLink()
        link.showPanes(editor: false, preview: true)
        let scrolled = position(line: 14, from: .preview)
        link.publish(scrolled)
        link.showPanes(editor: true, preview: false)
        #expect(moves.editor == [scrolled])
        #expect(moves.preview.isEmpty)
    }

    /// The document's first showing has no pane to follow.
    @Test func theFirstShowingMovesNothing() {
        let (link, moves) = makeLink()
        link.showPanes(editor: true, preview: true)
        #expect(moves.editor.isEmpty)
        #expect(moves.preview.isEmpty)
    }

    /// IPHONE-10.9: parted, the pane that comes on screen stays where it was.
    @Test func partedThePaneAloneStaysWhereItWas() {
        let (link, moves) = makeLink()
        link.showPanes(editor: true, preview: true)
        link.setLinked(false)
        link.showPanes(editor: true, preview: false)
        link.publish(position(line: 66, from: .editor))
        link.showPanes(editor: false, preview: true)
        #expect(moves.editor.isEmpty)
        #expect(moves.preview.isEmpty)
    }
}
