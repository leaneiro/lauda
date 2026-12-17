import LaudaCore

/// The scroll position the editor and the preview share, and how each pane
/// is taken to it. Kept out of SwiftUI's state on purpose: scrolling changes
/// it on every frame and nothing on screen is drawn from it, so no frame of
/// scrolling should update the document screen, with its measures of the
/// fold, or the editor, which compares its whole text when it updates.
final class ScrollLink {
    /// Where the panes are: the last position the pane on screen told, or
    /// a jump took them to.
    private(set) var position = ScrollSync()
    /// Which panes are on screen; neither before the document first shows.
    private var editorShown = false
    private var previewShown = false
    /// Whether the panes show side by side (IPHONE-10).
    var isOn: Bool { editorShown && previewShown }
    /// Whether the reader keeps them scrolling together: the chain on the
    /// line between them parts them, to read one place while writing in
    /// another, and joins them again. A document opens with them joined.
    private(set) var isLinked = true
    /// Set by each pane when it is made: takes it to a position.
    var moveEditor: (ScrollSync) -> Void = { _ in }
    var movePreview: (ScrollSync) -> Void = { _ in }
    /// Set by the preview when it is made: where its page is, nil before
    /// the page is up.
    var previewPosition: () -> ScrollSync? = { nil }

    /// Side by side and joined, scrolling one pane takes the other along.
    private var follows: Bool { isOn && isLinked }

    /// Where the reader scrolled a pane to. Side by side and joined, the
    /// other pane follows, and the one that told never hears it back.
    func publish(_ sync: ScrollSync) {
        guard sync.differs(from: position) else { return }
        position = sync
        if follows {
            follow(sync)
        }
    }

    /// Takes both panes to `sync`, side by side or not, joined or apart, as
    /// a heading picked in the outline does (IPHONE-05.3).
    func jump(_ sync: ScrollSync) {
        position = sync
        follow(sync)
    }

    /// The mode changed. A pane that comes on screen goes to the block of
    /// the one that was there, which told the position last: the preview
    /// alone after the editor alone, as well as side by side (IPHONE-02.5,
    /// IPHONE-10.4). Parted by the chain, each pane stays where it was.
    func showPanes(editor: Bool, preview: Bool) {
        let isFirstShow = !editorShown && !previewShown
        let comesUp = (editor && !editorShown) || (preview && !previewShown)
        editorShown = editor
        previewShown = preview
        if comesUp, !isFirstShow, isLinked {
            follow(position)
        }
    }

    /// The chain parts the panes or joins them. Joined again, the editor
    /// comes to the preview, as on the Mac: the two may have drifted far
    /// apart, and the reader was reading there.
    func setLinked(_ linked: Bool) {
        guard linked != isLinked else { return }
        isLinked = linked
        guard follows, let here = previewPosition() else { return }
        position = here
        follow(here)
    }

    private func follow(_ sync: ScrollSync) {
        if sync.movesEditor(linked: true) {
            moveEditor(sync)
        }
        if sync.movesPreview(linked: true) {
            movePreview(sync)
        }
    }
}
