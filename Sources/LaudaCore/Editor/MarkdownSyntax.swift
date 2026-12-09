import Foundation

/// The editor's highlighting rules: where the Markdown marks are in the
/// source, found with regular expressions while typing. How each mark looks
/// is up to the app that shows it (`MarkdownHighlighter` on the Mac).
public enum MarkdownSyntax {
    public enum Mark: Sendable {
        case listMarker, blockquote, bold, italic, strikethrough, underline
        case linkText, linkDestination, heading, inlineCode
        /// A fenced code block's part of the range, reported after every
        /// other mark: nothing inside a fence is Markdown, so its style
        /// replaces whatever the marks above laid on it.
        case codeBlock
    }

    private static func regex(_ pattern: String, options: NSRegularExpression.Options = [.anchorsMatchLines]) -> NSRegularExpression {
        // Patterns are static and known-valid; a failure here is a programmer error.
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    /// Each pattern with the mark of each capture group it reports, in the
    /// order the marks are laid on: a later mark goes over an earlier one, so
    /// a heading's style wins over the emphasis inside it.
    private static let rules: [(regex: NSRegularExpression, marks: [(group: Int, mark: Mark)])] = [
        (regex(#"^[ \t]*(?:[-*+]|\d{1,3}[.)])[ \t]"#), [(0, .listMarker)]),
        (regex(#"^[ \t]*>.*$"#), [(0, .blockquote)]),
        (regex(#"(?:\*\*[^*\n]+\*\*|__[^_\n]+__)"#), [(0, .bold)]),
        (regex(#"(?<![\w*])\*(?!\*)[^*\n]+\*(?!\*)|(?<![\w_])_(?!_)[^_\n]+_(?!_)"#), [(0, .italic)]),
        (regex(#"~~[^~\n]+~~"#), [(0, .strikethrough)]),
        // Underline is written as tags, so the editor shows it the same way.
        (regex(#"<u>[^<\n]*</u>"#, options: [.anchorsMatchLines, .caseInsensitive]), [(0, .underline)]),
        (regex(#"\[([^\]\n]*)\]\(([^)\n]*)\)"#), [(1, .linkText), (2, .linkDestination)]),
        (regex(#"^#{1,6}[ \t].*$"#), [(0, .heading)]),
        (regex(#"`[^`\n]+`"#), [(0, .inlineCode)]),
    ]

    private static let fenceLineRegex = regex(#"^[ \t]{0,3}(?:`{3,}|~{3,})"#)

    /// Calls `body` with every mark found in `range`, in the order of `rules`,
    /// then with each fenced block's part of `range`. Pass precomputed
    /// `fenceRanges` to avoid a second fence scan.
    public static func enumerateMarks(
        in text: NSString,
        range: NSRange,
        fenceRanges: [NSRange]? = nil,
        _ body: (Mark, NSRange) -> Void
    ) {
        for rule in rules {
            rule.regex.enumerateMatches(in: text as String, range: range) { match, _, _ in
                guard let match else { return }
                for (group, mark) in rule.marks {
                    body(mark, match.range(at: group))
                }
            }
        }
        for fence in fenceRanges ?? fencedBlockRanges(in: text) {
            let intersection = NSIntersectionRange(fence, range)
            guard intersection.length > 0 else { continue }
            body(.codeBlock, intersection)
        }
    }

    /// Whether `location` falls in code: inside a fenced block, or after an
    /// odd number of backticks on its line, which is inside an inline span.
    /// Typing substitutions and marker pairing stay out of code, where `->`
    /// and `*` are usually meant as they are written.
    public static func isInsideCode(at location: Int, in text: NSString) -> Bool {
        for range in fencedBlockRanges(in: text) where NSLocationInRange(location, range) {
            return true
        }
        let lineRange = text.lineRange(for: NSRange(location: min(location, text.length), length: 0))
        var backticks = 0
        var index = lineRange.location
        while index < location, index < text.length {
            if text.character(at: index) == 0x60 { backticks += 1 }
            index += 1
        }
        return backticks % 2 == 1
    }

    /// Single linear pass pairing ```/~~~ fence lines; an unclosed fence runs
    /// to the end of the document (avoids the pathological backtracking a
    /// multiline regex has on documents with orphan fences). Also used by the
    /// editor to suppress typing substitutions inside code.
    public static func fencedBlockRanges(in text: NSString) -> [NSRange] {
        var ranges: [NSRange] = []
        var openLocation: Int?
        var location = 0
        while location < text.length {
            let lineRange = text.lineRange(for: NSRange(location: location, length: 0))
            let isFenceLine = fenceLineRegex.firstMatch(
                in: text as String,
                options: [.anchored],
                range: lineRange
            ) != nil
            if isFenceLine {
                if let start = openLocation {
                    ranges.append(NSRange(location: start, length: NSMaxRange(lineRange) - start))
                    openLocation = nil
                } else {
                    openLocation = lineRange.location
                }
            }
            location = NSMaxRange(lineRange)
        }
        if let start = openLocation {
            ranges.append(NSRange(location: start, length: text.length - start))
        }
        return ranges
    }
}
