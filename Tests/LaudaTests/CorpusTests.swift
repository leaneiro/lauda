import AppKit
import Foundation
import Testing
@testable import Lauda

/// The corpus (Tests/corpus): real Markdown under open licenses and the edge
/// cases real files have, each read by everything that reads a document
/// (decoding, word count, outline, the editor's highlighting, and the
/// preview's HTML with the lines its scroll is anchored on) and compared
/// with its golden output. A golden changes
/// only with the behaviour it records, so a difference anywhere else is a
/// regression. With CORPUS_OUT set, every output is also written there,
/// golden or not, to be read before it becomes one.
@MainActor
struct CorpusTests {
    @Test(arguments: Corpus.settledReadings)
    func matchesItsGolden(_ reading: Corpus.Reading) throws {
        try Corpus.expectGolden(for: reading)
    }

    @Test(.disabled("Waiting for a decision: a UTF-16 file with a byte order mark opens as Latin-1, NULs and all"))
    func utf16WithAByteOrderMark() throws {
        try Corpus.expectGoldens(of: "utf16le-bom.md", for: Corpus.Reader.allCases)
    }

    @Test(.disabled("Waiting for a decision: Windows-1252 punctuation opens as Latin-1 control characters"))
    func windows1252() throws {
        try Corpus.expectGoldens(of: "windows-1252.md", for: Corpus.Reader.allCases)
    }

    @Test(.disabled("Waiting for a decision: YAML front matter reads as a heading in the outline and the preview"))
    func frontMatter() throws {
        try Corpus.expectGoldens(of: "homebrew-faq.md", for: [.words, .outline, .html, .anchors])
    }

    @Test(.disabled("A bug to fix first: the outline shows the backticks of inline code in a heading"))
    func outlineTitlesWithInlineCode() throws {
        try Corpus.expectGoldens(of: "headings-edge.md", for: [.outline])
        try Corpus.expectGoldens(of: "homebrew-manpage.md", for: [.outline])
    }

    @Test(.disabled("A bug to fix first: the editor closes a code fence with a shorter one or one of the other character"))
    func editorFencesOfAnotherLength() throws {
        try Corpus.expectGoldens(of: "unclosed-fence.md", for: [.highlighting])
    }

    /// Every file says where it came from and under which license.
    @Test func everyFileHasItsSource() throws {
        let sources = try String(contentsOf: Corpus.folder.appendingPathComponent("FONTES.md"), encoding: .utf8)
        #expect(Corpus.fileNames.count >= 18, "the corpus folder was not found where the test expects it")
        for name in Corpus.fileNames {
            #expect(sources.contains("`\(name)`"), "\(name) is not in FONTES.md")
        }
    }

    /// Past the highlighter's limit the editor shows plain text, which keeps
    /// typing quick, and the rest still reads the whole document.
    @Test func aDocumentPastTheHighlightersLimit() throws {
        let manpage = try String(contentsOf: Corpus.files.appendingPathComponent("homebrew-manpage.md"), encoding: .utf8)
        let twice = manpage + "\n" + manpage
        #expect((twice as NSString).length > Self.highlighterLimit)

        let storage = NSTextStorage(string: twice)
        MarkdownHighlighter().highlight(storage)
        #expect(storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) == nil)
        #expect(WordCount.count(in: twice) == 2 * WordCount.count(in: manpage))
        #expect(Outline.items(in: twice).count == 2 * Outline.items(in: manpage).count)
        #expect(HTMLRenderer.renderWithLines(twice).anchorLines.count == 2 * HTMLRenderer.renderWithLines(manpage).anchorLines.count)
    }

    private static let highlighterLimit = 150_000
}

/// The files of the corpus, what each reader makes of them, and the goldens.
enum Corpus {
    static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("corpus", isDirectory: true)
    static let files = folder.appendingPathComponent("files", isDirectory: true)
    private static let goldens = folder.appendingPathComponent("golden", isDirectory: true)
    private static let outputFolder = ProcessInfo.processInfo.environment["CORPUS_OUT"]
        .map { URL(fileURLWithPath: $0, isDirectory: true) }

    enum Reader: String, CaseIterable, Sendable {
        case decoding
        case words
        case outline
        case highlighting
        case html
        case anchors

        var goldenName: String { self == .html ? "html.html" : "\(rawValue).txt" }
    }

    struct Reading: Sendable, CustomTestStringConvertible {
        let file: String
        let reader: Reader

        var testDescription: String { "\(file) \(reader.rawValue)" }
    }

    /// Readings whose right output waits for a decision or a fix: each has
    /// a disabled test in CorpusTests that says which.
    private static let pending: [String: Set<Reader>] = [
        "utf16le-bom.md": Set(Reader.allCases),
        "windows-1252.md": Set(Reader.allCases),
        "homebrew-faq.md": [.words, .outline, .html, .anchors],
        "headings-edge.md": [.outline],
        "homebrew-manpage.md": [.outline],
        "unclosed-fence.md": [.highlighting],
    ]

