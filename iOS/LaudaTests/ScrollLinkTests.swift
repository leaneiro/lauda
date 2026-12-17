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

    /// IPHONE-05.3: a heading picked in the outline takes both panes to it,
    /// side by side or not.
    @Test func aJumpTakesBothPanes() {
        let (link, moves) = makeLink()
        let jump = ScrollSync.navigation(toLine: 66, lineCount: 120)
        link.jump(jump)
        #expect(moves.editor == [jump])
        #expect(moves.preview == [jump])
        #expect(link.position == jump)
    }
}
