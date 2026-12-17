import Foundation
import Testing
import UIKit
import LaudaCore
@testable import LaudaPhone

/// The line and offset arithmetic the editor scrolls by, side by side with
/// the preview (IPHONE-10) and to a heading of the outline (IPHONE-05.3), on
/// a real text view in TextKit 1, 320 by 480 points, laid out as the editor
/// lays out its text.
@MainActor
struct SourceLineLayoutTests {
    private static let inset = UIEdgeInsets(top: 16, left: 18, bottom: 32, right: 18)

    private func makeEditor(_ text: String) -> (SourceLineLayout, UITextView) {
        let textView = UITextView(usingTextLayoutManager: false)
        textView.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        textView.font = .monospacedSystemFont(ofSize: 15, weight: .regular)
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainerInset = Self.inset
        textView.layoutManager.allowsNonContiguousLayout = false
        textView.text = text
        textView.layoutIfNeeded()
        let layout = SourceLineLayout()
        layout.textView = textView
        return (layout, textView)
    }

    private func numberedLines(_ count: Int) -> String {
        (0..<count).map { "line \($0)" }.joined(separator: "\n")
    }

    @Test(arguments: [0.0, 3.0, 7.5])
    func aLineComesBackFromItsOffset(line: Double) throws {
        let (layout, _) = makeEditor(numberedLines(60))
        let offset = try #require(layout.scrollOffset(forLine: line))
        let back = try #require(layout.line(atScrollOffset: offset))
        #expect(abs(back - line) < 0.01, "line \(line) came back as \(back)")
    }

    @Test func aWrappedLineIsOneLineAcrossItsFragments() throws {
        let long = Array(repeating: "wrapped", count: 40).joined(separator: " ")
        let (layout, _) = makeEditor("first\nsecond\n\(long)\nafter")
        let single = try #require(layout.rect(forLine: 1)).height
        let wrapped = try #require(layout.rect(forLine: 2)).height
        #expect(wrapped > 3 * single, "a wrapped line \(wrapped) high, a single one \(single)")

        let offset = try #require(layout.scrollOffset(forLine: 2.6))
        let back = try #require(layout.line(atScrollOffset: offset))
        #expect(abs(back - 2.6) < 0.01, "came back as \(back)")
        let next = try #require(layout.scrollOffset(forLine: 3))
        #expect(next > offset)
    }

    @Test func theInsetAboveTheFirstLineIsBetweenMinusOneAndZero() throws {
        let (layout, _) = makeEditor(numberedLines(60))
        #expect(layout.line(atScrollOffset: 0) == -1)
        #expect(layout.line(atScrollOffset: Self.inset.top / 2) == -0.5)
        let first = try #require(layout.line(atScrollOffset: Self.inset.top))
        #expect(first >= 0 && first < 0.01)
        #expect(layout.scrollOffset(forLine: -1) == 0)
        #expect(layout.scrollOffset(forLine: -0.5) == Self.inset.top / 2)
        #expect(layout.scrollOffset(forLine: 0) == Self.inset.top)
    }

    /// The system's own insets (a bar, the keyboard) move the offsets
    /// along: scrolled to its top, the editor still has its inset there.
    @Test func theSystemsInsetsDontMoveTheLines() {
        let (layout, textView) = makeEditor(numberedLines(60))
        textView.contentInset = UIEdgeInsets(top: 30, left: 0, bottom: 300, right: 0)
        textView.contentOffset = CGPoint(x: 0, y: -30)
        #expect(layout.offset == 0)
        #expect(layout.position.line == -1)
        #expect(layout.viewportHeight == CGFloat(480 - 330))
    }

    @Test func aLineFarIntoALongTextComesBack() throws {
        let (layout, _) = makeEditor(numberedLines(5000))
        let offset = try #require(layout.scrollOffset(forLine: 3000))
        let lineHeight = try #require(layout.rect(forLine: 0)).height
        #expect(abs(offset - (Self.inset.top + 3000 * lineHeight)) < 1, "line 3000 at \(offset)")
        let back = try #require(layout.line(atScrollOffset: offset))
        #expect(abs(back - 3000) < 0.01, "came back as \(back)")
    }

    @Test func atItsEndTheEditorSaysWhichLineIsLast() throws {
        let (layout, textView) = makeEditor(numberedLines(200))
        let maxOffset = layout.maxOffset
        textView.contentOffset = CGPoint(x: 0, y: maxOffset - textView.adjustedContentInset.top)
        let atEnd = layout.position
        #expect(atEnd.fraction > 0.999)
        #expect(atEnd.toEndDistance < 1)
        let line = try #require(atEnd.line)
        let endLine = try #require(atEnd.endLine)
        #expect(abs(line - endLine) < 0.01)
        let endLineOffset = try #require(layout.scrollOffset(forLine: endLine))
        #expect(abs(endLineOffset - maxOffset) < 1, "the end line at \(endLineOffset) of \(maxOffset)")
    }

    /// The preview, taller with its headings and margins, ends with an
    /// earlier line at its top than the editor does: over its last 60
    /// points the editor closes the gap and both reach the end together
    /// (IPHONE-10.3).
    @Test func aLeaderAtItsEndTakesTheEditorToItsEnd() throws {
        let (layout, _) = makeEditor(numberedLines(200))
        let maxOffset = layout.maxOffset
        let lineOffset = try #require(layout.scrollOffset(forLine: 150))
        #expect(lineOffset < maxOffset - 100)

        let atEnd = ScrollSync(line: 150, fraction: 1, endLine: 150, toEndDistance: 0, source: .preview)
        let target = try #require(layout.targetOffset(for: atEnd))
        #expect(abs(target - maxOffset) < 0.01, "at \(target) of \(maxOffset)")

        let before = ScrollSync(line: 140, fraction: 0.9, endLine: 150, toEndDistance: 200, source: .preview)
        #expect(layout.targetOffset(for: before) == layout.scrollOffset(forLine: 140))
    }

    @Test func aTextThatFitsHasNothingToFollow() {
        let (layout, _) = makeEditor("# Field notes\n\nThe end.")
        #expect(layout.maxOffset <= 0)
        #expect(layout.targetOffset(for: ScrollSync(line: 2, fraction: 1, source: .preview)) == nil)
    }

    @Test func anEditTheLayoutWasntToldOfIsReadAgain() throws {
        let (layout, textView) = makeEditor(numberedLines(10))
        #expect(layout.lineStarts().count == 10)
        textView.text = "a\nb"
        #expect(layout.lineStarts() == [0, 2])
        #expect(layout.rect(forLine: 1) != nil)
    }
}
