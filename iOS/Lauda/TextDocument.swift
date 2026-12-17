import UIKit
import Observation

/// A Markdown file opened in place. UIDocument coordinates the reading and
/// the writing with the Files app and saves on its own schedule, also when
/// the app goes to the background. The text goes back in the encoding it
/// came in, and a file Lauda isn't sure of is never written (IPHONE-01).
final class TextDocument: UIDocument {
    private(set) var file = MarkdownFile()
    /// Told the text each save wrote, once it is on disk.
    var saved: ((String) -> Void)?

    override func save(to url: URL, for saveOperation: UIDocument.SaveOperation, completionHandler: ((Bool) -> Void)? = nil) {
        let text = file.text
        super.save(to: url, for: saveOperation) { [weak self] success in
            if success {
                DispatchQueue.main.async { self?.saved?(text) }
            }
            completionHandler?(success)
        }
    }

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

    /// Where the file is, also after a rename.
    private(set) var url: URL
    private(set) var state = State.opening
    /// The text the file holds: as opened, then as last saved, and when
    /// that save happened (IPHONE-06.3).
    private var savedText: String?
    private var saveDate: Date?
    /// Made by New Document and not written by the editor yet.
    private var isNew: Bool

    var saveStatus: SaveStatus {
        if isNew && saveDate == nil { return .notSavedYet }
        return file.text == savedText ? .saved(date: saveDate) : .editing
    }

    /// The file's name without its extension, as the title shows it.
    var name: String { url.deletingPathExtension().lastPathComponent }
    /// What the editor shows and changes. Setting it hands the text to the
    /// document, which saves it when it changed.
    var file = MarkdownFile() {
        didSet { document.take(file.text) }
    }

    private let document: TextDocument
    private var isScoped = false
    private var isClosed = false

    init(url: URL, isNew: Bool = false) {
        self.url = url
        self.isNew = isNew
        document = TextDocument(fileURL: url)
        document.saved = { [weak self] text in
            self?.savedText = text
            self?.saveDate = .now
        }
    }

    func open() async {
        isScoped = url.startAccessingSecurityScopedResource()
        guard await document.open() else {
            state = .failed
            return
        }
        file = document.file
        savedText = file.text
        state = .open
    }

    /// Gives the file a new name in its folder, with the same extension and
    /// the same bytes. An empty name, a name another file there already has
    /// or a folder Lauda can't write to leaves it as it was (IPHONE-07.2,
    /// IPHONE-07.3). The move is coordinated off the main thread: the open
    /// document answers the coordinator on the main thread, and waiting for
    /// it there would never end.
    @discardableResult
    func rename(to newName: String) async -> Bool {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        let from = url
        let target = from.deletingLastPathComponent().appending(path: trimmed).appendingPathExtension(from.pathExtension)
        guard !trimmed.isEmpty, !trimmed.contains("/"), target.lastPathComponent != from.lastPathComponent,
              !FileManager.default.fileExists(atPath: target.path) else { return false }
        let moved = await Task.detached { Self.move(from, to: target) }.value
        if moved { url = target }
        return moved
    }

    nonisolated private static func move(_ from: URL, to target: URL) -> Bool {
        var moved = false
        var coordinationError: NSError?
        // The move is announced by the coordinator that is coordinating it:
        // any other one throws.
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(
            writingItemAt: from, options: .forMoving,
            writingItemAt: target, options: .forReplacing,
            error: &coordinationError
        ) { source, destination in
            coordinator.item(at: source, willMoveTo: destination)
            moved = (try? FileManager.default.moveItem(at: source, to: destination)) != nil
            if moved { coordinator.item(at: source, didMoveTo: destination) }
        }
        return moved && coordinationError == nil
    }

    /// A copy of the text on screen in Lauda's folder, in UTF-8 without a
    /// BOM and with the original's extension, named "<name> copy" or the
    /// first free "<name> copy <n>" (IPHONE-07.4). A file Lauda couldn't
    /// write becomes an editable one this way.
    func duplicate(into library: Library) throws -> URL {
        library.reload()
        let base = String(localized: "\(name) copy", comment: "The name of a document's duplicate. The argument is the original's name.")
        let copyName = Library.freeName(base, taken: Set(library.entries.map(\.name)))
        let target = library.folder.appending(path: copyName).appendingPathExtension(url.pathExtension)
        try Data(file.text.utf8).write(to: target, options: .withoutOverwriting)
        library.reload()
        return target
    }

    /// Writes a change not saved yet, before the file leaves the app
    /// (IPHONE-07.5).
    func save() async {
        guard state == .open, document.hasUnsavedChanges else { return }
        _ = await document.save(to: document.fileURL, for: .forOverwriting)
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
