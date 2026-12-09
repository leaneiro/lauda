import AppKit
import LaudaCore

/// Lightweight regex-based markdown highlighting for the editor pane.
/// Skipped above a size threshold to keep typing responsive on huge files.
final class MarkdownHighlighter {
    private static let maxHighlightLength = 150_000

    var baseFont: NSFont = .monospacedSystemFont(ofSize: 14, weight: .regular) {
        didSet {
            boldFont = NSFontManager.shared.convert(baseFont, toHaveTrait: .boldFontMask)
            italicFont = NSFontManager.shared.convert(baseFont, toHaveTrait: .italicFontMask)
        }
    }
    private var boldFont: NSFont = .monospacedSystemFont(ofSize: 14, weight: .bold)
    private var italicFont: NSFont = .monospacedSystemFont(ofSize: 14, weight: .regular)

    var baseAttributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = 1.25
        return [
            .font: baseFont,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]
    }

    /// Restyles `editedRange` (extended to whole lines) or, when nil, the
    /// whole document. Restricting the range on every keystroke keeps layout
    /// invalidation local — restyling everything made the scroll position
    /// jump. Pass precomputed `fenceRanges` to avoid a second fence scan.
    func highlight(
        _ textStorage: NSTextStorage?,
        in editedRange: NSRange? = nil,
        fenceRanges: [NSRange]? = nil
    ) {
        guard let textStorage else { return }
        let text = textStorage.string as NSString
        guard text.length <= Self.maxHighlightLength else { return }

        let range: NSRange
        if let editedRange {
            let location = min(editedRange.location, text.length)
            let length = min(editedRange.length, text.length - location)
            range = text.lineRange(for: NSRange(location: location, length: length))
        } else {
            range = NSRange(location: 0, length: text.length)
        }
        let fences = fenceRanges ?? MarkdownSyntax.fencedBlockRanges(in: text)

        textStorage.beginEditing()
        textStorage.setAttributes(baseAttributes, range: range)

        MarkdownSyntax.enumerateMarks(in: text, range: range) { mark, markRange in
            style(mark, in: textStorage, range: markRange)
        }
        for fence in fences {
            let intersection = NSIntersectionRange(fence, range)
            guard intersection.length > 0 else { continue }
            textStorage.setAttributes(baseAttributes, range: intersection)
            textStorage.addAttribute(.foregroundColor, value: NSColor.systemPurple, range: intersection)
        }

        textStorage.endEditing()
    }

    private func style(_ mark: MarkdownSyntax.Mark, in textStorage: NSTextStorage, range: NSRange) {
        switch mark {
        case .listMarker:
            textStorage.addAttribute(.foregroundColor, value: NSColor.systemIndigo, range: range)
        case .blockquote:
            textStorage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: range)
        case .bold:
            textStorage.addAttribute(.font, value: boldFont, range: range)
        case .italic:
            textStorage.addAttribute(.font, value: italicFont, range: range)
        case .strikethrough:
            textStorage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        case .underline:
            textStorage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        case .linkText:
            textStorage.addAttribute(.foregroundColor, value: NSColor.linkColor, range: range)
        case .linkDestination:
            textStorage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: range)
        case .heading:
            textStorage.addAttribute(.font, value: boldFont, range: range)
            textStorage.addAttribute(.foregroundColor, value: NSColor.systemIndigo, range: range)
        case .inlineCode:
            textStorage.addAttribute(.foregroundColor, value: NSColor.systemPurple, range: range)
        }
    }
}
