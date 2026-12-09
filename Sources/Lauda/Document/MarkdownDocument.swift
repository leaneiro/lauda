import AppKit
import Observation
import UniformTypeIdentifiers
import LaudaCore

extension UTType {
    static let markdown = UTType(importedAs: "net.daringfireball.markdown", conformingTo: .plainText)
}

/// What a document needs from the window it lives in: it has no window of
/// its own, so opening, showing and closing it are things the workspace
/// does with its tabs. Named here, where the document is, so the dependency
/// points this way and a test can stand in for the window.
@MainActor
protocol DocumentHost: AnyObject {
    func add(_ document: MarkdownDocument)
    func select(_ document: MarkdownDocument)
    func willClose(_ document: MarkdownDocument)
    func documentDidSave()
    /// The window's close button was clicked: every tab closes.
    func closeEveryTab()
}

/// A Markdown file as macOS's document machinery knows it: autosave in
/// place, Versions, Finder, Rename and Move all come from NSDocument. What it
/// doesn't have is a window of its own: every open document is a tab of the
/// one workspace window, with panes of its own in it.
@objc(MarkdownDocument)
@Observable
final class MarkdownDocument: NSDocument {
    static let readableContentTypes: [UTType] = [.markdown, .plainText]

    var text: String = ""
    /// The text the file held when it was last read or written, and when
    /// that was. What the status bar reads to say "Saved".
    private(set) var savedText: String?
    private(set) var savedDate: Date?
    /// NSDocument's own edited flag and name aren't observable; the tab
    /// strip reads these.
    private(set) var isEdited = false
    private(set) var title = ""
    /// Whether the file is in the Trash. The document follows its file
    /// there as anywhere else, and typing would go on saving into the
    /// Trash; so the text takes no edits until the file is put back.
    private(set) var isInTrash = false
    /// The encoding the file was read in with certainty, which saving
    /// writes it back in (ENCODING-01.2). Nil when Lauda isn't sure of it:
    /// the text takes no edits and nothing is written over the file
    /// (ENCODING-01.3, ENCODING-01.6).
    private(set) var encoding: TextEncoding? = .utf8
    /// What Revert to Saved brings back: the text as the file was opened, or
    /// as it was last saved with Save, as in the Electron edition.
    @ObservationIgnored private var revertText: String?
    /// The reader is being asked whether to keep unsaved edits or the file
    /// as it changed in the Trash. Until they answer nothing is saved into
    /// the file, and the document neither closes nor lets the app quit.
    @ObservationIgnored private(set) var asksWhichTextToKeep = false
    /// The question about closing, while it is up: asked again, by a second
    /// ⌘W or a ⌘Q, it is not put up twice, and it is taken down when what
    /// it says stops being true.
    @ObservationIgnored private var closingQuestion: NSWindow?
    @ObservationIgnored private var trashWatch: DispatchSourceFileSystemObject?

    var scrollSync = ScrollSync()
    /// Whether this document's panes scroll together. The chain on the
    /// divider parts them, to read one place while writing in another, and
    /// joins them again; a document opens with them joined.
    var scrollsLinked = true {
        didSet {
            // Joined again, the editor comes to the preview: the two may have
            // drifted far apart, and the reader was reading there. Shared in
            // the same turn as the joining, so that the position the editor
            // shared while apart never reaches the preview.
            if scrollsLinked, !oldValue, let here = previewActions.position() {
                scrollSync = here
            }
        }
    }
    /// Whether each pane has more than fits in it. The chain shows only
    /// while both have: joined or apart makes no difference to a pane with
    /// nowhere to scroll, as a scroll bar makes none.
    var editorScrollable = false
    var previewScrollable = false
    var panesScroll: Bool { editorScrollable && previewScrollable }
    /// Bridges to this document's panes, and the find bar over them.
    @ObservationIgnored let editorActions: EditorActions
    @ObservationIgnored let previewActions: PreviewActions
    @ObservationIgnored let findSession: FindSession

    override init() {
        let editor = EditorActions()
        let preview = PreviewActions()
        editorActions = editor
        previewActions = preview
        findSession = FindSession(editor: editor, preview: preview)
        super.init()
        // The editor keeps its own undo stack for typing; a second one here
        // would only interleave with it.
        hasUndoManager = false
        title = displayName
    }

    override class var autosavesInPlace: Bool { true }

    /// Why the text takes no edits now, when it takes none.
    enum Lock {
        /// The file is in the Trash (TRASH-01).
        case inTrash
        /// Lauda isn't sure of the file's encoding (ENCODING-01.3).
        case unsureOfEncoding
    }

