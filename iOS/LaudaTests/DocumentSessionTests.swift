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
