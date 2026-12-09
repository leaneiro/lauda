import Foundation
import Testing
@testable import Lauda
@testable import LaudaCore

/// How a file's bytes become text and go back (features/F03, ENCODING-01):
/// what Lauda reads with certainty, and writes back as it came, and what it
/// only shows. The files are the corpus's (Tests/corpus/files).
struct TextEncodingTests {
    private static func corpus(_ name: String) throws -> Data {
        try Data(contentsOf: Corpus.files.appendingPathComponent(name))
    }

    // MARK: - Read with certainty

    @Test("ENCODING-01.1 UTF-8 without a byte order mark is read with certainty") func utf8() {
        #expect(TextEncoding.decode(Data("# Notas da reunião".utf8)) == DecodedText(text: "# Notas da reunião", encoding: .utf8))
    }

    @Test("ENCODING-01.1 UTF-8 with a byte order mark is read with certainty, with nothing before the heading") func utf8WithAByteOrderMark() throws {
        let decoded = TextEncoding.decode(try Self.corpus("utf8-bom.md"))

        #expect(decoded.encoding == .utf8WithByteOrderMark)
        #expect(decoded.text.hasPrefix("# Caderno de campo\n"))
    }

    @Test("ENCODING-01.1 UTF-16 little endian with a byte order mark is read with certainty") func utf16LittleEndian() throws {
        let decoded = TextEncoding.decode(try Self.corpus("utf16le-bom.md"))

        #expect(decoded.encoding == .utf16LittleEndian)
        #expect(decoded.text.hasPrefix("# Relatório\n"))
        #expect(decoded.text.contains("Acentuação: ação, coração, órgão."))
    }

    @Test("ENCODING-01.1 UTF-16 big endian with a byte order mark is read with certainty") func utf16BigEndian() throws {
        let decoded = TextEncoding.decode(try Self.corpus("utf-16be-bom.md"))

        #expect(decoded.encoding == .utf16BigEndian)
        #expect(decoded.text.hasPrefix("# Notas da reunião\n\nPróximos passos: revisão às 14h, café depois.\n"))
    }

    @Test("ENCODING-01.1 an empty file is read with certainty, as UTF-8") func anEmptyFile() {
        #expect(TextEncoding.decode(Data()) == DecodedText(text: "", encoding: .utf8))
    }

    // MARK: - Written back as it came

    @Test(
        "ENCODING-01.2 a file read with certainty goes back to the very bytes it came from",
        arguments: ["utf8-bom.md", "utf16le-bom.md", "utf-16be-bom.md", "empty.md", "crlf-windows.md", "welcome-ja.md"]
    )
    func writesBackTheBytesItRead(_ name: String) throws {
        let data = try Self.corpus(name)
        let decoded = TextEncoding.decode(data)

        #expect(try #require(decoded.encoding).encode(decoded.text) == data)
    }

    @Test(
        "ENCODING-01.2 an edit is written in the encoding the file came in, behind the same byte order mark",
        arguments: [
            ("utf16le-bom.md", [0xFF, 0xFE] as [UInt8]),
            ("utf-16be-bom.md", [0xFE, 0xFF]),
            ("utf8-bom.md", [0xEF, 0xBB, 0xBF]),
        ]
    )
    func anEditIsWrittenInTheEncodingItCameIn(_ name: String, mark: [UInt8]) throws {
        let decoded = TextEncoding.decode(try Self.corpus(name))
        let edited = decoded.text.replacingOccurrences(of: "\n", with: " x\n", options: [], range: decoded.text.range(of: "\n"))

        let written = try #require(decoded.encoding).encode(edited)

        #expect(Array(written.prefix(mark.count)) == mark)
        #expect(TextEncoding.decode(written) == DecodedText(text: edited, encoding: decoded.encoding))
    }

    @Test("ENCODING-01.2 UTF-8 without a mark is written without one") func utf8IsWrittenWithoutAMark() {
        #expect(TextEncoding.utf8.encode("oi") == Data("oi".utf8))
    }

    // MARK: - Not read with certainty

    @Test(
        "ENCODING-01.3 Windows-1252, UTF-8 with a bad byte and Latin-1 are not read with certainty",
        arguments: ["windows-1252.md", "utf-8-bad-byte.md", "latin1.md"]
    )
    func filesNotReadWithCertainty(_ name: String) throws {
        #expect(TextEncoding.decode(try Self.corpus(name)).encoding == nil)
    }

    @Test("ENCODING-01.3 zero bytes without a byte order mark are not read with certainty: UTF-16 without one, a binary") func zeroBytesWithoutAMark() {
        // "# Oi" in UTF-16 little endian, without its mark.
        #expect(TextEncoding.decode(Data([0x23, 0x00, 0x20, 0x00, 0x4F, 0x00, 0x69, 0x00])).encoding == nil)
        // The start of a PNG.
        #expect(TextEncoding.decode(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D])).encoding == nil)
        // Valid UTF-8 all the same.
        #expect(TextEncoding.decode(Data("a\u{0}b".utf8)).encoding == nil)
    }

    @Test("ENCODING-01.3 UTF-32 is not read with certainty, with or without a mark, and FF FE 00 00 is UTF-32, not UTF-16") func utf32() {
        // "#ã" in UTF-32 little endian and big endian, behind each one's mark.
        let littleEndian = Data([0xFF, 0xFE, 0x00, 0x00, 0x23, 0x00, 0x00, 0x00, 0xE3, 0x00, 0x00, 0x00])
        let bigEndian = Data([0x00, 0x00, 0xFE, 0xFF, 0x00, 0x00, 0x00, 0x23, 0x00, 0x00, 0x00, 0xE3])

        #expect(TextEncoding.decode(littleEndian) == DecodedText(text: "#ã", encoding: nil))
        #expect(TextEncoding.decode(bigEndian) == DecodedText(text: "#ã", encoding: nil))
        #expect(TextEncoding.decode(Data([0x23, 0x00, 0x00, 0x00, 0xE3, 0x00, 0x00, 0x00])).encoding == nil)
    }

