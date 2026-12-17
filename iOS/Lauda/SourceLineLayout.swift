import UIKit
import LaudaCore

/// Maps source lines to the editor's layout and back, as on the Mac: which
/// line is at the top of the editor, where to scroll to show a line there,
/// and where to scroll to follow the preview. Offsets count from the top of
/// the scrolling, whatever the system adds around the text (the keyboard,
/// the bars): 0 shows the inset above the first line. Line starts are
/// cached until the text changes.
final class SourceLineLayout {
    weak var textView: UITextView?

    /// UTF-16 offsets where each source line starts, and the length of the
    /// text they were read from. A scroll can come in the middle of an edit,
    /// before the editor is told of it, and starts read from the text before
    /// it would then point past its end.
    private var cachedStarts: (length: Int, starts: [Int])?

    func invalidate() {
        cachedStarts = nil
    }

    func lineStarts() -> [Int] {
        let text = textView?.text ?? ""
        let length = (text as NSString).length
        if let cachedStarts, cachedStarts.length == length { return cachedStarts.starts }
        let starts = SourceLines.starts(in: text)
        cachedStarts = (length, starts)
        return starts
    }

    /// Laid-out extent of a source line (all of its wrapped fragments), in
    /// text-container coordinates.
    func rect(forLine line: Int) -> CGRect? {
        guard let textView else { return nil }
        let layoutManager = textView.layoutManager
        let starts = lineStarts()
        guard line >= 0, line < starts.count else { return nil }
        let length = (textView.text as NSString).length
        let start = starts[line]
        let end = line + 1 < starts.count ? starts[line + 1] : length
        guard end > start else {
            // The empty last line only exists as the extra line fragment.
            let extra = layoutManager.extraLineFragmentRect
            return extra.height > 0 ? extra : nil
        }
        let first = layoutManager.lineFragmentRect(
            forGlyphAt: layoutManager.glyphIndexForCharacter(at: start), effectiveRange: nil)
        let last = layoutManager.lineFragmentRect(
            forGlyphAt: layoutManager.glyphIndexForCharacter(at: end - 1), effectiveRange: nil)
        return CGRect(x: 0, y: first.minY, width: first.width, height: last.maxY - first.minY)
    }

    /// How far the editor is scrolled.
    var offset: CGFloat {
        guard let textView else { return 0 }
        return textView.contentOffset.y + textView.adjustedContentInset.top
    }

    /// How far the editor scrolls, 0 or less when the text fits.
    var maxOffset: CGFloat {
        guard let textView else { return 0 }
        let insets = textView.adjustedContentInset
        return textView.contentSize.height + insets.top + insets.bottom - textView.bounds.height
    }

    /// The height the text shows in.
    var viewportHeight: CGFloat {
        guard let textView else { return 0 }
        let insets = textView.adjustedContentInset
        return textView.bounds.height - insets.top - insets.bottom
    }

    /// Fractional source line at the top of the editor when scrolled to
    /// `offset`; [-1, 0) covers the inset above the first line.
    func line(atScrollOffset offset: CGFloat) -> Double? {
        guard let textView else { return nil }
        let inset = textView.textContainerInset.top
        let y = offset - inset
        if y < 0 {
            return inset > 0 ? max(Double(y / inset), -1) : 0
        }
        guard (textView.text as NSString).length > 0 else { return 0 }
        let layoutManager = textView.layoutManager
        let glyph = layoutManager.glyphIndex(for: CGPoint(x: 0, y: y), in: textView.textContainer)
        let character = layoutManager.characterIndexForGlyph(at: glyph)
        let line = SourceLines.line(containing: character, starts: lineStarts())
        guard let rect = rect(forLine: line), rect.height > 0 else { return Double(line) }
        return Double(line) + Double(min(max((y - rect.minY) / rect.height, 0), 1))
    }

    /// Scroll offset that puts `line` at the top of the editor.
    func scrollOffset(forLine line: Double) -> CGFloat? {
        guard let textView, line.isFinite else { return nil }
        let inset = textView.textContainerInset.top
        if line < 0 {
            return inset * CGFloat(1 + max(line, -1))
        }
        let starts = lineStarts()
        let index = min(Int(line.rounded(.down)), starts.count - 1)
        guard let rect = rect(forLine: index) else { return nil }
        let within = CGFloat(min(max(line - Double(index), 0), 1))
        return inset + rect.minY + within * rect.height
    }

    /// Where the editor is, as the preview follows it.
    var position: ScrollSync {
        ScrollSync(
            offset: offset,
            maxOffset: maxOffset,
            line: line(atScrollOffset: offset),
            endLine: line(atScrollOffset: max(maxOffset, 0)),
            source: .editor
        )
    }

    /// Where the editor scrolls to follow `sync`
    /// (`ScrollSync.followerOffset`).
    func targetOffset(for sync: ScrollSync) -> CGFloat? {
        sync.followerOffset(maxOffset: maxOffset, viewportHeight: viewportHeight, offsetForLine: scrollOffset(forLine:))
    }
}
