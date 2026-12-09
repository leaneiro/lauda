import AppKit
import Testing
@testable import Lauda
@testable import LaudaCore

/// The encoding rule (features/F03, ENCODING-01) through the real window:
/// the workspace with its panes, far off every screen, a file of the corpus
/// in the stage's own folder, and keys sent to the window as the keyboard
/// sends them. What a test of the document alone can't see is here: who has
/// the keyboard, what the editor takes, what a save writes. What only the
/// eye sees (the notice, the faded text) is in the audit's captures.
extension OpenDocumentsSuites {
@MainActor
@Suite(.serialized, .enabled(if: TestMachine.drawsWithMetal))
struct EncodingEndToEndTests {
    /// The app with one file of the corpus open, under its own name and
    /// with its bytes as the corpus has them.
    private struct Scene {
        let stage: AuditStage
        let document: MarkdownDocument
        let url: URL
        let bytes: Data

        /// Runs `body` on a scene of its own, taken down whatever happens
        /// in it.
        @MainActor static func run(_ file: String, _ body: (Scene) async throws -> Void) async throws {
            let bytes = try Data(contentsOf: Corpus.files.appendingPathComponent(file))
            try await AuditStage.run(opening: file, data: bytes) { stage, document in
                try await body(Scene(stage: stage, document: document, url: try #require(document.fileURL), bytes: bytes))
            }
        }

        @MainActor var onDisk: Data {
            (try? Data(contentsOf: url)) ?? Data()
        }

        @MainActor func modified() throws -> Date {
            try #require(try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
        }

        @MainActor func isOpen(_ document: MarkdownDocument) -> Bool {
            stage.workspace.documents.contains { $0 === document }
        }
    }

    /// Typed into the files of the corpus, none of which has one.
    private static let z = "z"
    private static let zKey: UInt16 = 6

    private nonisolated static let readWithCertainty = ["utf16le-bom.md", "utf-16be-bom.md", "utf8-bom.md"]
    private nonisolated static let notReadWithCertainty = ["windows-1252.md", "utf-8-bad-byte.md", "latin1.md"]

    private static func save(_ document: MarkdownDocument, to url: URL, as operation: NSDocument.SaveOperationType) async {
        await withCheckedContinuation { done in
            document.save(to: url, ofType: "net.daringfireball.markdown", for: operation) { _ in done.resume() }
        }
    }

    /// Written as another app writes, under a file coordinator, which is
    /// what tells an open document its file changed. Off the main thread,
    /// where the coordinator waits for the document (see FinderMove).
    private static func writeAsAnotherApp(_ data: Data, to url: URL) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            DispatchQueue.global().async {
                var coordinationError: NSError?
                var writeError: Error?
                NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { url in
                    do {
                        try data.write(to: url)
                    } catch {
                        writeError = error
                    }
                }
                if let error = coordinationError ?? writeError {
                    done.resume(throwing: error)
                } else {
                    done.resume()
                }
            }
        }
    }

    // MARK: - Read with certainty

    @Test("ENCODING-01.1 a file read with certainty opens unlocked, with the keyboard, and takes what is typed", arguments: readWithCertainty)
    func aFileReadWithCertaintyTakesWhatIsTyped(_ file: String) async throws {
        try await Scene.run(file) { scene in
            #expect(await scene.stage.wait { scene.stage.keyboardIsInTheEditor })
            let before = scene.document.text
            #expect(scene.document.lock == nil)
            #expect(!(scene.stage.editor?.string.hasPrefix("\u{FEFF}") ?? true))

            scene.stage.press(Self.z, keyCode: Self.zKey)

            #expect(await scene.stage.wait { AuditStage.typed(Self.z, into: before, gives: scene.document.text) })
        }
    }

