import Foundation
import Testing
@testable import LaudaPhone

/// The file on disk after the editor had it: untouched when nothing was
/// edited, and in the encoding it came in when something was (IPHONE-01).
/// Each test works in a folder of its own under the temporary folder.
@MainActor
struct DocumentSessionTests {
    private let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "DocumentSessionTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// IPHONE-01.6: the same bytes and the same date.
    @Test func aDocumentOpenedAndClosedWithoutEditingIsNotWritten() async throws {
        let url = try write(Data("# Field notes\n\nThe end.\n".utf8), named: "field-notes.md", dated: .now.addingTimeInterval(-3600))
        let before = try snapshot(url)

        let session = DocumentSession(url: url)
        await session.open()
        #expect(session.state == .open)
        #expect(session.file.text == "# Field notes\n\nThe end.\n")
        await session.close()

        #expect(try snapshot(url) == before)
    }

    /// IPHONE-01.2: a UTF-16 LE file with its BOM goes back the same way.
    @Test func aUTF16FileGoesBackInUTF16WithItsBOM() async throws {
        let original = Data([0xFF, 0xFE]) + Data("# Notas da reunião\n".utf16LittleEndian)
        let url = try write(original, named: "utf-16le-bom.md")

        let session = DocumentSession(url: url)
        await session.open()
        session.file.text = "# Notas da reunião x\n"
        await session.close()

        #expect(try Data(contentsOf: url) == Data([0xFF, 0xFE]) + Data("# Notas da reunião x\n".utf16LittleEndian))
    }

    /// IPHONE-01.3 and 01.4: a Windows-1252 file opens read-only, takes no
    /// change and is never written.
    @Test func aWindows1252FileOpensReadOnlyAndStaysAsItIs() async throws {
        // "Orçamento" in Windows-1252, where ç is the single byte 0xE7.
        let original = Data("# Or".utf8) + Data([0xE7]) + Data("amento\n".utf8)
        let url = try write(original, named: "windows-1252.md", dated: .now.addingTimeInterval(-3600))
        let before = try snapshot(url)

        let session = DocumentSession(url: url)
        await session.open()
        #expect(!session.file.canWrite)
        #expect(session.file.text == "# Orçamento\n")
        session.file.text = "# Orçamento x\n"
        await session.close()

        #expect(try snapshot(url) == before)
    }

    /// IPHONE-07.2: a new name in the same folder, with the same extension,
    /// bytes and date.
    @Test func renamingMovesTheFileAndKeepsItsBytes() async throws {
        let url = try write(Data("# Tables\n".utf8), named: "gfm-tables-tasks.md", dated: .now.addingTimeInterval(-3600))
        let before = try snapshot(url)
        let session = DocumentSession(url: url)
        await session.open()

        #expect(await session.rename(to: "tables"))
        await session.close()

        let renamed = folder.appending(path: "tables.md")
        #expect(session.url.lastPathComponent == "tables.md")
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try snapshot(renamed) == before)
    }

    /// IPHONE-07.3: an empty name, or one another file has, changes nothing.
    @Test func aNameTheFolderCantTakeLeavesTheFileAsItWas() async throws {
        let url = try write(Data("# Tables\n".utf8), named: "gfm-tables-tasks.md")
        try write(Data("# FAQ\n".utf8), named: "homebrew-faq.md")
        let session = DocumentSession(url: url)
        await session.open()

        #expect(await session.rename(to: "   ") == false)
        #expect(await session.rename(to: "homebrew-faq") == false)
        await session.close()

        #expect(session.url == url)
        #expect(try Data(contentsOf: url) == Data("# Tables\n".utf8))
        #expect(try Data(contentsOf: folder.appending(path: "homebrew-faq.md")) == Data("# FAQ\n".utf8))
    }

    /// IPHONE-07.4: the text on screen, in UTF-8 without a BOM, under the
    /// first free "<name> copy" name, and the original untouched.
    @Test func duplicatingWritesAUTF8CopyNextToTheList() async throws {
        let original = Data("# Or".utf8) + Data([0xE7]) + Data("amento\n".utf8)
        let url = try write(original, named: "windows-1252.md")
        let library = Library(folder: folder)
        let session = DocumentSession(url: url)
        await session.open()

        let copy = try session.duplicate(into: library)
        let second = try session.duplicate(into: library)
        await session.close()

        // "<name> copy" in the simulator's language ("cópia" in Portuguese).
        let base = String(localized: "\("windows-1252") copy")
        #expect(copy.lastPathComponent == "\(base).md")
        #expect(second.lastPathComponent == "\(base) 2.md")
        #expect(try Data(contentsOf: copy) == Data("# Orçamento\n".utf8))
        #expect(try Data(contentsOf: url) == original)
        #expect(MarkdownFile(data: try Data(contentsOf: copy)).canWrite)
    }

    /// IPHONE-06.3: "Saved" as opened, "Editing…" after a change, "Saved ·
    /// <time>" once written, and "Not saved yet" for a new document until
    /// the editor writes it.
    @Test func theSaveStatusFollowsTheText() async throws {
        let url = try write(Data("# Notes\n".utf8), named: "notes.md")
        let session = DocumentSession(url: url)
        await session.open()
        #expect(session.saveStatus == .saved(date: nil))

        session.file.text = "# Notes x\n"
        #expect(session.saveStatus == .editing)
        await session.save()
        guard case .saved(let date?) = session.saveStatus else {
            Issue.record("saved with its time, got \(session.saveStatus)")
            return
        }
        #expect(abs(date.timeIntervalSinceNow) < 60)
        await session.close()

        let fresh = DocumentSession(url: try write(Data(), named: "Untitled.md"), isNew: true)
        await fresh.open()
        #expect(fresh.saveStatus == .notSavedYet)
        await fresh.close()
    }

    private struct Snapshot: Equatable {
        let bytes: Data
        let modified: Date?
    }

    private func snapshot(_ url: URL) throws -> Snapshot {
        Snapshot(
            bytes: try Data(contentsOf: url),
            modified: try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        )
    }

    @discardableResult
    private func write(_ data: Data, named name: String, dated date: Date? = nil) throws -> URL {
        let url = folder.appending(path: name)
        try data.write(to: url)
        if let date {
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        }
        return url
    }
}

private extension String {
    var utf16LittleEndian: [UInt8] {
        utf16.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] }
    }
}
