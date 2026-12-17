import AppKit
import Foundation
import Testing
@testable import Lauda
@testable import LaudaCore

struct FrontMatterTests {
    private static let faqTitle = "FAQ (Frequently Asked Questions)"
    private static let blockLines = 3

    private func faq() throws -> String {
        try String(contentsOf: Corpus.files.appendingPathComponent("homebrew-faq.md"), encoding: .utf8)
    }

    private func afterTheBlock(_ text: String) -> String {
        text.components(separatedBy: "\n").dropFirst(Self.blockLines).joined(separator: "\n")
    }

    private func page(_ markdown: String) -> String {
        DocumentExporter.standaloneHTML(
            markdown: markdown,
            title: "Doc",
            style: PreviewStyle(fontName: FontOption.systemSerif, fontSize: 19, lineHeight: 1.5, strictLineBreaks: false)
        )
    }

    private func beforeTheTitle(in html: String) throws -> Substring {
        let title = try #require(html.range(of: Self.faqTitle), "got: \(html.prefix(300))")
        return html[..<title.lowerBound]
    }

    @Test("FRONTMATTER-01.1 homebrew-faq.md shows and exports from its title on, without the block or a rule")
    func theFAQShowsAndExportsFromItsTitle() throws {
        let text = try faq()
        let body = afterTheBlock(text)

        let preview = HTMLRenderer.renderWithLines(text).html
        let printed = HTMLRenderer.renderForPrint(text)
        let exported = page(text)

        #expect(preview == HTMLRenderer.renderWithLines(body).html)
        #expect(printed == HTMLRenderer.renderForPrint(body))
        #expect(exported == page(body))
        for html in [preview, printed] {
            let opening = try beforeTheTitle(in: html)
            #expect(!opening.contains("<hr"), "got: \(opening)")
            #expect(!opening.contains("<h2"), "got: \(opening)")
        }
        for html in [preview, printed, exported] {
            #expect(!html.contains("last_review_date"))
            #expect(!html.contains("2026-09-13"))
        }
    }

    @Test("FRONTMATTER-01.1 a block of keys and a list shows and exports only the paragraph Hello world")
    func onlyTheParagraphAfterTheBlock() {
        let text = "---\ntitle: Notes\ntags:\n  - draft\n---\nHello world"

        let preview = HTMLRenderer.renderWithLines(text).html
        let printed = HTMLRenderer.renderForPrint(text)
        let exported = page(text)

        #expect(preview == HTMLRenderer.renderWithLines("Hello world").html, "got: \(preview)")
        #expect(printed == HTMLRenderer.renderForPrint("Hello world"), "got: \(printed)")
        #expect(exported == page("Hello world"))
    }

    @Test("FRONTMATTER-01.2 a block that opens on the first line and closes on the first --- or ... after it is left out of the preview", arguments: [
        ("---\ntitle: Notes\n...\nHello", "Hello"),
        ("---\r\ntitle: Notes\r\n---\r\nHello", "Hello"),
        ("---\nnão é YAML: [\n---\nHello", "Hello"),
        ("---\ntitle: Notes\nHello\n\n---\n\nText", "Text"),
        ("--- \t\ntitle: Notes\n...\t \nHello", "Hello"),
    ])
    func theBlockIsLeftOutOfThePreview(text: String, shown: String) {
        let preview = HTMLRenderer.renderWithLines(text).html

        #expect(preview == HTMLRenderer.renderWithLines(shown).html, "got: \(preview)")
    }

    @Test("FRONTMATTER-01.2 an empty block leaves only the title, in the preview and in the outline")
    func anEmptyBlockLeavesOnlyTheTitle() {
        let text = "---\n---\n# Title"

        let preview = HTMLRenderer.renderWithLines(text).html

        #expect(preview == HTMLRenderer.renderWithLines("# Title").html, "got: \(preview)")
        #expect(Outline.items(in: text).map(\.title) == ["Title"])
    }

