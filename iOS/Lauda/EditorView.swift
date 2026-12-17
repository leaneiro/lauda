import SwiftUI
import UIKit
import LaudaCore

/// The Markdown source, highlighted as on the Mac. Return continues a list
/// the way the Mac's editor does (ListContinuation).
struct EditorView: UIViewRepresentable {
    @Binding var text: String
    let canWrite: Bool
    /// False while the preview takes the whole screen: the editor gives the
    /// keyboard back.
    let isShown: Bool
    /// The scroll position shared with the preview: side by side, each pane
    /// follows the other (IPHONE-10), and the outline's jumps go through it.
    let link: ScrollLink
    /// From the screen's edge to the text: wider where both panes show.
    let sideMargin: CGFloat
    /// The Markdown keys, over the keyboard unless the laptop has them on
    /// its base (IPHONE-08, IPHONE-09).
    let keys: EditorKeys
    let showsKeyRow: Bool
    /// Told whether the text has more than fits in the pane, which is when
    /// the chain between the panes has something to part (IPHONE-10).
    var onScrollable: (Bool) -> Void = { _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeUIView(context: Context) -> EditorTextView {
        // TextKit 1, as on the Mac (CONTRIBUTING.md, "The editor uses TextKit 1 on purpose").
        let textView = EditorTextView(usingTextLayoutManager: false)
        // Laid out from the top, as on the Mac: with the layout left to be
        // done where it is needed, the content's height is an estimate, and
        // a line or the end can't be scrolled to exactly.
        textView.layoutManager.allowsNonContiguousLayout = false
        // The page's background, so switching to the preview keeps it, as
        // the Mac's two panes share one.
        textView.backgroundColor = Palette.bg.uiColor
        textView.tintColor = Palette.accent.uiColor
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainerInset = Self.insets(sideMargin)
        // Markdown is plain text: straight quotes and double hyphens stay as typed.
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.smartInsertDeleteType = .no
        textView.isFindInteractionEnabled = true

        textView.onScrollable = onScrollable
        let coordinator = context.coordinator
        coordinator.attach(textView, scrollingWith: link)
        coordinator.keys = keys
        keys.textView = textView
        textView.inputAccessoryView = showsKeyRow ? KeyRowAccessory(keys: keys) : nil
        coordinator.highlighter.baseFont = UIFontMetrics(forTextStyle: .body)
            .scaledFont(for: .monospacedSystemFont(ofSize: 15, weight: .regular))
        coordinator.show(text)
        return textView
    }

    func updateUIView(_ textView: EditorTextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.text = $text
        coordinator.isShown = isShown
        textView.isEditable = canWrite
        textView.onScrollable = onScrollable
        if showsKeyRow != (textView.inputAccessoryView != nil) {
            textView.inputAccessoryView = showsKeyRow ? KeyRowAccessory(keys: keys) : nil
            textView.reloadInputViews()
        }
        if textView.textContainerInset != Self.insets(sideMargin) {
            textView.textContainerInset = Self.insets(sideMargin)
        }
        if textView.text != text {
            coordinator.show(text)
        }
        if !isShown, textView.isFirstResponder {
            textView.resignFirstResponder()
        }
    }

    private static func insets(_ side: CGFloat) -> UIEdgeInsets {
        UIEdgeInsets(top: 16, left: side, bottom: 32, right: side)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>
        weak var textView: UITextView?
        weak var keys: EditorKeys?
        let highlighter = MarkdownHighlighter()
        let lines = SourceLineLayout()
        private weak var link: ScrollLink?
        /// A hidden editor never leads the preview.
        var isShown = true
        /// Where the editor is by its own account: where the reader scrolled
        /// it, or the last position it was taken to. It goes back there when
        /// its text reflows.
        private var ownPosition: ScrollSync?
        private var isApplyingRemoteScroll = false

        /// What the last keystroke replaced, so the restyle covers it.
        private var lastEditedRange: NSRange?
        /// A ``` added or removed recolors everything below it, so a change
        /// in their number restyles the whole text, as on the Mac.
        private var lastFenceCount = 0

        init(text: Binding<String>) {
            self.text = text
        }

        /// Takes the text view's edits and scrolling, and moves it with the
        /// preview through `link`.
        func attach(_ textView: EditorTextView, scrollingWith link: ScrollLink) {
            self.textView = textView
            self.link = link
            textView.delegate = self
            lines.textView = textView
            textView.onReflow = { [weak self] in self?.anchor() }
            link.moveEditor = { [weak self] sync in self?.follow(sync) }
        }

        /// Puts `newText` in the editor, styled from top to bottom.
        func show(_ newText: String) {
            guard let textView else { return }
            textView.text = newText
            lines.invalidate()
            let fences = MarkdownSyntax.fencedBlockRanges(in: newText as NSString)
            lastFenceCount = fences.count
            highlighter.highlight(textView.textStorage, fenceRanges: fences)
            textView.typingAttributes = highlighter.baseAttributes
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText replacement: String) -> Bool {
            if replacement == "\n",
               let edit = ListContinuation.newlineEdit(in: textView.text as NSString, selection: range) {
                apply(edit, in: textView)
                return false
            }
            lastEditedRange = NSRange(location: range.location, length: (replacement as NSString).length)
            return true
        }

        func textViewDidChange(_ textView: UITextView) {
            highlightAfterEdit(in: textView)
            lines.invalidate()
            keys?.refreshUndo()
            text.wrappedValue = textView.text
        }

        /// Through the text input system, so the edit can be undone like typing.
        private func apply(_ edit: TextEdit, in textView: UITextView) {
            guard let start = textView.position(from: textView.beginningOfDocument, offset: edit.range.location),
                  let end = textView.position(from: start, offset: edit.range.length),
                  let range = textView.textRange(from: start, to: end) else { return }
            lastEditedRange = NSRange(location: edit.range.location, length: (edit.replacement as NSString).length)
            textView.replace(range, withText: edit.replacement)
            textView.selectedRange = edit.selection
        }

        private func highlightAfterEdit(in textView: UITextView) {
            let storage = textView.textStorage
            let source = storage.string as NSString
            let fences = MarkdownSyntax.fencedBlockRanges(in: source)
            guard fences.count == lastFenceCount else {
                lastFenceCount = fences.count
                highlighter.highlight(storage, fenceRanges: fences)
                return
            }
            let caret = min(textView.selectedRange.location, source.length)
            var region = source.lineRange(for: NSRange(location: caret, length: 0))
            if region.location > 0 {
                region = NSUnionRange(region, source.lineRange(for: NSRange(location: region.location - 1, length: 0)))
            }
            if let edited = lastEditedRange {
                lastEditedRange = nil
                let location = min(edited.location, source.length)
                region = NSUnionRange(region, NSRange(location: location, length: min(edited.length, source.length - location)))
            }
            highlighter.highlight(storage, in: region, fenceRanges: fences)
        }

        /// Tells the preview where the reader scrolled the editor to. Between
        /// a change of width and the layout that follows it, the offset is
        /// the system's, not the reader's, and before the first layout too.
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard !isApplyingRemoteScroll,
                  let textView = scrollView as? EditorTextView,
                  textView.laidOutWidth == textView.bounds.width else { return }
            let position = lines.position
            ownPosition = position
            if isShown {
                link?.publish(position)
            }
        }

        /// Goes where the shared position says. A jump, as from the outline,
        /// also puts the caret at the start of its line (IPHONE-05.3), and
        /// takes no animation, to land with the preview.
        func follow(_ sync: ScrollSync) {
            guard let textView else { return }
            if sync.source == .navigation, let line = sync.line {
                let starts = lines.lineStarts()
                textView.selectedRange = NSRange(location: starts[min(max(Int(line), 0), starts.count - 1)], length: 0)
            }
            ownPosition = sync
            scroll(to: sync)
        }

        /// The text reflowed to a new width (the mode, turning, the fold, the
        /// first layout): the same offset would show another line, so the
        /// editor goes back to its own. A new editor, as the fold makes when
        /// the phone bends, starts from the shared position.
        func anchor() {
            guard let textView, let position = ownPosition ?? link?.position else { return }
            textView.layoutManager.ensureLayout(for: textView.textContainer)
            scroll(to: position)
        }

        /// Scrolls without telling the preview, which this follows.
        private func scroll(to sync: ScrollSync) {
            guard let textView, let target = lines.targetOffset(for: sync) else { return }
            let y = target.rounded() - textView.adjustedContentInset.top
            guard abs(y - textView.contentOffset.y) > 0.5 else { return }
            isApplyingRemoteScroll = true
            textView.setContentOffset(CGPoint(x: textView.contentOffset.x, y: y), animated: false)
            isApplyingRemoteScroll = false
        }
    }
}