    /// The Trash first, as for any file: put back, a file Lauda isn't sure
    /// of is locked again for its encoding (ENCODING-01.6).
    var lock: Lock? {
        if isInTrash { return .inTrash }
        return encoding == nil ? .unsureOfEncoding : nil
    }

    /// Gives the keyboard to the pane that types or scrolls in `mode`;
    /// false while that pane doesn't exist yet.
    func takeKeyboard(in mode: ViewMode) -> Bool {
        // Locked, the panes take nothing, the keyboard included: done, with
        // nothing to wait for.
        guard lock == nil else { return true }
        return mode == .previewOnly ? previewActions.focus() : editorActions.focus()
    }

    // MARK: - Reading and writing

    /// Every read decides again whether the text takes edits: another app
    /// may have written the file in another encoding since.
    override func read(from data: Data, ofType typeName: String) throws {
        let decoded = TextEncoding.decode(data)
        if decoded.encoding == nil {
            Log.documents.notice("Opened a file read-only: its encoding is uncertain")
        }
        text = decoded.text
        savedText = decoded.text
        encoding = decoded.encoding
        // The first read is the opening; later ones bring in another app's
        // changes, which a revert takes back as well.
        if revertText == nil {
            revertText = decoded.text
        }
    }

    /// The text in the encoding the file came in. A document Lauda isn't
    /// sure of is never saved over its file (see save), so what this
    /// writes for it goes somewhere new, as Duplicate's copy does: in
    /// UTF-8, which the copy reads back with certainty (ENCODING-01.10).
    override func data(ofType typeName: String) throws -> Data {
        (encoding ?? .utf8).encode(text)
    }

    /// What typing does: the text changes and the document knows it did,
    /// which marks it edited and schedules the autosave.
    func edit(_ newText: String) {
        guard newText != text, lock == nil else { return }
        text = newText
        updateChangeCount(.changeDone)
    }

    override func save(
        to url: URL,
        ofType typeName: String,
        for saveOperation: NSDocument.SaveOperationType,
        completionHandler: @escaping (Error?) -> Void
    ) {
        // Nothing is written into the Trash: not by Save, not by the
        // autosave of an edit made just before the file went. The document
        // stays edited, so that edit is saved once the file is put back.
        // Saving somewhere else (Save As, Duplicate) is a way out and goes on.
        // Nor into the file while the reader is being asked which text to
        // keep (see readAgainAfterPutBack): a save then, the autosave's or
        // Save's, would answer for them. Nor ever over a file Lauda isn't
        // sure of (ENCODING-01.6).
        let keepsTheFile = url == fileURL && (asksWhichTextToKeep || encoding == nil)
        guard !Trash.contains(url), !keepsTheFile else {
            completionHandler(nil)
            return
        }
        // Taken once, so an edit arriving mid-write isn't recorded as saved.
        let written = text
        super.save(to: url, ofType: typeName, for: saveOperation) { [weak self] error in
            // An untitled document autosaved elsewhere isn't saved as far as
            // the reader is concerned; every other write put it in its file.
            if error == nil, saveOperation != .autosaveElsewhereOperation {
                self?.noteSaved(written, at: url, byTheReader: saveOperation == .saveOperation || saveOperation == .saveAsOperation)
            }
            completionHandler(error)
        }
    }

    /// AppKit calls these overrides on the main thread: this document is
    /// opened and closed by the app itself, never read concurrently nor
    /// saved on a background queue (NSDocument's two switches for that are
    /// off by default and stay off), so the hop is an assertion, not a wish.
    private func inWindow(_ work: @MainActor (any DocumentHost) -> Void) {
        MainActor.assumeIsolated { work(Self.host ?? Workspace.shared) }
    }

    /// The window documents join. Settable so a test can put its own there.
    @MainActor static var host: (any DocumentHost)?

    /// A save the reader asked for (Save, Save As) is also what Revert to
    /// Saved goes back to, and puts the file in Open Recent. An autosave does
    /// neither: it would bring every open file back into the menu moments
    /// after Clear Menu emptied it.
    private func noteSaved(_ written: String, at url: URL, byTheReader: Bool) {
        savedText = written
        savedDate = Date()
        isEdited = isDocumentEdited
        if byTheReader {
            revertText = written
            RecentDocuments.note(url)
        }
        inWindow { $0.documentDidSave() }
    }

    // MARK: - What the tab strip shows

    override func updateChangeCount(_ change: NSDocument.ChangeType) {
        super.updateChangeCount(change)
        isEdited = isDocumentEdited
    }