    @Test("FRONTMATTER-01.3 a start that is not front matter reads everywhere as the same text does after a blank line, where no block can open", arguments: [
        "---\ntitle: Notes\nHello",
        "---\n\nIntro\n\n---\n\nText",
        "# Title\n\n---\nkey: value\n---",
        "----\ntitle: Notes\n---\nHello",
        " ---\ntitle: Notes\n---\nHello",
        "+++\ntitle = \"Notes\"\n+++\nHello",
    ])
    func aStartThatIsNotFrontMatterReadsAsBefore(text: String) {
        let lower = "\n" + text

        let content = HTMLRenderer.renderWithLines(text)
        let reference = HTMLRenderer.renderWithLines(lower)

        #expect(content.html == reference.html)
        #expect(content.anchorLines == reference.anchorLines.map { $0 - 1 })
        #expect(content.lineCount == reference.lineCount - 1)
        #expect(HTMLRenderer.renderForPrint(text) == HTMLRenderer.renderForPrint(lower))
        #expect(page(text) == page(lower))
        #expect(Outline.items(in: text).map(\.title) == Outline.items(in: lower).map(\.title))
        #expect(Outline.items(in: text).map(\.line) == Outline.items(in: lower).map { $0.line - 1 })
        #expect(WordCount.count(in: text) == WordCount.count(in: lower))
    }

    @Test("FRONTMATTER-01.3 a block that never closes shows a rule and the paragraph, and its words count")
    func aBlockThatNeverClosesShowsARuleAndTheParagraph() {
        let text = "---\ntitle: Notes\nHello"

        let html = HTMLRenderer.renderWithLines(text).html

        #expect(html.contains("<hr"), "got: \(html)")
        #expect(html.contains("title: Notes"), "got: \(html)")
        #expect(html.contains("Hello"), "got: \(html)")
        #expect(WordCount.count(in: text) == 3)
    }

    @Test("FRONTMATTER-01.3 a blank line after the first --- shows a rule, Intro, a rule and Text")
    func aBlankLineAfterTheOpeningShowsRulesAndParagraphs() {
        let content = HTMLRenderer.renderWithLines("---\n\nIntro\n\n---\n\nText")

        #expect(content.html.components(separatedBy: "<hr").count == 3, "got: \(content.html)")
        #expect(content.html.contains("Intro"), "got: \(content.html)")
        #expect(content.html.contains("Text"), "got: \(content.html)")
        #expect(content.anchorLines == [0, 2, 4, 6])
    }

    @Test("FRONTMATTER-01.3 --- lines below the first line stay a rule and a heading")
    func dashesBelowTheFirstLineStayARuleAndAHeading() {
        let text = "# Title\n\n---\nkey: value\n---"

        let html = HTMLRenderer.renderWithLines(text).html

        #expect(html.contains("<hr"), "got: \(html)")
        #expect(Outline.items(in: text).map(\.title) == ["Title", "key: value"])
    }

    @Test("FRONTMATTER-01.3 four dashes or a space before them open no block", arguments: ["----", " ---"])
    func fourDashesOrASpaceBeforeThemOpenNoBlock(opening: String) {
        let text = opening + "\ntitle: Notes\n---\nHello"

        let html = HTMLRenderer.renderWithLines(text).html

        #expect(html.contains("<hr"), "got: \(html)")
        #expect(html.contains("Hello"), "got: \(html)")
        #expect(Outline.items(in: text).map(\.title) == ["title: Notes"])
    }

    @Test("FRONTMATTER-01.3 TOML between +++ lines is read as text")
    func tomlIsReadAsText() {
        let text = "+++\ntitle = \"Notes\"\n+++\nHello"

        let html = HTMLRenderer.renderWithLines(text).html

        #expect(html.contains("+++"), "got: \(html)")
        #expect(html.contains("title ="), "got: \(html)")
        #expect(html.contains("Hello"), "got: \(html)")
        #expect(Outline.items(in: text).isEmpty)
    }