/// The editor's text view, which tells when the width its text is laid out
/// for changes: the text reflows then, and the same offset shows another
/// line.
final class EditorTextView: UITextView {
    // Optional, and nil until set: made through UIKit's factory initializer,
    // the view skips this class's default values, and a closure read before
    // it is set must read as none (an empty one crashed the unit tests).
    var onReflow: (() -> Void)?
    /// Told when the text comes to have more than fits, or stops having it.
    var onScrollable: ((Bool) -> Void)?
    /// The width the text was last laid out for; nil before the first layout.
    private(set) var laidOutWidth: CGFloat?
    private var toldScrollable: Bool?

    override var contentSize: CGSize {
        didSet { tellScrollable() }
    }

    override func adjustedContentInsetDidChange() {
        super.adjustedContentInsetDidChange()
        tellScrollable()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        tellScrollable()
        guard bounds.width != laidOutWidth else { return }
        laidOutWidth = bounds.width
        onReflow?()
    }

    /// Told on the next turn: the text changes size while SwiftUI updates
    /// the editor, which must not change the screen's state in passing.
    private func tellScrollable() {
        let insets = adjustedContentInset
        let scrollable = contentSize.height + insets.top + insets.bottom - bounds.height > 1
        guard let onScrollable, scrollable != toldScrollable else { return }
        toldScrollable = scrollable
        DispatchQueue.main.async { onScrollable(scrollable) }
    }
}
