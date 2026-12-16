import SwiftUI
import UniformTypeIdentifiers
import LaudaCore

extension UTType {
    /// Declared in Info.plist, as on the Mac, with the same extensions.
    static let markdownText = UTType(importedAs: "net.daringfireball.markdown", conformingTo: .plainText)
}

/// A Markdown file as the Files app hands it over. It goes back to the file
/// in the encoding it was read in, and a file Lauda isn't sure of is never
/// written over (ENCODING-01.3), as on the Mac.
struct MarkdownFile: FileDocument {
    static let readableContentTypes: [UTType] = [.markdownText, .plainText]
    static let writableContentTypes: [UTType] = [.markdownText, .plainText]

    var text: String
    /// Nil when Lauda isn't sure how the file was encoded.
    private let encoding: TextEncoding?

    var canWrite: Bool { encoding != nil }

    init(text: String = "") {
        self.text = text
        encoding = .utf8
    }

    init(data: Data) {
        let decoded = TextEncoding.decode(data)
        text = decoded.text
        encoding = decoded.encoding
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.init(data: data)
    }

    func data() throws -> Data {
        guard let encoding else { throw CocoaError(.fileWriteNoPermission) }
        return encoding.encode(text)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try data())
    }
}
