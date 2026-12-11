import Foundation
import Testing
@testable import LaudaCore

/// Where the highlighting's marks are, before any app gives them a look. The
/// order is part of the rule: a later mark is laid over an earlier one.
struct MarkdownSyntaxTests {
    private func marks(in text: String) -> [(mark: MarkdownSyntax.Mark, text: String)] {
        let source = text as NSString
        var found: [(mark: MarkdownSyntax.Mark, text: String)] = []
        MarkdownSyntax.enumerateMarks(in: source, range: NSRange(location: 0, length: source.length)) { mark, range in
            found.append((mark, source.substring(with: range)))
        }
        return found
    }

    @Test func aHeadingComesAfterTheEmphasisInsideItAndInlineCodeComesLast() {
        let found = marks(in: "# A *note* on `code`\n")
        #expect(found.map(\.mark) == [.italic, .heading, .inlineCode])
    }

    @Test func aLinkReportsItsTextAndItsDestination() {
        let found = marks(in: "[Lauda](https://example.com)")
        #expect(found.map(\.mark) == [.linkText, .linkDestination])
        #expect(found.map(\.text) == ["Lauda", "https://example.com"])
    }

    @Test func aFencedBlockComesAfterEveryMarkInsideIt() {
        let found = marks(in: "```\n**not bold**\n```\n")
        #expect(found.map(\.mark) == [.bold, .codeBlock])
        #expect(found.last?.text == "```\n**not bold**\n```\n")
    }

    @Test func aFencedBlockIsReportedOnlyWhereItMeetsTheRange() {
        let source = "```\none\ntwo\n```\n" as NSString
        var blocks: [NSRange] = []
        MarkdownSyntax.enumerateMarks(in: source, range: NSRange(location: 4, length: 4)) { mark, range in
            if mark == .codeBlock { blocks.append(range) }
        }
        #expect(blocks == [NSRange(location: 4, length: 4)])
    }

    // MARK: - Where code is

    @Test(arguments: [
        ("inside a fenced block", "```\narrow -> here\n```\n", 10, true),
        ("after an opening backtick", "an `inline -> span`", 11, true),
        ("after a closed span", "an `inline` -> plain", 13, false),
        ("plain prose", "an arrow -> here", 9, false),
    ])
    func codeIsWhereTheMarkersSayItIs(_ what: String, text: String, location: Int, expected: Bool) {
        #expect(MarkdownSyntax.isInsideCode(at: location, in: text as NSString) == expected, "\(what)")
    }
}
