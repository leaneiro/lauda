import Foundation
import LaudaCore

/// What the Markdown keys over the keyboard do to the text, worked out on
/// plain strings like the core's `InlineFormatting`, so they can be tested
/// without a text view (IPHONE-08).
enum MarkdownKeys {
    /// The keys that work on whole lines.
    enum LineKind {
        case heading, quote, bulletedList, taskList
    }

    /// Applies `kind` to the caret's line or, when the selection spans
    /// lines, to the lines with text it touches: when all of them already
    /// are of that kind they all stop being it, otherwise the others become
    /// it. The selection stays over the same text (IPHONE-08.4).
    static func toggle(_ kind: LineKind, in text: NSString, selection: NSRange) -> TextEdit {
        let block = text.lineRange(for: selection)
        var lines: [NSRange] = []
        text.enumerateSubstrings(in: block, options: [.byLines, .substringNotRequired]) { _, line, _, _ in
            lines.append(line)
        }
        if lines.isEmpty {
            lines = [NSRange(location: block.location, length: 0)]
        }
        let touched = lines.count > 1
            ? lines.filter { !text.substring(with: $0).trimmingCharacters(in: .whitespaces).isEmpty }
            : lines
        let shapes = touched.map { (range: $0, shape: Shape(of: text.substring(with: $0))) }
        let removing = !shapes.isEmpty && shapes.allSatisfy { $0.shape.is(kind) }

        let edits: [LineEdit] = shapes.compactMap { line in
            if removing {
                return LineEdit(location: line.range.location, removed: line.shape.length(removedBy: kind), inserted: "")
            }
            guard !line.shape.is(kind) else { return nil }
            return line.shape.edit(toBecome: kind, at: line.range.location)
        }

        let replaced = NSMutableString(string: text.substring(with: block))
        for edit in edits.reversed() {
            replaced.replaceCharacters(in: NSRange(location: edit.location - block.location, length: edit.removed), with: edit.inserted)
        }
        let start = map(selection.location, through: edits)
        let end = map(NSMaxRange(selection), through: edits)
        return TextEdit(range: block, replacement: replaced as String, selection: NSRange(location: start, length: max(end - start, 0)))
    }

    /// One line's change: `removed` characters at `location` give way to
    /// `inserted`.
    private struct LineEdit {
        let location: Int
        let removed: Int
        let inserted: String
    }

    /// Where a position lands after the edits: past an inserted mark, at the
    /// start of a removed one, and shifted by every edit before it.
    private static func map(_ position: Int, through edits: [LineEdit]) -> Int {
        var shift = 0
        for edit in edits where edit.location <= position {
            let insertedLength = (edit.inserted as NSString).length
            if position < edit.location + edit.removed || (edit.removed == 0 && position == edit.location) {
                return edit.location + insertedLength + shift
            }
            shift += insertedLength - edit.removed
        }
        return position + shift
    }

    /// The marks a line opens with.
    private struct Shape {
        /// `#` to `######` and the spaces after them.
        var heading = 0
        /// `> `.
        var quote = 0
        /// A list item: its indent, then its marker with the spaces after it,
        /// and the checkbox when there is one.
        var indent = 0
        var marker = 0
        var isBullet = false
        var isTask = false

        init(of line: String) {
            if let match = line.prefixMatch(of: /#{1,6}[ \t]+/) {
                heading = match.0.utf16.count
            }
            if line.hasPrefix("> ") {
                quote = 2
            }
            if let match = line.prefixMatch(of: /([ \t]*)([-*+][ \t]+\[[ xX]\][ \t]+|[-*+][ \t]+|\d+[.)][ \t]+)/) {
                indent = match.1.utf16.count
                marker = match.2.utf16.count
                isTask = match.2.contains("[")
                isBullet = !isTask && "-*+".contains(match.2.first ?? " ")
            }
        }

        func `is`(_ kind: LineKind) -> Bool {
            switch kind {
            case .heading: heading > 0
            case .quote: quote > 0
            case .bulletedList: isBullet
            case .taskList: isTask
            }
        }

        /// The marks the key takes off: a list's go with their indent.
        func length(removedBy kind: LineKind) -> Int {
            switch kind {
            case .heading: heading
            case .quote: quote
            case .bulletedList, .taskList: indent + marker
            }
        }

        /// The key's mark at the start of the line, or, for a list key on an
        /// item of another list, in place of that item's marker, at the same
        /// indent (IPHONE-08.5, IPHONE-08.6).
        func edit(toBecome kind: LineKind, at lineStart: Int) -> LineEdit {
            switch kind {
            case .heading:
                return LineEdit(location: lineStart, removed: 0, inserted: "# ")
            case .quote:
                return LineEdit(location: lineStart, removed: 0, inserted: "> ")
            case .bulletedList, .taskList:
                let mark = kind == .bulletedList ? "- " : "- [ ] "
                return marker > 0
                    ? LineEdit(location: lineStart + indent, removed: marker, inserted: mark)
                    : LineEdit(location: lineStart, removed: 0, inserted: mark)
            }
        }
    }
}