    static var fileNames: [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: files.path)) ?? []
        return names.filter { $0.hasSuffix(".md") }.sorted()
    }

    static var settledReadings: [Reading] {
        fileNames.flatMap { file in
            Reader.allCases
                .filter { !(pending[file]?.contains($0) ?? false) }
                .map { Reading(file: file, reader: $0) }
        }
    }

    @MainActor static func expectGoldens(of file: String, for readers: [Reader]) throws {
        for reader in readers {
            try expectGolden(for: Reading(file: file, reader: reader))
        }
    }

    @MainActor static func expectGolden(for reading: Reading) throws {
        let data = try Data(contentsOf: files.appendingPathComponent(reading.file))
        let actual = try output(of: reading.reader, for: data)
        let stem = (reading.file as NSString).deletingPathExtension
        if let outputFolder {
            let folder = outputFolder.appendingPathComponent(stem, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(actual.utf8).write(to: folder.appendingPathComponent(reading.reader.goldenName))
        }
        let goldenURL = goldens.appendingPathComponent(stem).appendingPathComponent(reading.reader.goldenName)
        guard let golden = try? String(contentsOf: goldenURL, encoding: .utf8) else {
            Issue.record("No golden at golden/\(stem)/\(reading.reader.goldenName): read the output (CORPUS_OUT) before keeping it")
            return
        }
        if let difference = firstDifference(golden, actual) {
            Issue.record("\(reading.file), \(reading.reader.rawValue): \(difference)")
        }
    }

    /// Where two outputs part, as a line of each: a whole page of HTML in
    /// the failure says less than the one line that changed.
    private static func firstDifference(_ golden: String, _ actual: String) -> String? {
        guard golden != actual else { return nil }
        let expectedLines = golden.components(separatedBy: "\n")
        let actualLines = actual.components(separatedBy: "\n")
        let shared = min(expectedLines.count, actualLines.count)
        let index = (0..<shared).first { expectedLines[$0] != actualLines[$0] } ?? shared
        let expected = index < expectedLines.count ? expectedLines[index] : "(end)"
        let now = index < actualLines.count ? actualLines[index] : "(end)"
        return "line \(index + 1) was \"\(expected)\" and is now \"\(now)\""
    }

    // MARK: - The readers

    @MainActor static func output(of reader: Reader, for data: Data) throws -> String {
        guard reader != .decoding else { return decoding(data) }
        let text = try MarkdownDocument.decode(data)
        switch reader {
        case .decoding: return decoding(data)
        case .words: return words(text)
        case .outline: return outline(text)
        case .highlighting: return highlighting(text)
        case .html: return HTMLRenderer.renderWithLines(text).html
        case .anchors: return anchors(HTMLRenderer.renderWithLines(text))
        }
    }

    /// The source lines the preview anchors its scroll on, 0-based and in
    /// the order it walks the page, which keeps the two panes together.
    private static func anchors(_ content: RenderedContent) -> String {
        (["source lines: \(content.lineCount)"] + content.anchorLines.map(String.init)).joined(separator: "\n") + "\n"
    }

    /// What the document's text is made of once decoded, which is where a
    /// wrong encoding shows: control characters, replacement characters, or
    /// letters that are not the ones written.
    private static func decoding(_ data: Data) -> String {
        guard let text = try? MarkdownDocument.decode(data) else { return "unreadable\n" }
        let scalars = Array(text.unicodeScalars)
        let byteOrderMark = Unicode.Scalar(0xFEFF as UInt32)
        let replacement = Unicode.Scalar(0xFFFD as UInt32)
        let lineBreaks: Set<Unicode.Scalar> = ["\t", "\n", "\r"]
        let controls = scalars.filter { $0.properties.generalCategory == .control && !lineBreaks.contains($0) }
        var seen: Set<Unicode.Scalar> = []
        let nonASCII = scalars.filter { !$0.isASCII && seen.insert($0).inserted }.prefix(Self.nonASCIIShown)
        return [
            "bytes: \(data.count)",
            "characters: \(text.count)",
            "lines: \(SourceLines.count(in: text))",
            "byte order mark: \(scalars.first == byteOrderMark ? "kept" : "none")",
            "control characters: \(controls.count)",
            "replacement characters: \(scalars.filter { $0 == replacement }.count)",
            "first non-ASCII: \(nonASCII.map(describe).joined(separator: ", "))",
        ].joined(separator: "\n") + "\n"
    }

    private static let nonASCIIShown = 12

    private static func describe(_ scalar: Unicode.Scalar) -> String {
        let code = "U+" + String(scalar.value, radix: 16, uppercase: true).leftPadded(to: 4)
        return scalar.properties.generalCategory == .control ? code : "\(code) \(scalar)"
    }

    private static func words(_ text: String) -> String {
        let count = WordCount.count(in: text)
        return "words: \(count)\nreading time: \(ReadingTime.label(forWordCount: count) ?? "none")\n"
    }

    private static func outline(_ text: String) -> String {
        Outline.items(in: text)
            .map { String(repeating: "  ", count: $0.level - 1) + "h\($0.level) line \($0.line + 1): \($0.title)" }
            .joined(separator: "\n") + "\n"
    }

    /// The styled runs of the editor's text, as the editor styles it with the
    /// default font: where each one starts, its text and its styles.
    @MainActor private static func highlighting(_ text: String) -> String {
        let storage = UnfixedTextStorage(text)
        let highlighter = MarkdownHighlighter()
        highlighter.baseFont = FontOption.nsFont(for: FontOption.systemMono, size: AppSettings.editorFontSize.defaultValue)
        highlighter.highlight(storage)
        let string = storage.string as NSString
        let lineStarts = lineStarts(of: string)
        var runs: [String] = []
        storage.enumerateAttributes(in: NSRange(location: 0, length: storage.length)) { attributes, range, _ in
            let styles = styles(in: attributes)
            guard !styles.isEmpty else { return }
            runs.append("\(position(of: range.location, lineStarts: lineStarts)) \(excerpt(string.substring(with: range))) \(styles.joined(separator: " "))")
        }
        return (["styled runs: \(runs.count)"] + runs).joined(separator: "\n") + "\n"
    }

    private static let colourNames: [(colour: NSColor, name: String)] = [
        (.systemIndigo, "indigo"), (.systemPurple, "purple"), (.secondaryLabelColor, "secondary"),
        (.tertiaryLabelColor, "tertiary"), (.linkColor, "link"),
    ]

    @MainActor private static func styles(in attributes: [NSAttributedString.Key: Any]) -> [String] {
        var styles: [String] = []
        if let font = attributes[.font] as? NSFont {
            let traits = NSFontManager.shared.traits(of: font)
            if traits.contains(.boldFontMask) { styles.append("bold") }
            if traits.contains(.italicFontMask) { styles.append("italic") }
        }
        if let colour = attributes[.foregroundColor] as? NSColor, colour != .labelColor {
            styles.append(colourNames.first { $0.colour == colour }?.name ?? "\(colour)")
        }
        if attributes[.strikethroughStyle] != nil { styles.append("strikethrough") }
        if attributes[.underlineStyle] != nil { styles.append("underline") }
        return styles
    }

    private static func lineStarts(of string: NSString) -> [Int] {
        var starts = [0]
        for index in 0..<string.length where string.character(at: index) == 0x0A {
            starts.append(index + 1)
        }
        return starts
    }

    private static func position(of location: Int, lineStarts: [Int]) -> String {
        let line = (lineStarts.lastIndex { $0 <= location } ?? 0)
        return "\(line + 1):\(location - lineStarts[line] + 1)"
    }

    private static let excerptLength = 40

    private static func excerpt(_ text: String) -> String {
        let shown = text.count > excerptLength ? String(text.prefix(excerptLength)) + "…" : text
        return "\"" + shown.replacingOccurrences(of: "\r", with: "\\r").replacingOccurrences(of: "\n", with: "\\n") + "\""
    }
}