    @Test("ENCODING-01.3 a file whose mark promises more than its bytes keep is not read with certainty") func marksTheBytesDontKeep() {
        // An odd byte after UTF-16, half of a surrogate pair, a byte UTF-8 never has.
        let broken = [
            Data([0xFF, 0xFE, 0x23, 0x00, 0x41]),
            Data([0xFE, 0xFF, 0xD8, 0x00, 0x00, 0x23]),
            Data([0xEF, 0xBB, 0xBF, 0x23, 0xFF]),
        ]
        for data in broken {
            #expect(TextEncoding.decode(data).encoding == nil, "\(Array(data))")
        }
    }

    // MARK: - What a file not read with certainty shows

    @Test("ENCODING-01.8 Windows-1252 shows its accents, curly quotes, dashes, ellipsis and euro sign") func windows1252() throws {
        let text = TextEncoding.decode(try Self.corpus("windows-1252.md")).text

        #expect(text == "# Orçamento\n\nO cliente disse “aprovado” – valor de € 1.200,00…\n\n## Próximos passos\n\n- Revisar o contrato — até sexta\n")
    }

    @Test("ENCODING-01.8 Latin-1 reads as Windows-1252, which has the same accents") func latin1() throws {
        let text = TextEncoding.decode(try Self.corpus("latin1.md")).text

        #expect(text == "# Lista de compras\n\n- Feijão\n- Maçã\n- Açúcar\n\nObservação: comprar na feira de sábado.\n")
    }

    /// Five bytes Windows-1252 leaves without a character: they stay the
    /// control characters Latin-1 has there, as browsers read them.
    @Test("ENCODING-01.8 the bytes Windows-1252 has no character for stay control characters") func windows1252Gaps() {
        #expect(TextEncoding.decode(Data([0x41, 0x81, 0x8D, 0x8F, 0x90, 0x9D, 0x80])).text == "A\u{81}\u{8D}\u{8F}\u{90}\u{9D}€")
    }

    @Test("ENCODING-01.9 UTF-8 with a bad byte keeps its accents, and only that byte shows as U+FFFD") func utf8WithABadByte() throws {
        let text = TextEncoding.decode(try Self.corpus("utf-8-bad-byte.md")).text

        #expect(text.hasPrefix("# Notas da reunião\n\nPróximos passos: revisão às 14h, café\u{FFFD} depois.\n"))
        #expect(text.filter { $0 == "\u{FFFD}" }.count == 1)
    }

    /// Not UTF-8 in a single place: no character in it takes more than one
    /// byte, which a Latin-1 or Windows-1252 file is.
    @Test("ENCODING-01.8 bytes that are UTF-8 nowhere read as Windows-1252, not as UTF-8 with U+FFFD") func noUTF8AnywhereReadsAsWindows1252() {
        #expect(TextEncoding.decode(Data([0x63, 0x61, 0x66, 0xE9, 0x20, 0x93, 0x6F, 0x6B, 0x94])).text == "café “ok”")
    }

    @Test("ENCODING-01.3 a zero byte, which is no text, shows as U+FFFD") func aZeroByteShowsAsAReplacementCharacter() {
        #expect(TextEncoding.decode(Data([0x23, 0x00, 0xE3, 0x00])).text == "#\u{FFFD}ã\u{FFFD}")
    }

    @Test("ENCODING-01.3 a mark that promises more than its bytes keep shows the text in that encoding, with U+FFFD where it breaks") func aBrokenMarkShowsTheTextItPromises() {
        #expect(TextEncoding.decode(Data([0xFF, 0xFE, 0x23, 0x00, 0xE3, 0x00, 0x41])).text == "#ã\u{FFFD}")
        #expect(TextEncoding.decode(Data([0xEF, 0xBB, 0xBF, 0x63, 0x61, 0x66, 0xC3, 0xA9, 0xFF])).text == "café\u{FFFD}")
    }

    // MARK: - A copy of what is shown

    /// What Duplicate copies of a file not read with certainty: the text
    /// as shown, in UTF-8 without a mark, which reads back with certainty
    /// and the same, zero bytes and broken ones included.
    @Test(
        "ENCODING-01.10 the text shown of a file not read with certainty, written in UTF-8, reads back with certainty",
        arguments: [
            Data([0x23, 0x00, 0x20, 0x00, 0xE3, 0x00]),
            Data([0xFF, 0xFE, 0x00, 0x00, 0x23, 0x00, 0x00, 0x00]),
            Data([0x63, 0x61, 0x66, 0xC3, 0xA9, 0xFF]),
            Data([0x63, 0x61, 0x66, 0xE9, 0x93]),
        ]
    )
    func whatIsShownCopiesWithCertainty(_ data: Data) {
        let shown = TextEncoding.decode(data)

        #expect(shown.encoding == nil)
        #expect(TextEncoding.decode(TextEncoding.utf8.encode(shown.text)) == DecodedText(text: shown.text, encoding: .utf8))
    }

    @Test(
        "ENCODING-01.10 the corpus's files not read with certainty copy with certainty",
        arguments: ["windows-1252.md", "utf-8-bad-byte.md", "latin1.md"]
    )
    func corpusFilesCopyWithCertainty(_ name: String) throws {
        let shown = TextEncoding.decode(try Self.corpus(name))

        #expect(TextEncoding.decode(TextEncoding.utf8.encode(shown.text)) == DecodedText(text: shown.text, encoding: .utf8))
    }
}
