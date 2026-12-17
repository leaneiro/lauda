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
    /// Whether the panes show side by side, and scroll together (IPHONE-10).
    /// There is no chain to part them, as the Mac's divider has.
    private(set) var isOn = false
    /// Set by each pane when it is made: takes it to a position.
    var moveEditor: (ScrollSync) -> Void = { _ in }
    var movePreview: (ScrollSync) -> Void = { _ in }

    /// Where the reader scrolled a pane to. Side by side, the other pane
    /// follows, and the one that told never hears it back.
    func publish(_ sync: ScrollSync) {
        guard sync.differs(from: position) else { return }
        position = sync
        if isOn {
            follow(sync)
        }
    }

    /// Takes both panes to `sync`, side by side or not, as a heading picked
    /// in the outline does (IPHONE-05.3).
    func jump(_ sync: ScrollSync) {
        position = sync
        follow(sync)
    }

    /// The panes come side by side, or part. Coming together, the pane that
    /// was on screen, which told the position last, leads, and the other
    /// goes to its block (IPHONE-10.4).
    func setOn(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        if on {
            follow(position)
        }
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