    /// Saved as the autosave saves: Save (⌘S) writes the same bytes, and
    /// would also put the file in Open Recent, kept in the settings of
    /// whoever runs this.
    @Test("ENCODING-01.2 the autosave writes the file back in the encoding it came in, behind the same mark", arguments: readWithCertainty)
    func theAutosaveWritesTheFileBackInTheEncodingItCameIn(_ file: String) async throws {
        try await Scene.run(file) { scene in
            let encoding = try #require(TextEncoding.decode(scene.bytes).encoding)
            #expect(await scene.stage.wait { scene.stage.keyboardIsInTheEditor })
            scene.stage.press(Self.z, keyCode: Self.zKey)
            #expect(await scene.stage.wait { scene.document.isDocumentEdited })

            await Self.save(scene.document, to: scene.url, as: .autosaveInPlaceOperation)

            #expect(TextEncoding.decode(scene.onDisk) == DecodedText(text: scene.document.text, encoding: encoding))
        }
    }

    // MARK: - Not read with certainty

    @Test("ENCODING-01.3 ENCODING-01.5 a file not read with certainty opens locked: its editor takes no text, no selection and not the keyboard", arguments: notReadWithCertainty)
    func aFileNotReadWithCertaintyOpensLocked(_ file: String) async throws {
        try await Scene.run(file) { scene in
            let editor = try #require(scene.stage.editor)

            #expect(scene.document.lock == .unsureOfEncoding)
            #expect(await scene.stage.wait { !editor.isEditable && !editor.isSelectable })
            #expect(!scene.stage.keyboardIsInTheEditor)
            // ENCODING-01.8 and ENCODING-01.9: the editor shows the text as read.
            #expect(editor.string == TextEncoding.decode(scene.bytes).text)
        }
    }

    @Test("ENCODING-01.3 ENCODING-01.7 in a tab beside another file only its own tab is locked, and the other takes what is typed") func inATabBesideAnotherFileOnlyItsOwnTabIsLocked() async throws {
        try await Scene.run("windows-1252.md") { scene in
            let other = try scene.stage.open("outro.md", text: "outro")
            #expect(await scene.stage.wait { scene.stage.workspace.selected === other && scene.stage.keyboardIsInTheEditor })

            scene.stage.press(Self.z, keyCode: Self.zKey)

            #expect(await scene.stage.wait { AuditStage.typed(Self.z, into: "outro", gives: other.text) })
            #expect(other.lock == nil)
            #expect(scene.stage.lockedEditors == 1)
            #expect(scene.document.lock == .unsureOfEncoding)
        }
    }

