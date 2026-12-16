import UIKit
import LaudaCore

/// The editor's colours and fonts on the iPhone, the same as the Mac's
/// (`Sources/Lauda/Editor/MarkdownHighlighter.swift`) in UIKit's types.
/// Where the marks are is the core's (`MarkdownSyntax`). Skipped above a
/// size threshold to keep typing responsive on huge files.
final class MarkdownHighlighter {
    private static let maxHighlightLength = 150_000

    var baseFont: UIFont = .monospacedSystemFont(ofSize: 15, weight: .regular) {
        didSet {
            boldFont = Self.adding(.traitBold, to: baseFont)
            italicFont = Self.adding(.traitItalic, to: baseFont)
        }
    }
    private var boldFont: UIFont = .monospacedSystemFont(ofSize: 15, weight: .bold)
    private var italicFont: UIFont = .monospacedSystemFont(ofSize: 15, weight: .regular)

    var baseAttributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = 1.25
        return [
            .font: baseFont,
            .foregroundColor: UIColor.label,
            .paragraphStyle: paragraph,
        ]
    }

    /// Restyles `editedRange` (extended to whole lines) or, when nil, the
    /// whole text, as the Mac's does.
    func highlight(_ textStorage: NSTextStorage, in editedRange: NSRange? = nil, fenceRanges: [NSRange]? = nil) {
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

        textStorage.beginEditing()
        textStorage.setAttributes(baseAttributes, range: range)
        MarkdownSyntax.enumerateMarks(in: text, range: range, fenceRanges: fenceRanges) { mark, markRange in
            style(mark, in: textStorage, range: markRange)
        }
        textStorage.endEditing()
    }

    private func style(_ mark: MarkdownSyntax.Mark, in textStorage: NSTextStorage, range: NSRange) {
        switch mark {
        case .listMarker:
            textStorage.addAttribute(.foregroundColor, value: UIColor.systemIndigo, range: range)
        case .blockquote:
            textStorage.addAttribute(.foregroundColor, value: UIColor.secondaryLabel, range: range)
        case .bold:
            textStorage.addAttribute(.font, value: boldFont, range: range)
        case .italic:
            textStorage.addAttribute(.font, value: italicFont, range: range)
        case .strikethrough:
            textStorage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        case .underline:
            textStorage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        case .linkText:
            textStorage.addAttribute(.foregroundColor, value: UIColor.link, range: range)
        case .linkDestination:
            textStorage.addAttribute(.foregroundColor, value: UIColor.tertiaryLabel, range: range)
        case .heading:
            textStorage.addAttribute(.font, value: boldFont, range: range)
            textStorage.addAttribute(.foregroundColor, value: UIColor.systemIndigo, range: range)
        case .inlineCode:
            textStorage.addAttribute(.foregroundColor, value: UIColor.systemPurple, range: range)
        case .codeBlock:
            textStorage.setAttributes(baseAttributes, range: range)
            textStorage.addAttribute(.foregroundColor, value: UIColor.systemPurple, range: range)
        }
    }

    /// A font without the trait (SF Mono has no italic) stays as it is, as
    /// NSFontManager leaves it on the Mac.
    private static func adding(_ trait: UIFontDescriptor.SymbolicTraits, to font: UIFont) -> UIFont {
        let traits = font.fontDescriptor.symbolicTraits.union(trait)
        guard let descriptor = font.fontDescriptor.withSymbolicTraits(traits) else { return font }
        return UIFont(descriptor: descriptor, size: font.pointSize)
    }
}