/// Text storage that keeps the fonts it is given. A plain one swaps in the
/// system's fallback fonts for CJK, Arabic and emoji, which have other
/// traits, and the golden would then record the Mac's fonts rather than
/// what the highlighter asked for.
private final class UnfixedTextStorage: NSTextStorage {
    private let backing = NSMutableAttributedString()

    init(_ text: String) {
        super.init()
        replaceCharacters(in: NSRange(location: 0, length: 0), with: text)
    }

    required init?(coder: NSCoder) {
        nil
    }

    required init?(pasteboardPropertyList propertyList: Any, ofType type: NSPasteboard.PasteboardType) {
        nil
    }

    override var string: String { backing.string }

    override func attributes(at location: Int, effectiveRange range: NSRangePointer?) -> [NSAttributedString.Key: Any] {
        backing.attributes(at: location, effectiveRange: range)
    }

    override func replaceCharacters(in range: NSRange, with string: String) {
        backing.replaceCharacters(in: range, with: string)
        edited(.editedCharacters, range: range, changeInLength: (string as NSString).length - range.length)
    }

    override func setAttributes(_ attributes: [NSAttributedString.Key: Any]?, range: NSRange) {
        backing.setAttributes(attributes, range: range)
        edited(.editedAttributes, range: range, changeInLength: 0)
    }

    override func fixAttributes(in range: NSRange) {}
}

private extension String {
    func leftPadded(to length: Int) -> String {
        String(repeating: "0", count: max(0, length - count)) + self
    }
}
