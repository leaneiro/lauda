import SwiftUI
import UIKit
import LaudaCore

/// The Markdown keys' actions, shared by the row over the keyboard and the
/// laptop's deck: each goes to the editor's text view through the text
/// input system, so one tap is one undo (IPHONE-08.8).
@MainActor @Observable
final class EditorKeys {
    enum Key: CaseIterable {
        case heading, bold, italic, link, code, quote, bulletedList, taskList, outdent, indent, undo, redo, hideKeyboard
    }

    /// Set by the editor when it makes its text view.
    @ObservationIgnored weak var textView: UITextView? {
        didSet { refreshUndo() }
    }
    private(set) var canUndo = false
    private(set) var canRedo = false

    func refreshUndo() {
        canUndo = textView?.undoManager?.canUndo ?? false
        canRedo = textView?.undoManager?.canRedo ?? false
    }

    func perform(_ key: Key) {
        guard let textView else { return }
        let text = textView.text as NSString
        let selection = textView.selectedRange
        switch key {
        case .heading: apply(MarkdownKeys.toggle(.heading, in: text, selection: selection))
        case .quote: apply(MarkdownKeys.toggle(.quote, in: text, selection: selection))
        case .bulletedList: apply(MarkdownKeys.toggle(.bulletedList, in: text, selection: selection))
        case .taskList: apply(MarkdownKeys.toggle(.taskList, in: text, selection: selection))
        case .bold: apply(InlineFormatting.toggle("**", "**", in: text, selection: selection, wordRange: wordRange(in: textView)))
        case .italic: apply(InlineFormatting.toggle("*", "*", in: text, selection: selection, wordRange: wordRange(in: textView)))
        case .code: apply(InlineFormatting.toggle("`", "`", in: text, selection: selection, wordRange: wordRange(in: textView)))
        // Never the pasteboard: reading it asks the reader each time.
        case .link: apply(InlineFormatting.link(in: text, selection: selection, clipboard: nil))
        case .indent, .outdent: shiftListLine(outdent: key == .outdent, in: text, selection: selection)
        case .undo: textView.undoManager?.undo()
        case .redo: textView.undoManager?.redo()
        case .hideKeyboard: textView.resignFirstResponder()
        }
        refreshUndo()
    }

    /// Tab and Shift-Tab of the Mac's editor, from anywhere on a list line
    /// (IPHONE-09.3), the caret staying on the same text. Off a list, nothing
    /// (IPHONE-09.4).
    private func shiftListLine(outdent: Bool, in text: NSString, selection: NSRange) {
        let lineStart = text.lineRange(for: NSRange(location: selection.location, length: 0)).location
        guard case .edit(let edit) = ListContinuation.indent(in: text, selection: NSRange(location: lineStart, length: 0), outdent: outdent) else { return }
        let shift = (edit.replacement as NSString).length - edit.range.length
        let moved = NSRange(location: max(selection.location + shift, lineStart), length: selection.length)
        apply(TextEdit(range: edit.range, replacement: edit.replacement, selection: moved))
    }

    private func apply(_ edit: TextEdit) {
        guard let textView, textView.isEditable,
              let start = textView.position(from: textView.beginningOfDocument, offset: edit.range.location),
              let end = textView.position(from: start, offset: edit.range.length),
              let range = textView.textRange(from: start, to: end) else { return }
        textView.replace(range, withText: edit.replacement)
        textView.selectedRange = edit.selection
    }

    /// The word under the caret, or an empty range outside a word.
    private func wordRange(in textView: UITextView) -> NSRange {
        guard let caret = textView.selectedTextRange?.start,
              let word = textView.tokenizer.rangeEnclosingPosition(caret, with: .word, inDirection: .storage(.backward))
                ?? textView.tokenizer.rangeEnclosingPosition(caret, with: .word, inDirection: .storage(.forward))
        else { return NSRange(location: textView.selectedRange.location, length: 0) }
        let location = textView.offset(from: textView.beginningOfDocument, to: word.start)
        return NSRange(location: location, length: textView.offset(from: word.start, to: word.end))
    }
}
