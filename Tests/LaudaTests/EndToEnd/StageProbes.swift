import AppKit
@testable import Lauda

/// What the end-to-end tests ask the stage's window: the editor in front,
/// the ones that take no text, who has the keyboard, and a key pressed as
/// the keyboard sends it.
extension AuditStage {
    /// The editor of the document in front.
    var editor: EditorTextView? {
        Self.views(under: window?.contentView, as: EditorTextView.self).first { !$0.isHiddenOrHasHiddenAncestor }
    }

    /// How many editors in the window take no text, hidden tabs' too.
    var lockedEditors: Int {
        Self.views(under: window?.contentView, as: EditorTextView.self).filter { !$0.isEditable }.count
    }

    var keyboardIsInTheEditor: Bool {
        window?.firstResponder is NSTextView
    }

    /// The key code of x, a key the tests type.
    static let x: UInt16 = 7

    /// Whether `text` is `original` with `key` typed once, wherever the
    /// caret was: where a document opens its caret is no test's concern.
    /// The key is one `original` doesn't hold.
    static func typed(_ key: String, into original: String, gives text: String) -> Bool {
        text.count == original.count + key.count && text.replacingOccurrences(of: key, with: "") == original
    }

    /// File > Duplicate, as AppKit makes the copy: what the document writes
    /// for it, read into an untitled document that joins the window. The
    /// test process declares no document types, so the controller can't
    /// make the copy itself here (measured: it "cannot open files in the
    /// Markdown text file format"); the app declares them in its Info.plist.
    func duplicate(_ document: MarkdownDocument) throws -> MarkdownDocument {
        let type = "net.daringfireball.markdown"
        let contents = folder.appendingPathComponent("duplicate-\(UUID().uuidString).md")
        try document.data(ofType: type).write(to: contents)
        let copy = try MarkdownDocument(for: nil, withContentsOf: contents, ofType: type)
        NSDocumentController.shared.addDocument(copy)
        copy.makeWindowControllers()
        copy.showWindows()
        return copy
    }

    /// A key pressed, sent to the window as the keyboard's are. Only while
    /// a text view has the keyboard: a key nobody takes makes the Mac beep.
    func press(_ character: String, keyCode: UInt16) {
        guard let window, keyboardIsInTheEditor,
            let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: character,
                charactersIgnoringModifiers: character, isARepeat: false, keyCode: keyCode)
        else { return }
        window.sendEvent(event)
    }
}
