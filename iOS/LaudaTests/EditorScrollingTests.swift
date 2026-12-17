import Foundation
import SwiftUI
import Testing
import UIKit
import LaudaCore
@testable import LaudaPhone

/// The editor's side of scrolling side by side (IPHONE-10): what it tells
/// the preview, what it takes from it, and where it stays when its text
/// reflows, on a real text view in TextKit 1, 320 by 480 points.
@MainActor
struct EditorScrollingTests {
    @MainActor private final class Editor {
        let link: ScrollLink
        let coordinator = EditorView.Coordinator(text: .constant(""))
        let textView = EditorTextView(usingTextLayoutManager: false)
        var previewMoves: [ScrollSync] = []

        init(link: ScrollLink = ScrollLink(), laidOut: Bool = true) {
            self.link = link
            textView.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
            textView.font = .monospacedSystemFont(ofSize: 15, weight: .regular)
            textView.textContainer.lineFragmentPadding = 0
            textView.textContainerInset = UIEdgeInsets(top: 16, left: 18, bottom: 32, right: 18)
            textView.layoutManager.allowsNonContiguousLayout = false
            coordinator.attach(textView, scrollingWith: link)
            link.movePreview = { [unowned self] in previewMoves.append($0) }
            textView.text = (0..<300).map { "line \($0), long enough to wrap in a narrow pane" }.joined(separator: "\n")
            if laidOut {
                textView.layoutIfNeeded()
            }
        }

        var topLine: Double {
            coordinator.lines.line(atScrollOffset: coordinator.lines.offset) ?? -2
        }

        /// As the reader's finger does: the delegate hears the offset change.
        func scroll(toLine line: Double) throws {
            let offset = try #require(coordinator.lines.scrollOffset(forLine: line))
            textView.contentOffset = CGPoint(x: 0, y: offset - textView.adjustedContentInset.top)
        }
    }

    private func previewPosition(line: Double, toEndDistance: Double = 5000) -> ScrollSync {
        ScrollSync(line: line, fraction: line / 300, endLine: 280, toEndDistance: toEndDistance, source: .preview)
    }

    /// IPHONE-10.1.
    @Test func thePreviewHearsWhereTheReaderScrolledTheEditor() throws {
        let editor = Editor()
        editor.link.showPanes(editor: true, preview: true)
        try editor.scroll(toLine: 120)
        let told = try #require(editor.previewMoves.last)
        #expect(told.source == .editor)
        #expect(abs((told.line ?? 0) - 120) < 0.02, "told line \(String(describing: told.line))")
        #expect(editor.link.position == told)
    }

    /// IPHONE-10.2: the editor goes to the preview's line, and that move
    /// isn't told back as the reader's.
    @Test func theEditorFollowsThePreviewWithoutAnEcho() {
        let editor = Editor()
        editor.link.showPanes(editor: true, preview: true)
        editor.previewMoves.removeAll()
        editor.link.publish(previewPosition(line: 200))
        #expect(abs(editor.topLine - 200) < 0.02, "at line \(editor.topLine)")
        #expect(editor.previewMoves.isEmpty)
        #expect(editor.link.position.source == .preview)
    }

    /// IPHONE-10.3, the editor's side: the preview at its end takes the
    /// editor to its own.
    @Test func thePreviewAtItsEndTakesTheEditorToItsEnd() {
        let editor = Editor()
        editor.link.showPanes(editor: true, preview: true)
        editor.link.publish(previewPosition(line: 280, toEndDistance: 0))
        #expect(abs(editor.coordinator.lines.offset - editor.coordinator.lines.maxOffset) < 1)
    }

    /// A narrower pane (the mode, turning, the fold) wraps the text again:
    /// the editor keeps the line at its top, and tells nothing.
    @Test func aReflowKeepsTheLineAtTheTop() throws {
        let editor = Editor()
        editor.link.showPanes(editor: true, preview: true)
        try editor.scroll(toLine: 120)
        let offsetBefore = editor.textView.contentOffset.y
        let told = editor.previewMoves.count
        editor.textView.frame.size.width = 200
        editor.textView.layoutIfNeeded()
        #expect(editor.textView.contentOffset.y != offsetBefore, "the text reflowed")
        #expect(abs(editor.topLine - 120) < 0.02, "at line \(editor.topLine)")
        #expect(editor.previewMoves.count == told)
    }

    @Test func beforeItsFirstLayoutTheEditorTellsNothing() {
        let editor = Editor(laidOut: false)
        editor.link.showPanes(editor: true, preview: true)
        editor.previewMoves.removeAll()
        editor.textView.contentOffset = CGPoint(x: 0, y: 900)
        #expect(editor.previewMoves.isEmpty)
        #expect(editor.link.position == ScrollSync())
    }

    @Test func aHiddenEditorDoesntLead() throws {
        let editor = Editor()
        editor.coordinator.isShown = false
        try editor.scroll(toLine: 120)
        #expect(editor.link.position == ScrollSync())
    }

    /// The fold makes the editor again when the phone bends into a laptop:
    /// the new one starts where the panes were.
    @Test func aNewEditorStartsFromTheSharedPosition() {
        let link = ScrollLink()
        link.publish(previewPosition(line: 150))
        let editor = Editor(link: link)
        #expect(abs(editor.topLine - 150) < 0.02, "at line \(editor.topLine)")
    }

    /// IPHONE-05.3: the heading's line at the top, the caret at its start,
    /// with no animation still running.
    @Test func aJumpPutsTheHeadingAtTheTopWithTheCaret() {
        let editor = Editor()
        editor.link.jump(.navigation(toLine: 100, lineCount: 300))
        #expect(abs(editor.topLine - 100) < 0.02, "at line \(editor.topLine)")
        let start = editor.coordinator.lines.lineStarts()[100]
        #expect(editor.textView.selectedRange == NSRange(location: start, length: 0))
    }
}
