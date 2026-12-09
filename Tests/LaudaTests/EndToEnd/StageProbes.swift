import AppKit
import Testing
@testable import Lauda

/// What the end-to-end tests do with the stage: set it up around one open
/// file and take it down, ask its window for the editor in front, the ones
/// that take no text and who has the keyboard, press a key as the keyboard
/// sends it, and duplicate a document as AppKit does.
extension AuditStage {
    /// Runs `body` with a file of these bytes open in a stage of its own,
    /// in split view, and takes the stage down whatever happens in it: a
    /// window, documents and a folder left behind would be the next
    /// suite's to trip over.
    static func run(opening name: String, data: Data, _ body: (AuditStage, MarkdownDocument) async throws -> Void) async throws {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("lauda-e2e-\(UUID().uuidString)")
        let stage = try AuditStage(named: "e2e", into: scratch)
        // Where captures would go: an end-to-end test takes none.
        try? FileManager.default.removeItem(at: scratch)
        stage.workspace.viewMode = .split
        do {
            let document = try stage.open(name, data: data)
            stage.resize(to: NSSize(width: 1100, height: 800))
            #expect(await stage.wait { stage.editor != nil })
            try await body(stage, document)
        } catch {
            await stage.close()
            throw error
        }
        await stage.close()
    }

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