    // Inherited storage, not this class's to track: only the name that
    // follows from it is observed.
    @ObservationIgnored
    override var fileURL: URL? {
        didSet {
            title = displayName
            let wasInTrash = isInTrash
            isInTrash = fileURL.map { Trash.contains($0) } ?? false
            if wasInTrash, !isInTrash {
                readAgainAfterPutBack()
            }
            watchForTheTrashBeingEmptied()
        }
    }

    /// A file in the Trash can stop existing: the Trash is emptied, which
    /// no file presenter hears of (the Finder deletes without coordinating).
    /// The file itself is watched instead, for as long as it is there.
    private func watchForTheTrashBeingEmptied() {
        trashWatch?.cancel()
        trashWatch = nil
        guard isInTrash, let fileURL else { return }
        let descriptor = open(fileURL.path, O_EVTONLY)
        guard descriptor >= 0 else {
            // Unwatched, the notice would stay over a file that is gone.
            Log.documents.failure("Watching a file in the Trash", POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO))
            return
        }
        let watch = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .delete, queue: .main)
        watch.setEventHandler { [weak self] in self?.fileInTheTrashWasDeleted() }
        watch.setCancelHandler { Darwin.close(descriptor) }
        watch.resume()
        trashWatch = watch
    }

    /// Nothing is left to put back. With no edits kept the document has
    /// nothing the reader could lose and closes. With edits kept (see save)
    /// it becomes an untitled document holding them, to be saved somewhere
    /// or let go as any new document is.
    private func fileInTheTrashWasDeleted() {
        guard isInTrash, let fileURL else { return }
        // Replaced, not gone: another app wrote a new file over the old one.
        guard !FileManager.default.fileExists(atPath: fileURL.path) else {
            watchForTheTrashBeingEmptied()
            return
        }
        guard isDocumentEdited else {
            close()
            return
        }
        // No file is also "out of the Trash" to fileURL's didSet, which
        // calls readAgainAfterPutBack: it finds no file and does nothing.
        self.fileURL = nil
        fileModificationDate = nil
        // AppKit numbers a document untitled when it is made, and this one
        // was made with a file (measured: with the name reset to nil it
        // came out "Untitled -1"). It takes the name a new document would
        // get now.
        displayName = MarkdownDocument().displayName
        // The session forgets the file that is gone.
        inWindow { $0.documentDidSave() }
        // A question about closing says the file is in the Trash, and its
        // Close would lose edits that can now be saved somewhere: it is
        // answered Cancel, and closing again asks what a new document asks.
        if let closingQuestion {
            // By the document's window, not the sheet's parent: a question
            // still waiting behind another sheet has no parent yet.
            (windowForSheet ?? closingQuestion.sheetParent)?.endSheet(closingQuestion, returnCode: .alertSecondButtonReturn)
        }
    }

    /// What the Find commands reach: nothing while the text is locked,
    /// when the bar would open under the notice, with the keyboard.
    var findSessionInReach: FindSession? { lock == nil ? findSession : nil }

    /// Out of the Trash, put back by the Finder or moved anywhere else: the
    /// file may have changed while it was there, so the text is read from it
    /// again. Once AppKit is done moving the document, and never over edits
    /// still unsaved: those were kept out of the Trash (see save) and are
    /// saved now. When the file changed there as well, only the reader knows
    /// which of the two texts is the one to keep.
    private func readAgainAfterPutBack() {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isInTrash, let fileURL = self.fileURL else { return }
            guard self.isDocumentEdited else {
                self.readFile(at: fileURL)
                return
            }
            do {
                // A file that can't be read can't be compared: nothing is
                // saved now and the edits stay, for the next save to take.
                // Nor is a file in another encoding the one saved, whatever
                // its text: rewritten in one Lauda isn't sure of, it is not
                // to be saved over without asking (ENCODING-01.6).
                let onDisk = TextEncoding.decode(try Data(contentsOf: fileURL))
                guard onDisk.text != self.savedText || onDisk.encoding != self.encoding else {
                    self.saveKeptEdits()
                    return
                }
                self.askWhichTextToKeep()
            } catch {
                Log.documents.failure("Reading a document put back from the Trash", error)
            }
        }
    }

    private func readFile(at fileURL: URL) {
        guard let fileType else { return }
        do {
            try revert(toContentsOf: fileURL, ofType: fileType)
        } catch {
            Log.documents.failure("Reading a document put back from the Trash", error)
        }
    }

    private func saveKeptEdits() {
        autosave(withImplicitCancellability: false) { error in
            if let error {
                Log.documents.failure("Saving a document put back from the Trash", error)
            }
        }
    }

    /// The file changed in the Trash and the text changed here: asked in a
    /// sheet, with the tab brought forward as every question about a
    /// document is. With no window to ask in, the edits stay, unsaved, and
    /// the next save is AppKit's to settle.
    private func askWhichTextToKeep() {
        // Thrown away and put back again before the answer: one question.
        guard !asksWhichTextToKeep else { return }
        inWindow { $0.select(self) }
        guard let window = windowForSheet else { return }
        asksWhichTextToKeep = true
        let alert = NSAlert()
        alert.messageText = String(localized: "“\(title)” changed while it was in the Trash")
        alert.informativeText = String(localized: "Keep the changes you made here, or use the file as it is now?")
        alert.addButton(withTitle: String(localized: "Keep My Changes"))
        alert.addButton(withTitle: String(localized: "Use the File"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self else { return }
            self.asksWhichTextToKeep = false
            // The file is where it is now, not where it was when asked. Back
            // in the Trash, the edits go on kept and the next put back asks.
            guard !self.isInTrash, let fileURL = self.fileURL else { return }
            guard response == .alertFirstButtonReturn else {
                self.readFile(at: fileURL)
                return
            }
            // The reader has seen the file changed and chose: the date the
            // save compares is the file's of now, so AppKit doesn't ask again.
            self.fileModificationDate = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            self.saveKeptEdits()
        }
    }

    override var displayName: String! {
        get { super.displayName }
        set {
            super.displayName = newValue
            title = super.displayName
        }
    }

    // MARK: - Tabs instead of windows

    /// No window of its own: the document joins the workspace as a tab. An
    /// old version the system's Versions browser opens is no file of the
    /// reader's: it gets no tab and no place in Open Recent.
    override func makeWindowControllers() {
        guard !isInViewingMode else { return }
        if let fileURL {
            RecentDocuments.note(fileURL)
        }
        inWindow { $0.add(self) }
    }

    /// Opening a file that is already open asks its document to show
    /// itself, which here means its tab.
    override func showWindows() {
        inWindow { $0.select(self) }
    }

    /// Whether to keep unsaved text is asked in a sheet, and a sheet needs the
    /// window to be showing the document it asks about. Every way of closing
    /// comes through here, so the tab comes forward for all of them.
    override func canClose(
        withDelegate delegate: Any,
        shouldClose shouldCloseSelector: Selector?,
        contextInfo: UnsafeMutableRawPointer?
    ) {
        if isDocumentEdited, fileURL == nil {
            inWindow { $0.select(self) }
        }
        // A question on screen about this document is answered before it
        // closes: closing under it would lose the edits it asks about.
        guard !asksWhichTextToKeep else {
            reply(to: delegate, selector: shouldCloseSelector, shouldClose: false, contextInfo: contextInfo)
            return
        }
        if losesEditsOnClosing {
            askWhetherToLoseEdits { [weak self] close in
                self?.reply(to: delegate, selector: shouldCloseSelector, shouldClose: close, contextInfo: contextInfo)
            }
            return
        }
        super.canClose(withDelegate: delegate, shouldClose: shouldCloseSelector, contextInfo: contextInfo)
    }

    /// Edits kept out of the Trash (see save) have nowhere to be saved:
    /// closing loses them, which is the reader's to say.
    var losesEditsOnClosing: Bool { isDocumentEdited && isInTrash }

    /// Asked in a sheet, with the tab in front. With no window to ask in
    /// there is nobody to ask, and the answer is yes.
    func askWhetherToLoseEdits(then answer: @escaping (Bool) -> Void) {
        inWindow { $0.select(self) }
        guard let window = windowForSheet else {
            answer(true)
            return
        }
        // Asked again (a second ⌘W) while its question is up: one is enough.
        guard closingQuestion == nil else {
            answer(false)
            return
        }
        let alert = NSAlert()
        alert.messageText = String(localized: "Close “\(title)” without saving?")
        alert.informativeText = String(localized: "The file is in the Trash, so your changes can't be saved. Put it back to keep them.")
        // Return loses nothing: the button that does has to be clicked.
        let close = alert.addButton(withTitle: String(localized: "Close"))
        close.hasDestructiveAction = true
        close.keyEquivalent = ""
        alert.addButton(withTitle: String(localized: "Cancel"))
        closingQuestion = alert.window
        alert.beginSheetModal(for: window) { [weak self] response in
            self?.closingQuestion = nil
            answer(response == .alertFirstButtonReturn)
        }
    }

    /// Every way of closing ends here (the tab's button, the window, Quit),
    /// so this is where the workspace hears of it. It has to hear first:
    /// a document closes the windows it holds, and the shared window must
    /// be with a document that stays.
    override func close() {
        trashWatch?.cancel()
        trashWatch = nil
        inWindow { $0.willClose(self) }
        super.close()
    }

    /// The window's close button means every tab. AppKit asks only the
    /// document the window is with, here (measured on macOS 27: the button
    /// sends a private action of the window, never `performClose`), and
    /// closing every document from inside that question waits forever on the
    /// one being asked. So AppKit hears no, and the workspace closes every
    /// tab once the question is over; the last one takes the window.
    override func shouldCloseWindowController(
        _ windowController: NSWindowController,
        delegate: Any?,
        shouldClose shouldCloseSelector: Selector?,
        contextInfo: UnsafeMutableRawPointer?
    ) {
        reply(to: delegate, selector: shouldCloseSelector, shouldClose: false, contextInfo: contextInfo)
        DispatchQueue.main.async { [weak self] in
            self?.inWindow { $0.closeEveryTab() }
        }
    }

    /// Answers one of AppKit's questions about closing, which it asks with a
    /// delegate and a selector shaped `document:shouldClose:contextInfo:`.
    private func reply(
        to delegate: Any?, selector: Selector?, shouldClose: Bool, contextInfo: UnsafeMutableRawPointer?
    ) {
        guard let delegate = delegate as? NSObject, let selector,
            let method = class_getInstanceMethod(type(of: delegate), selector)
        else { return }
        typealias Reply = @convention(c) (NSObject, Selector, NSDocument, Bool, UnsafeMutableRawPointer?) -> Void
        unsafeBitCast(method_getImplementation(method), to: Reply.self)(delegate, selector, self, shouldClose, contextInfo)
    }

    // MARK: - Revert, Rename and Move

    /// File > Revert to Saved, asked in a sheet. AppKit's own revert goes
    /// through the system's Versions browser, which a document without a
    /// window of its own can't enter: it found no window to show, and the
    /// old versions it opened came up as tabs.
    override func revertToSaved(_ sender: Any?) {
        guard fileURL != nil, lock == nil, let revertText, revertText != text, let window = windowForSheet else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Revert to the last saved version of “\(title)”?")
        alert.informativeText = String(localized: "Your current changes will be lost.")
        alert.addButton(withTitle: String(localized: "Revert"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            self?.edit(revertText)
        }
    }

    /// File > Rename…: the name, in a sheet over the window. AppKit's own
    /// rename edits the title in the title bar, which is hidden while the
    /// tabs are there, so it did nothing.
    override func rename(_ sender: Any?) {
        guard let fileURL, let window = windowForSheet else { return }
        let field = NSTextField(string: fileURL.lastPathComponent)
        field.frame = NSRect(x: 0, y: 0, width: 280, height: 24)
        let alert = NSAlert()
        alert.messageText = String(localized: "Rename")
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Rename"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self else { return }
            var name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !name.contains("/") else { return }
            // A name typed without an extension keeps the file's.
            if (name as NSString).pathExtension.isEmpty, !fileURL.pathExtension.isEmpty {
                name += "." + fileURL.pathExtension
            }
            self.relocate(to: fileURL.deletingLastPathComponent().appendingPathComponent(name), in: window)
        }
        // The field has the keyboard, with the name selected without its
        // extension, as the Finder does.
        let base = (fileURL.deletingPathExtension().lastPathComponent as NSString).length
        DispatchQueue.main.async {
            alert.window.makeFirstResponder(field)
            field.currentEditor()?.selectedRange = NSRange(location: 0, length: base)
        }
    }

    /// File > Move To…: a folder, chosen in a panel over the window. AppKit's
    /// own Move To opens from the title bar as well, and failed to start
    /// while the tabs hid the title.
    override func move(_ sender: Any?) {
        guard let fileURL, let window = windowForSheet else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = fileURL.deletingLastPathComponent()
        panel.prompt = String(localized: "Move")
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let folder = panel.url else { return }
            self?.relocate(to: folder.appendingPathComponent(fileURL.lastPathComponent), in: window)
        }
    }

    /// Moves the file AppKit's way, coordinated and with the document
    /// following it, and says in a sheet what went wrong, such as a file of
    /// that name already there.
    private func relocate(to destination: URL, in window: NSWindow) {
        guard let fileURL, destination.standardizedFileURL != fileURL.standardizedFileURL else { return }
        move(to: destination) { [weak self] error in
            guard let self else { return }
            if let error {
                self.presentError(error, modalFor: window, delegate: nil, didPresent: nil, contextInfo: nil)
                return
            }
            RecentDocuments.note(destination)
            self.inWindow { $0.documentDidSave() }
        }
    }
}
