import UIKit
import LaudaCore

/// The editor's colours and fonts on the iPhone, from the design handoff:
/// the Mac's marks (`Sources/Lauda/Editor/MarkdownHighlighter.swift`) in the
/// handoff's own colours, light and dark. Where the marks are is the core's
/// (`MarkdownSyntax`). Skipped above a size threshold to keep typing
/// responsive on huge files.
final class MarkdownHighlighter {
    private static let maxHighlightLength = 150_000

    var baseFont: UIFont = .monospacedSystemFont(ofSize: 15, weight: .regular) {
        didSet {
            boldFont = Self.adding(.traitBold, to: baseFont)
            italicFont = Self.adding(.traitItalic, to: baseFont)
            headingFont = .monospacedSystemFont(ofSize: baseFont.pointSize, weight: .semibold)
        }
    }
    private var boldFont: UIFont = .monospacedSystemFont(ofSize: 15, weight: .bold)
    private var italicFont: UIFont = .monospacedSystemFont(ofSize: 15, weight: .regular)
    private var headingFont: UIFont = .monospacedSystemFont(ofSize: 15, weight: .semibold)

    /// Lines 24 points apart at the 15-point size, and in proportion when
    /// Dynamic Type makes the text larger.
    var baseAttributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = baseFont.pointSize * 24 / 15 / baseFont.lineHeight
        return [
            .font: baseFont,
            .foregroundColor: Palette.ink.uiColor,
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
            textStorage.addAttribute(.foregroundColor, value: Palette.accent.uiColor, range: range)
        case .blockquote:
            textStorage.addAttribute(.foregroundColor, value: Palette.muted.uiColor, range: range)
        case .bold:
            textStorage.addAttribute(.font, value: boldFont, range: range)
        case .italic:
            textStorage.addAttribute(.font, value: italicFont, range: range)
            // SF Mono has no italic face: the letters lean instead.
            if italicFont == baseFont {
                textStorage.addAttribute(.obliqueness, value: 0.18, range: range)
            }
        case .strikethrough:
            textStorage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        case .underline:
            textStorage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        case .linkText:
            textStorage.addAttribute(.foregroundColor, value: Palette.syntaxLink.uiColor, range: range)
        case .linkDestination:
            textStorage.addAttribute(.foregroundColor, value: Palette.muted.uiColor, range: range)
        case .heading:
            textStorage.addAttribute(.font, value: headingFont, range: range)
            textStorage.addAttribute(.foregroundColor, value: Palette.accent.uiColor, range: range)
        case .inlineCode:
            textStorage.addAttribute(.foregroundColor, value: Palette.syntaxCode.uiColor, range: range)
        case .codeBlock:
            textStorage.setAttributes(baseAttributes, range: range)
            textStorage.addAttribute(.foregroundColor, value: Palette.syntaxCode.uiColor, range: range)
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
