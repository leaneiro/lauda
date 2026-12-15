import AppKit
import Testing
@testable import Lauda
@testable import LaudaCore

/// A document and the encoding of its file (features/F03, ENCODING-01),
/// without a window: whether it takes edits, and what it writes. What a
/// save does to the file, and the window around it, are in
/// EncodingEndToEndTests.
@MainActor
struct EncodingDocumentTests {
    private let markdownType = "net.daringfireball.markdown"

    private func document(reading data: Data) throws -> MarkdownDocument {
        let document = MarkdownDocument()
        try document.read(from: data, ofType: markdownType)
        return document
    }

    private func corpus(_ name: String) throws -> Data {
        try Data(contentsOf: Corpus.files.appendingPathComponent(name))
    }

    @Test("ENCODING-01.1 a file read with certainty takes edits", arguments: ["utf16le-bom.md", "utf-16be-bom.md", "utf8-bom.md", "empty.md"])
    func aFileReadWithCertaintyTakesEdits(_ name: String) throws {
        let document = try document(reading: try corpus(name))

        document.edit(document.text + "x")

        #expect(document.lock == nil)
        #expect(document.text.hasSuffix("x"))
        #expect(document.isDocumentEdited)
    }

    @Test("ENCODING-01.2 a document writes its text in the encoding its file came in") func writesInTheEncodingItCameIn() throws {
        let document = try document(reading: try corpus("utf-16be-bom.md"))
        document.edit(document.text + "x")

        let data = try document.data(ofType: markdownType)

        #expect(Array(data.prefix(2)) == [0xFE, 0xFF])
        #expect(TextEncoding.decode(data) == DecodedText(text: document.text, encoding: .utf16BigEndian))
    }

    @Test("ENCODING-01.2 an empty file is written as UTF-8 without a mark") func anEmptyFileIsWrittenAsUTF8() throws {
        let document = try document(reading: Data())
        document.edit("oi")

        #expect(try document.data(ofType: markdownType) == Data("oi".utf8))
    }

    @Test("ENCODING-01.3 ENCODING-01.6 a file not read with certainty is locked and takes no edit", arguments: ["windows-1252.md", "utf-8-bad-byte.md", "latin1.md"])
    func aFileNotReadWithCertaintyTakesNoEdit(_ name: String) throws {
        let document = try document(reading: try corpus(name))
        let shown = document.text

        document.edit("x")

        #expect(document.lock == .unsureOfEncoding)
        #expect(document.text == shown)
        #expect(!document.isDocumentEdited)
    }

    /// Not the Rule's, which keeps all but editing (ENCODING-01.7): a choice
    /// that waits for a decision, made as in the Trash, where the find bar
    /// would open under the notice.
    @Test("a file not read with certainty keeps Find out of reach, as a file in the Trash does") func findIsOutOfReach() throws {
        let document = try document(reading: try corpus("windows-1252.md"))

        #expect(document.findSessionInReach == nil)
    }

    /// What Duplicate writes and the copy reads back: the text as shown, in
    /// UTF-8 without a mark, which opens editable.
    @Test("ENCODING-01.10 a copy of a file not read with certainty is the text as shown, in UTF-8, and takes edits", arguments: ["windows-1252.md", "utf-8-bad-byte.md"])
    func aCopyIsTheTextAsShownAndTakesEdits(_ name: String) throws {
        let original = try document(reading: try corpus(name))

        let written = try original.data(ofType: markdownType)
        let copy = try document(reading: written)
        copy.edit(copy.text + "x")

        #expect(written == Data(original.text.utf8))
        #expect(copy.lock == nil)
        #expect(copy.text == original.text + "x")
    }

    @Test("a file read again in an encoding read with certainty takes edits again") func readAgainWithCertaintyTakesEditsAgain() throws {
        let document = try document(reading: try corpus("windows-1252.md"))

        try document.read(from: Data("# Orçamento".utf8), ofType: markdownType)
        document.edit("x")

        #expect(document.lock == nil)
        #expect(document.text == "x")
    }

    @Test("a file read again in an encoding not read with certainty is locked") func readAgainWithoutCertaintyIsLocked() throws {
        let document = try document(reading: Data("# Orçamento".utf8))

        try document.read(from: try corpus("windows-1252.md"), ofType: markdownType)

        #expect(document.lock == .unsureOfEncoding)
        #expect(document.text.hasPrefix("# Orçamento\n"))
    }

    @Test("a new document is written in UTF-8 without a mark") func aNewDocumentIsWrittenInUTF8() throws {
        let document = MarkdownDocument()
        document.edit("Café")

        #expect(document.lock == nil)
        #expect(try document.data(ofType: markdownType) == Data("Café".utf8))
    }
}
