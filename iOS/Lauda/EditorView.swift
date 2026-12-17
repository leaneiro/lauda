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
    /// The scroll position shared with the preview, which the outline's
    /// jumps go through.
    let link: ScrollLink
    /// From the screen's edge to the text: wider where both panes show.
    let sideMargin: CGFloat
    /// The Markdown keys, over the keyboard unless the laptop has them on
    /// its base (IPHONE-08, IPHONE-09).
    let keys: EditorKeys
    let showsKeyRow: Bool
    /// Off on the laptop's base, where the keyboard's row of suggestions
    /// would take room the keys need. Turning off the corrections alone
    /// leaves that row up, empty: the spelling and the inline predictions
    /// keep it.
    let suggestsWords: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeUIView(context: Context) -> UITextView {
        // TextKit 1, as on the Mac (CONTRIBUTING.md, "The editor uses TextKit 1 on purpose").
        let textView = UITextView(usingTextLayoutManager: false)
        // Laid out from the top, as on the Mac: with the layout left to be
        // done where it is needed, the content's height is an estimate, and
        // a line or the end can't be scrolled to exactly.
        textView.layoutManager.allowsNonContiguousLayout = false
        textView.delegate = context.coordinator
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

        let coordinator = context.coordinator
        coordinator.textView = textView
        coordinator.lines.textView = textView
        coordinator.keys = keys
        link.moveEditor = { [weak coordinator] sync in coordinator?.follow(sync) }
        keys.textView = textView
        textView.inputAccessoryView = showsKeyRow ? KeyRowAccessory(keys: keys) : nil
        setSuggestions(of: textView)
        coordinator.highlighter.baseFont = UIFontMetrics(forTextStyle: .body)
            .scaledFont(for: .monospacedSystemFont(ofSize: 15, weight: .regular))
        coordinator.show(text)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.text = $text
        textView.isEditable = canWrite
        if showsKeyRow != (textView.inputAccessoryView != nil) || suggestsWords != (textView.autocorrectionType != .no) {
            textView.inputAccessoryView = showsKeyRow ? KeyRowAccessory(keys: keys) : nil
            setSuggestions(of: textView)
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

    private func setSuggestions(of textView: UITextView) {
        textView.autocorrectionType = suggestsWords ? .default : .no
        textView.spellCheckingType = suggestsWords ? .default : .no
        textView.inlinePredictionType = suggestsWords ? .default : .no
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

        /// What the last keystroke replaced, so the restyle covers it.
        private var lastEditedRange: NSRange?
        /// A ``` added or removed recolors everything below it, so a change
        /// in their number restyles the whole text, as on the Mac.
        private var lastFenceCount = 0

        init(text: Binding<String>) {
            self.text = text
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

        /// Goes where the shared position says. A jump, as from the outline,
        /// also puts the caret at the start of its line (IPHONE-05.3), and
        /// takes no animation, to land with the preview.
        func follow(_ sync: ScrollSync) {
            guard let textView else { return }
            if sync.source == .navigation, let line = sync.line {
                let starts = lines.lineStarts()
                textView.selectedRange = NSRange(location: starts[min(max(Int(line), 0), starts.count - 1)], length: 0)
            }
            guard let target = lines.targetOffset(for: sync) else { return }
            let y = target.rounded() - textView.adjustedContentInset.top
            guard abs(y - textView.contentOffset.y) > 0.5 else { return }
            textView.setContentOffset(CGPoint(x: textView.contentOffset.x, y: y), animated: false)
        }
    }
}
