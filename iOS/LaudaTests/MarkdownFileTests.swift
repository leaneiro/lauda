import Foundation
import Testing
@testable import LaudaPhone

/// The file goes back the way it came, and a file Lauda isn't sure of is
/// never written over (ENCODING-01.3), as on the Mac.
struct MarkdownFileTests {
    @Test func aNewDocumentIsWrittenAsUTF8() throws {
        let file = MarkdownFile(text: "# Notas de campo\n\nAção")
        #expect(try file.data() == Data("# Notas de campo\n\nAção".utf8))
    }

    @Test func aUTF16FileGoesBackInUTF16() throws {
        let original = Data([0xFF, 0xFE]) + "# Título\n".data(using: .utf16LittleEndian)!
        var file = MarkdownFile(data: original)
        #expect(file.text == "# Título\n")
        file.text += "Mais uma linha\n"
        let written = try file.data()
        #expect(written.starts(with: [0xFF, 0xFE]))
        #expect(MarkdownFile(data: written).text == "# Título\nMais uma linha\n")
    }

    @Test func aFileLaudaIsNotSureOfIsNeverWrittenOver() {
        let file = MarkdownFile(data: Data([0x61, 0x00, 0x62]))
        #expect(!file.canWrite)
        #expect(throws: CocoaError.self) { try file.data() }
    }
}
