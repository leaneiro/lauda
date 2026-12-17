import Foundation
import Testing
import LaudaCore
@testable import LaudaPhone

/// The line keys over the keyboard, with the examples of IPHONE-08.4 to
/// IPHONE-08.6 on plain strings.
struct MarkdownKeysTests {
    private let fieldNotes = "# Field notes\n\nA short document with **bold** text.\n\n- the first item\n- the second\n## A second section\n\nThe end."

    private func apply(_ kind: MarkdownKeys.LineKind, to text: String, selecting selected: String? = nil, caretAfter caret: String? = nil) -> (String, NSRange) {
        let ns = text as NSString
        let selection: NSRange
        if let selected {
            selection = ns.range(of: selected)
        } else if let caret {
            selection = NSRange(location: NSMaxRange(ns.range(of: caret)), length: 0)
        } else {
            selection = NSRange(location: 0, length: 0)
        }
        let edit = MarkdownKeys.toggle(kind, in: ns, selection: selection)
        let result = ns.replacingCharacters(in: edit.range, with: edit.replacement)
        return (result, edit.selection)
    }

    @Test func quoteGoesOnEveryLineAndComesOffWhenAllHaveIt() {
        let (quoted, selection) = apply(.quote, to: fieldNotes, selecting: "- the first item\n- the second")
        #expect(quoted.contains("> - the first item\n> - the second\n## A second"))
        #expect((quoted as NSString).substring(with: selection) == "- the first item\n> - the second")
        let (back, _) = apply(.quote, to: quoted, selecting: "> - the first item\n> - the second")
        #expect(back == fieldNotes)
    }

    @Test func quoteGoesOnlyWhereItIsMissingAndSkipsBlankLines() {
        let text = "> one\ntwo\n\nthree"
        let (result, _) = apply(.quote, to: text, selecting: text)
        #expect(result == "> one\n> two\n\n> three")
    }

    @Test func headingTogglesBetweenNoneAndOneHash() {
        #expect(apply(.heading, to: "The end.", caretAfter: "The end.").0 == "# The end.")
        #expect(apply(.heading, to: "## A second section", caretAfter: "second").0 == "A second section")
    }

    @Test(arguments: [
        ("The end.", MarkdownKeys.LineKind.bulletedList, "- The end."),
        ("- the second", .bulletedList, "the second"),
        ("- the second", .taskList, "- [ ] the second"),
        ("- [x] done", .bulletedList, "- done"),
        ("- [x] done", .taskList, "done"),
        ("  - nested", .bulletedList, "nested"),
        ("  1. first", .bulletedList, "  - first"),
        ("> The end.", .quote, "The end."),
    ])
    func listKeysSwapOrTakeOffTheMarker(line: String, kind: MarkdownKeys.LineKind, expected: String) {
        #expect(apply(kind, to: line, caretAfter: line).0 == expected)
    }

    @Test func aBulletOnAnEmptyLineLeavesTheCaretAfterIt() {
        let (result, selection) = apply(.bulletedList, to: "one\n\ntwo", caretAfter: "one\n")
        #expect(result == "one\n- \ntwo")
        #expect(selection == NSRange(location: 6, length: 0))
    }

    @Test func theCaretStaysOnTheSameText() {
        let (result, selection) = apply(.heading, to: "The end.", caretAfter: "The")
        #expect(result == "# The end.")
        #expect(selection == NSRange(location: 5, length: 0))
    }
}
