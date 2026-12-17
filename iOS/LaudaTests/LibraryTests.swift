import Foundation
import Testing
@testable import LaudaPhone

/// What the list of documents shows: which files, in what order, and the
/// line that stands for each (LIBRARY-01, LIBRARY-04.1). Each test works in
/// a folder of its own under the temporary folder.
@MainActor
struct LibraryTests {
    private let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "LibraryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// LIBRARY-01.2: Markdown and plain text, newest first, no subfolders.
    @Test func theListHasTheFolderTextFilesNewestFirst() throws {
        try write("# Old\n", named: "old.md", minutesAgo: 30)
        try write("# New\n", named: "new.markdown", minutesAgo: 1)
        try write("plain\n", named: "notes.txt", minutesAgo: 10)
        try write("%PDF", named: "paper.pdf", minutesAgo: 0)
        let sub = folder.appending(path: "sub")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        try Data("# Inside\n".utf8).write(to: sub.appending(path: "inside.md"))

        let library = Library(folder: folder)
        library.reload()

        #expect(library.entries.map(\.name) == ["new", "notes", "old"])
    }

    /// LIBRARY-01.4, with the Rule's examples.
    @Test(arguments: [
        ("---\ntitle: FAQ\n---\n# FAQ (Frequently Asked Questions)\n\n* Table of Contents\n", "Table of Contents"),
        ("# Boas-vindas ao <span class=\"wordmark\">Lauda</span> 👋\n\nO <span class=\"wordmark\">Lauda</span> é um editor de Markdown com dois painéis:\n", "O Lauda é um editor de Markdown com dois painéis:"),
        ("# Tables, tasks and lists\n\n| Left | Centre | Right |\n|:--|:-:|--:|\n", "Left Centre Right"),
        ("Read **this** [first](https://example.com)\n", "Read this first"),
        ("---\n\nText\n", "Text"),
        ("> Quotes look like _this_.\n", "Quotes look like this."),
        ("- [ ] Buy snake_case milk\n", "Buy snake_case milk"),
        ("# Ideas\n", ""),
        ("", ""),
    ])
    func theExcerptIsTheFirstLineOfText(text: String, excerpt: String) {
        #expect(DocumentEntry.excerpt(of: text) == excerpt)
    }

    /// LIBRARY-01.5: the time today, the date before, and the size as the
    /// Files app writes it.
    @Test func theDetailsAreTheTimeOrTheDateAndTheSize() throws {
        let today = try write(String(repeating: "a", count: 549), named: "today.md", minutesAgo: 0)
        let older = try write("", named: "older.md", minutesAgo: 3 * 24 * 60)

        let todayEntry = try #require(DocumentEntry(url: today))
        let olderEntry = try #require(DocumentEntry(url: older))

        #expect(todayEntry.details() == "\(todayEntry.modified.formatted(date: .omitted, time: .shortened)) · 549 bytes")
        #expect(olderEntry.details() == "\(olderEntry.modified.formatted(date: .numeric, time: .omitted)) · Zero KB")
    }

    /// LIBRARY-04.1: the first free number, counted on the list's names.
    /// The name is the simulator's language's ("Sem título" in Portuguese).
    @Test func aNewDocumentTakesTheFirstFreeUntitledName() throws {
        #expect(Library.freeName("Untitled", taken: []) == "Untitled")
        #expect(Library.freeName("Untitled", taken: ["Untitled", "Untitled 2"]) == "Untitled 3")
        #expect(Library.freeName("Untitled", taken: ["Untitled", "Untitled 3"]) == "Untitled 2")

        let base = String(localized: "Untitled")
        let library = Library(folder: folder)
        try write("", named: "\(base).md", minutesAgo: 5)
        let url = try library.createDocument()
        #expect(url.lastPathComponent == "\(base) 2.md")
        #expect(try Data(contentsOf: url).isEmpty)
        #expect(library.entries.first?.name == "\(base) 2")
    }

    @discardableResult
    private func write(_ text: String, named name: String, minutesAgo: Double) throws -> URL {
        let url = folder.appending(path: name)
        try Data(text.utf8).write(to: url)
        try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-minutesAgo * 60)], ofItemAtPath: url.path)
        return url
    }
}