    @Test("FRONTMATTER-01.4 the outline of homebrew-faq.md starts at its title, and each heading takes the editor to its line in the file")
    func theOutlineStartsAtTheTitle() throws {
        let text = try faq()

        let items = Outline.items(in: text)
        let below = Outline.items(in: afterTheBlock(text))

        #expect(items.first?.title == Self.faqTitle)
        #expect(items.first?.line == 4)
        #expect(!items.contains(where: { $0.title.contains("last_review_date") }))
        #expect(items.map(\.title) == below.map(\.title))
        #expect(items.map(\.level) == below.map(\.level))
        #expect(items.map(\.line) == below.map { $0.line + Self.blockLines })
    }

    @Test("FRONTMATTER-01.5 the words and the reading time of homebrew-faq.md leave the block out")
    func theFAQsWordsLeaveTheBlockOut() throws {
        let text = try faq()

        let words = WordCount.count(in: text)
        let below = WordCount.count(in: afterTheBlock(text))

        #expect(words == below)
        #expect(ReadingTime.label(forWordCount: words) == ReadingTime.label(forWordCount: below))
    }

    @Test("FRONTMATTER-01.5 a block of keys and a list before Hello world leaves 2 words")
    func aBlockBeforeHelloWorldLeavesTwoWords() {
        #expect(WordCount.count(in: "---\ntitle: Notes\ntags:\n  - draft\n---\nHello world") == 2)
    }

    @Test("FRONTMATTER-01.7 the lines of the block in homebrew-faq.md sit at the top of the preview, and the rest keeps its lines")
    func theBlockSitsAtTheTopOfThePreview() throws {
        let text = try faq()

        let content = HTMLRenderer.renderWithLines(text)
        let below = HTMLRenderer.renderWithLines(afterTheBlock(text))

        #expect(content.anchorLines.first == 4)
        #expect(content.anchorLines == below.anchorLines.map { $0 + Self.blockLines })
        #expect(content.lineCount == text.components(separatedBy: "\n").count)
    }
}

@MainActor
struct FrontMatterDocumentTests {
    private let markdownType = "net.daringfireball.markdown"
    private let block = "---\nlast_review_date: \"2026-09-13\"\n---\n"
    private let title = "# FAQ (Frequently Asked Questions)"

    private func faqBytes() throws -> Data {
        try Data(contentsOf: Corpus.files.appendingPathComponent("homebrew-faq.md"))
    }

    private func document(reading data: Data) throws -> MarkdownDocument {
        let document = MarkdownDocument()
        try document.read(from: data, ofType: markdownType)
        return document
    }

    @Test("FRONTMATTER-01.6 the editor shows lines 1 to 3 of homebrew-faq.md as the file has them")
    func theEditorShowsTheBlockAsItIs() throws {
        let bytes = try faqBytes()

        let document = try document(reading: bytes)

        #expect(document.text.hasPrefix(block))
        #expect(document.text == String(data: bytes, encoding: .utf8))
    }

    @Test("FRONTMATTER-01.6 the block takes edits as the rest of the text does")
    func theBlockTakesEdits() throws {
        let document = try document(reading: try faqBytes())
        let edited = document.text.replacingOccurrences(of: "2026-09-13", with: "2026-12-15")

        document.edit(edited)

        #expect(document.text == edited)
        #expect(document.text.hasPrefix("---\nlast_review_date: \"2026-12-15\"\n---\n"))
        #expect(document.isDocumentEdited)
        #expect(try document.data(ofType: markdownType) == Data(edited.utf8))
    }

    @Test("FRONTMATTER-01.6 editing the title and saving writes lines 1 to 3 back to the file unchanged")
    func savingWritesTheBlockBackUnchanged() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lauda-front-matter-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let bytes = try faqBytes()
        let original = try #require(String(data: bytes, encoding: .utf8))
        let url = folder.appendingPathComponent("homebrew-faq.md")
        try bytes.write(to: url)
        let document = try document(reading: try Data(contentsOf: url))

        document.edit(document.text.replacingOccurrences(of: title, with: "# FAQ"))
        try document.write(to: url, ofType: markdownType)

        let written = try Data(contentsOf: url)
        #expect(written.prefix(Data(block.utf8).count) == Data(block.utf8))
        #expect(written == Data(original.replacingOccurrences(of: title, with: "# FAQ").utf8))
    }
}
