import LaudaCore

/// The scroll position the editor and the preview share, and how each pane
/// is taken to it. Kept out of SwiftUI's state on purpose: scrolling changes
/// it on every frame and nothing on screen is drawn from it, so no frame of
/// scrolling should update the document screen, with its measures of the
/// fold, or the editor, which compares its whole text when it updates.
final class ScrollLink {
    /// Where the panes are: the last position a pane told or a jump took
    /// them to.
    private(set) var position = ScrollSync()
    /// Set by each pane when it is made: takes it to a position.
    var moveEditor: (ScrollSync) -> Void = { _ in }
    var movePreview: (ScrollSync) -> Void = { _ in }

    /// Takes both panes to `sync`, shown or not, as a heading picked in the
    /// outline does (IPHONE-05.3).
    func jump(_ sync: ScrollSync) {
        position = sync
        moveEditor(sync)
        movePreview(sync)
    }
}
