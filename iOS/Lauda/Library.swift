import Foundation
import Observation
import LaudaCore

/// A document in Lauda's folder, as the list shows it (LIBRARY-01.3).
struct DocumentEntry: Identifiable, Equatable {
    let url: URL
    let name: String
    let excerpt: String
    let modified: Date
    let size: Int

    var id: URL { url }

    /// The extensions the list takes: Markdown's and plain text's
    /// (LIBRARY-01.2).
    static let fileExtensions: Set<String> = ["md", "markdown", "mdown", "mkd", "mkdn", "txt"]

    private static let resourceKeys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]

    /// Nil for anything the list doesn't show: a folder, a PDF.
    init?(url: URL) {
        guard Self.fileExtensions.contains(url.pathExtension.lowercased()),
              let values = try? url.resourceValues(forKeys: Self.resourceKeys),
              values.isRegularFile == true,
              let data = try? Data(contentsOf: url)
        else { return nil }
        self.url = url
        name = url.deletingPathExtension().lastPathComponent
        excerpt = Self.excerpt(of: TextEncoding.decode(data).text)
        modified = values.contentModificationDate ?? .distantPast
        size = values.fileSize ?? data.count
    }

    /// The time of the last change when it was today, or the date before
    /// that, and the size as the Files app writes it (LIBRARY-01.5).
    func details(now: Date = .now, calendar: Calendar = .current) -> String {
        let when = calendar.isDate(modified, inSameDayAs: now)
            ? modified.formatted(date: .omitted, time: .shortened)
            : modified.formatted(date: .numeric, time: .omitted)
        return "\(when) · \(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))"
    }

    /// The first line after the front matter that isn't a heading and has
    /// some text, without Markdown's marks or HTML tags, or nothing when the
    /// document has no such line (LIBRARY-01.4).
    static func excerpt(of text: String) -> String {
        for line in FrontMatter.hidden(in: text).split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.firstMatch(of: heading) == nil, !trimmed.hasPrefix("```"), !trimmed.hasPrefix("~~~") else { continue }
            let plain = plainText(trimmed)
            if plain.contains(where: { $0.isLetter || $0.isNumber }) {
                return plain
            }
        }
        return ""
    }

    private static let heading = /^#{1,6}(\s|$)/

    private static func plainText(_ line: String) -> String {
        var text = line
        if text.hasPrefix("|") {
            // A table's row: its cells, a space apart.
            text = text.split(separator: "|")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
        }
        text = text
            .replacing(/<[^>]+>/, with: "")
            .replacing(/!?\[([^\]]*)\]\([^)]*\)/) { String($0.output.1) }
            .replacing(/!?\[([^\]]*)\]\[[^\]]*\]/) { String($0.output.1) }
            .replacing(/^(>\s?)+/, with: "")
            .replacing(/^([-*+]|\d+[.)])\s+(\[[ xX]\]\s+)?/, with: "")
            .replacing(/\*+|~~|`+/, with: "")
            // Underscores that mark emphasis, not the ones inside a name.
            .replacing(/(^|\s)_+/) { String($0.output.1) }
            .replacing(/_+($|[\s.,;:!?)])/) { String($0.output.1) }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

/// The documents in Lauda's own folder, the one the Files app shows as
/// "Lauda", newest first (LIBRARY-01.2). Files opened from elsewhere stay
/// out of it (LIBRARY-04.3).
@MainActor @Observable
final class Library {
    let folder: URL
    private(set) var entries: [DocumentEntry] = []

    init(folder: URL = .documentsDirectory) {
        self.folder = folder
    }

    /// Reads the folder again, without going into subfolders.
    func reload() {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        entries = urls.compactMap(DocumentEntry.init(url:)).sorted { $0.modified > $1.modified }
    }

    func contains(_ url: URL) -> Bool {
        entries.contains { $0.url.standardizedFileURL == url.standardizedFileURL }
    }

    /// An empty Markdown file with the first free "Untitled" name
    /// (LIBRARY-04.1).
    func createDocument() throws -> URL {
        reload()
        let base = String(localized: "Untitled", comment: "The name of a new document, before the writer gives it one.")
        let name = Self.freeName(base, taken: Set(entries.map(\.name)))
        let url = folder.appending(path: name).appendingPathExtension("md")
        try Data().write(to: url, options: .withoutOverwriting)
        reload()
        return url
    }

    /// `base` ("Untitled", "notes copy"), or the first "<base> <n>" from 2
    /// up that no document in the list has.
    static func freeName(_ base: String, taken: Set<String>) -> String {
        guard taken.contains(base) else { return base }
        var number = 2
        while taken.contains("\(base) \(number)") {
            number += 1
        }
        return "\(base) \(number)"
    }
}
