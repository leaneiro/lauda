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
    let jump: OutlineJump?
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
        coordinator.keys = keys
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
        if let jump, jump != coordinator.lastJump {
            coordinator.lastJump = jump
            coordinator.scroll(toLine: jump.line)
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
        var lastJump: OutlineJump?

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

        /// Puts `line` at the top of the editor, with the caret at its start.
        func scroll(toLine line: Int) {
            guard let textView else { return }
            let starts = SourceLines.starts(in: textView.text)
            let offset = starts[min(max(line, 0), starts.count - 1)]
            textView.selectedRange = NSRange(location: offset, length: 0)
            let layout = textView.layoutManager
            let glyph = layout.glyphIndexForCharacter(at: offset)
            layout.ensureLayout(forGlyphRange: NSRange(location: 0, length: glyph + 1))
            let lineTop = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
            let maxOffset = max(textView.contentSize.height - textView.bounds.height + textView.adjustedContentInset.bottom, 0)
            let target = min(lineTop + textView.textContainerInset.top - 8, maxOffset)
            textView.setContentOffset(CGPoint(x: 0, y: max(target, 0) - textView.adjustedContentInset.top), animated: true)
        }
    }
}
