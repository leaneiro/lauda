import Foundation
import UniformTypeIdentifiers
import LaudaCore

extension UTType {
    /// Declared in Info.plist, as on the Mac, with the same extensions.
    static let markdownText = UTType(importedAs: "net.daringfireball.markdown", conformingTo: .plainText)
}

/// A Markdown file's text. It goes back to the file in the encoding it was
/// read in, and a file Lauda isn't sure of is never written over
/// (ENCODING-01.3), as on the Mac.
struct MarkdownFile {
    /// What Lauda opens: Markdown and plain text, as on the Mac.
    static let readableContentTypes: [UTType] = [.markdownText, .plainText]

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

    func data() throws -> Data {
        guard let encoding else { throw CocoaError(.fileWriteNoPermission) }
        return encoding.encode(text)
    }
}