    @Test("ENCODING-01.4 Escape, and a change of tab and back, leave it locked") func escapeAndAChangeOfTabLeaveItLocked() async throws {
        try await Scene.run("windows-1252.md") { scene in
            // Escape as it arrives with the notice in front: at whoever has
            // the keyboard, which is the window.
            #expect(await scene.stage.wait { scene.stage.window?.firstResponder === scene.stage.window })
            scene.stage.window?.tryToPerform(#selector(NSResponder.cancelOperation(_:)), with: nil)
            #expect(scene.document.lock == .unsureOfEncoding)

            let other = try scene.stage.open("outro.md", text: "outro")
            #expect(await scene.stage.wait { scene.stage.workspace.selected === other && scene.stage.keyboardIsInTheEditor })
            scene.stage.workspace.select(scene.document)

            #expect(await scene.stage.wait { scene.stage.workspace.selected === scene.document && scene.stage.editor?.isEditable == false })
            #expect(scene.document.lock == .unsureOfEncoding)
            #expect(await scene.stage.wait { !scene.stage.keyboardIsInTheEditor })
        }
    }

    @Test("ENCODING-01.6 nothing typed, deleted, undone or formatted reaches the text") func nothingReachesTheText() async throws {
        try await Scene.run("windows-1252.md") { scene in
            let editor = try #require(scene.stage.editor)
            let shown = scene.document.text

            // What a key ends in, what Delete does and what Edit > Undo
            // sends, given to the editor all the same, and the Format menu.
            editor.insertText(Self.z, replacementRange: NSRange(location: 0, length: 0))
            editor.tryToPerform(#selector(NSText.delete(_:)), with: nil)
            editor.tryToPerform(Selector(("undo:")), with: nil)
            scene.document.editorActions.toggleBold()
            scene.document.editorActions.insertLink()

            #expect(editor.string == shown)
            #expect(scene.document.text == shown)
            #expect(!scene.document.isDocumentEdited)
        }
    }

    @Test("ENCODING-01.6 Save and the autosave write nothing over the file", arguments: notReadWithCertainty)
    func saveAndTheAutosaveWriteNothing(_ file: String) async throws {
        try await Scene.run(file) { scene in
            let before = try scene.modified()

            await Self.save(scene.document, to: scene.url, as: .saveOperation)
            await Self.save(scene.document, to: scene.url, as: .autosaveInPlaceOperation)
            scene.document.save(nil)
            try await Task.sleep(for: .seconds(1))

            #expect(try scene.modified() == before)
            #expect(scene.onDisk == scene.bytes)
        }
    }

    @Test("ENCODING-01.6 ENCODING-01.7 quitting and closing the tab ask nothing and leave the bytes as they were") func quittingAndClosingAskNothing() async throws {
        try await Scene.run("utf-8-bad-byte.md") { scene in
            var mayQuit: Bool?
            scene.stage.workspace.askAboutEditsLostOnQuitting { mayQuit = $0 }
            #expect(mayQuit == true)

            let other = try scene.stage.open("outro.md", text: "outro")
            scene.stage.workspace.close(scene.document)

            #expect(await scene.stage.wait { !scene.isOpen(scene.document) })
            #expect(scene.isOpen(other))
            #expect(scene.stage.window?.attachedSheet == nil)
            #expect(scene.onDisk == scene.bytes)
        }
    }

    /// The Trash first, as it is with any file: put back, the encoding
    /// locks it again, and the Trash's put back doesn't unlock it.
    @Test("ENCODING-01.6 thrown away it is locked as the Trash locks, and put back it is locked again for its encoding, the bytes as they were") func thrownAwayAndPutBackItStaysLocked() async throws {
        try await Scene.run("windows-1252.md") { scene in
            let trash = scene.stage.folder.appendingPathComponent(".Trash", isDirectory: true)
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            let trashed = trash.appendingPathComponent(scene.url.lastPathComponent)

            try await FinderMove.move(scene.url, to: trashed)
            #expect(await scene.stage.wait { scene.document.lock == .inTrash })

            try await FinderMove.move(trashed, to: scene.url)
            #expect(await scene.stage.wait { scene.document.lock == .unsureOfEncoding })
            // Past the reading again of a file put back, which comes a turn later.
            try await Task.sleep(for: .milliseconds(500))

            #expect(scene.document.lock == .unsureOfEncoding)
            #expect(scene.stage.editor?.isEditable == false)
            #expect(scene.onDisk == scene.bytes)
        }
    }

    // MARK: - Duplicate

    /// The copy is saved somewhere new as Save saves an untitled document:
    /// to a file it doesn't have yet, here one in the stage's folder.
    @Test(
        "ENCODING-01.10 Duplicate opens an untitled copy of the text as shown, which takes edits and is saved in UTF-8 without a mark",
        arguments: ["windows-1252.md", "utf-8-bad-byte.md"]
    )
    func duplicateOpensACopyThatTakesEdits(_ file: String) async throws {
        try await Scene.run(file) { scene in
            let shown = scene.document.text

            let copy = try scene.stage.duplicate(scene.document)

            #expect(await scene.stage.wait { scene.stage.workspace.selected === copy && scene.stage.keyboardIsInTheEditor })
            #expect(copy.fileURL == nil)
            #expect(copy.lock == nil)
            #expect(copy.text == shown)
            scene.stage.press(Self.z, keyCode: Self.zKey)
            #expect(await scene.stage.wait { AuditStage.typed(Self.z, into: shown, gives: copy.text) })

            // Saved to a new file without the menu's Save, which would put
            // it in Open Recent, kept in the settings of whoever runs this.
            let saved = scene.stage.folder.appendingPathComponent("copy.md")
            await Self.save(copy, to: saved, as: .saveToOperation)

            #expect(try Data(contentsOf: saved) == Data(copy.text.utf8))
            #expect(scene.onDisk == scene.bytes)
            #expect(scene.document.lock == .unsureOfEncoding)
        }
    }

    // MARK: - The file moves or changes

    /// The Trash's put back with an edit kept (TRASH-01.11) saves it only
    /// over the file it read: rewritten there in an encoding Lauda isn't
    /// sure of, the file changed, even with the same text, and the reader is
    /// asked (TRASH-01.13).
    @Test("ENCODING-01.6 an edit kept in the Trash is not saved over a file rewritten there in Windows-1252, even with the same text") func anEditKeptIsNotSavedOverAFileRewrittenWithoutCertainty() async throws {
        try await AuditStage.run(opening: "cafe.md", data: Data("café".utf8)) { stage, document in
            let home = try #require(document.fileURL)
            let trash = stage.folder.appendingPathComponent(".Trash", isDirectory: true)
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            let trashed = trash.appendingPathComponent(home.lastPathComponent)
            #expect(await stage.wait { stage.keyboardIsInTheEditor })
            stage.press(Self.z, keyCode: Self.zKey)
            #expect(await stage.wait { document.isDocumentEdited })
            try await FinderMove.move(home, to: trashed)
            #expect(await stage.wait { document.lock == .inTrash })
            // "café" in Windows-1252.
            let windows1252 = Data([0x63, 0x61, 0x66, 0xE9])
            try windows1252.write(to: trashed)

            try await FinderMove.move(trashed, to: home)

            #expect(await stage.wait { stage.window?.attachedSheet != nil })
            #expect(try Data(contentsOf: home) == windows1252)
            // Use the File: the file is read, and Lauda isn't sure of it.
            if let window = stage.window, let sheet = window.attachedSheet {
                window.endSheet(sheet, returnCode: .alertSecondButtonReturn)
            }
            #expect(await stage.wait { document.lock == .unsureOfEncoding })
            #expect(try Data(contentsOf: home) == windows1252)
        }
    }

    /// Move To… and Rename… both move the file AppKit's way, with
    /// NSDocument.move(to:).
    @Test("Move To and Rename take the file along with its bytes, and it stays locked") func moveToAndRenameTakeTheFileAlong() async throws {
        try await Scene.run("windows-1252.md") { scene in
            let desk = scene.stage.folder.appendingPathComponent("Desk", isDirectory: true)
            try FileManager.default.createDirectory(at: desk, withIntermediateDirectories: true)
            let target = desk.appendingPathComponent("orçamento.md")

            await withCheckedContinuation { done in
                scene.document.move(to: target) { _ in done.resume() }
            }

            #expect(try Data(contentsOf: target) == scene.bytes)
            #expect(!FileManager.default.fileExists(atPath: scene.url.path))
            #expect(scene.document.lock == .unsureOfEncoding)
            #expect(scene.stage.editor?.isEditable == false)
        }
    }

    @Test("rewritten in UTF-8 by another app, the file is read again, unlocked, and takes what is typed") func rewrittenWithCertaintyItIsUnlocked() async throws {
        try await Scene.run("windows-1252.md") { scene in
            try await Self.writeAsAnotherApp(Data("# Orçamento\n".utf8), to: scene.url)

            #expect(await scene.stage.wait(upTo: 10) { scene.document.lock == nil && scene.stage.editor?.isEditable == true })
            #expect(scene.document.text == "# Orçamento\n")
        }
    }

    @Test("rewritten in Windows-1252 by another app, an unedited file is read again and locked") func rewrittenWithoutCertaintyItIsLocked() async throws {
        try await Scene.run("utf8-bom.md") { scene in
            let windows1252 = try Data(contentsOf: Corpus.files.appendingPathComponent("windows-1252.md"))

            try await Self.writeAsAnotherApp(windows1252, to: scene.url)

            #expect(await scene.stage.wait(upTo: 10) { scene.document.lock == .unsureOfEncoding && scene.stage.editor?.isEditable == false })
            #expect(scene.document.text == TextEncoding.decode(windows1252).text)
            #expect(scene.onDisk == windows1252)
        }
    }
}
}
