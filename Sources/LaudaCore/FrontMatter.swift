import Foundation
import Markdown

/// YAML front matter: the metadata block between `---` lines that opens a
/// file for Jekyll, Hugo or Pandoc. It is never part of the published page,
/// so the preview, the export, the outline and the word count read the
/// document without it, while the editor shows and saves it as it is.
enum FrontMatter {
    private static let lineBreaks: Set<Character> = ["\n", "\r\n", "\r"]

    /// The text with the front matter's lines emptied. Their breaks stay, so
    /// every line after the block keeps the number scroll sync and the
    /// outline know it by.
    static func hidden(in text: String) -> String {
        guard let end = end(in: text) else { return text }
        return text[..<end].filter(lineBreaks.contains) + text[end...]
    }

    /// Where the front matter ends, at its closing line's break, or nil when
    /// the text doesn't open with one. The opening `---` must be followed by
    /// a line that isn't blank, as in Pandoc, so a document that starts with
    /// a rule and a paragraph stays as it is. The content isn't read as YAML:
    /// the block runs to the first `---` or `...` line.
    private static func end(in text: String) -> String.Index? {
        let lines = lines(of: text)
        guard let opening = lines.next(), isDelimiter(opening, marks: ["---"]),
              var line = lines.next(), !line.allSatisfy(isSpaceOrTab)
        else { return nil }
        while !isDelimiter(line, marks: ["---", "..."]) {
            guard let next = lines.next() else { return nil }
            line = next
        }
        return line.endIndex
    }

    /// The lines of `text` without their breaks, read only as far as asked:
    /// the front matter is looked for at every render, and most documents
    /// have none.
    private static func lines(of text: String) -> AnyIterator<Substring> {
        var rest: Substring? = text[...]
        return AnyIterator {
            guard let current = rest else { return nil }
            guard let lineBreak = current.firstIndex(where: lineBreaks.contains) else {
                rest = nil
                return current
            }
            rest = current[current.index(after: lineBreak)...]
            return current[..<lineBreak]
        }
    }

    /// A delimiter line: the mark from the first column, then only spaces or
    /// tabs, so `----` and ` ---` are not one.
    private static func isDelimiter(_ line: Substring, marks: [String]) -> Bool {
        marks.contains { line.hasPrefix($0) && line.dropFirst($0.count).allSatisfy(isSpaceOrTab) }
    }

    private static func isSpaceOrTab(_ character: Character) -> Bool {
        character == " " || character == "\t"
    }
}

extension Document {
    /// The document as its page reads it, without the front matter.
    init(parsingWithoutFrontMatter markdown: String) {
        self.init(parsing: FrontMatter.hidden(in: markdown))
    }
}
