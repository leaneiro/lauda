import UIKit
import Observation

/// A Markdown file opened in place. UIDocument coordinates the reading and
/// the writing with the Files app and saves on its own schedule, also when
/// the app goes to the background. The text goes back in the encoding it
/// came in, and a file Lauda isn't sure of is never written (IPHONE-01).
final class TextDocument: UIDocument {
    private(set) var file = MarkdownFile()

    override func contents(forType typeName: String) throws -> Any {
        try file.data()
    }

    override func load(fromContents contents: Any, ofType typeName: String?) throws {
        guard let data = contents as? Data else { throw CocoaError(.fileReadCorruptFile) }
        file = MarkdownFile(data: data)
    }

    /// The editor's text. Only a real change marks the document for saving,
    /// so a file opened and closed without editing keeps its bytes and its
    /// date (IPHONE-01.6), and a file Lauda can't write takes no change.
    func take(_ text: String) {
        guard file.canWrite, text != file.text else { return }
        file.text = text
        updateChangeCount(.done)
    }
}

/// One document open in the editor, from the list or from outside the app.
/// A file from outside (Browse Files, the Files app) is lent with a security
/// scope, held from opening to closing.
@MainActor @Observable
final class DocumentSession {
    enum State { case opening, open, failed }

    let url: URL
    private(set) var state = State.opening
    /// What the editor shows and changes. Setting it hands the text to the
    /// document, which saves it when it changed.
    var file = MarkdownFile() {
        didSet { document.take(file.text) }
    }

    private let document: TextDocument
    private var isScoped = false
    private var isClosed = false

    init(url: URL) {
        self.url = url
        document = TextDocument(fileURL: url)
    }

    func open() async {
        isScoped = url.startAccessingSecurityScopedResource()
        guard await document.open() else {
            state = .failed
            return
        }
        file = document.file
        state = .open
    }

    /// Saves what changed, then lets the file go. Once.
    func close() async {
        guard !isClosed else { return }
        isClosed = true
        if state == .open {
            await document.close()
        }
        if isScoped {
            url.stopAccessingSecurityScopedResource()
        }
    }
}
