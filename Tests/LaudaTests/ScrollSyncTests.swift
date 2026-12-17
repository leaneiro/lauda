import Foundation
import Testing
@testable import LaudaCore

/// The arithmetic both editions scroll their panes by: where a follower
/// goes, how a pane states where it is, and how the position travels to and
/// from the preview's script.
struct ScrollSyncTests {
    /// A follower whose lines are 20 points apart, from 0 at the top, and
    /// that scrolls 1000 points in a 400-point pane.
    private func follow(_ sync: ScrollSync, maxOffset: CGFloat = 1000, viewport: CGFloat = 400) -> CGFloat? {
        sync.followerOffset(maxOffset: maxOffset, viewportHeight: viewport) { CGFloat($0) * 20 }
    }

    @Test func theFollowerPutsTheSameLineAtItsTop() {
        let sync = ScrollSync(line: 10.5, fraction: 0.9, endLine: 40, toEndDistance: 500)
        #expect(follow(sync) == 210)
    }

    @Test func atTheLeadersEndTheFollowerIsAtItsOwnEnd() {
        // The leader's last top line lands at 800 here, 200 short of the end.
        let sync = ScrollSync(line: 40, fraction: 1, endLine: 40, toEndDistance: 0)
        #expect(follow(sync) == 1000)
    }

    @Test(arguments: [(60.0, 600.0), (90.0, 600.0), (30.0, 700.0), (0.0, 800.0)])
    func theGapClosesOverTheLeadersLast60Points(toEndDistance: Double, expected: CGFloat) {
        let sync = ScrollSync(line: 30, fraction: 0.9, endLine: 40, toEndDistance: toEndDistance)
        #expect(follow(sync) == expected)
    }

    @Test func aPaneShorterThan60PointsClosesTheGapOverItsHeight() {
        let sync = ScrollSync(line: 30, fraction: 0.9, endLine: 40, toEndDistance: 10)
        #expect(follow(sync, viewport: 20) == 700)
    }

    @Test func withoutALineMapTheFollowerGoesByProportion() {
        #expect(follow(ScrollSync(line: nil, fraction: 0.25)) == 250)
        let unplaced = ScrollSync(line: 12, fraction: 0.25)
        #expect(unplaced.followerOffset(maxOffset: 1000, viewportHeight: 400) { _ in nil } == 250)
    }

    @Test func theFollowerStaysWithinItsOwnRange() {
        #expect(follow(ScrollSync(line: -1, fraction: 0)) == 0)
        #expect(follow(ScrollSync(line: 90, fraction: 1)) == 1000)
    }

    @Test func aFollowerWithNothingToScrollStaysPut() {
        #expect(follow(ScrollSync(line: 3, fraction: 0.5), maxOffset: 0) == nil)
        #expect(follow(ScrollSync(line: 3, fraction: 0.5), maxOffset: -40) == nil)
    }

    @Test func aPaneStatesWhereItIsFromItsOffset() {
        let middle = ScrollSync(offset: 250, maxOffset: 1000, line: 12, endLine: 40, source: .editor)
        #expect(middle.fraction == 0.25)
        #expect(middle.toEndDistance == 750)
        #expect(middle.line == 12)
        #expect(middle.endLine == 40)
        #expect(middle.source == .editor)

        let bounced = ScrollSync(offset: 1040, maxOffset: 1000, line: 40, endLine: 40, source: .editor)
        #expect(bounced.fraction == 1)
        #expect(bounced.toEndDistance == 0)

        let short = ScrollSync(offset: 0, maxOffset: -30, line: -1, endLine: -1, source: .editor)
        #expect(short.fraction == 0)
        #expect(short.toEndDistance == 0)
    }

    /// A line the leader can't name reaches the script as null, never as a
    /// zero, which is the first line and means "align by line".
    @Test func aPositionWithoutALineSendsNull() {
        let withoutLine = ScrollSync(line: nil, fraction: 0.5, endLine: nil, toEndDistance: 0, source: .editor)
        let arguments = withoutLine.scriptArguments
        #expect(arguments["line"] is NSNull)
        #expect(arguments["endLine"] is NSNull)
        #expect((arguments["fraction"] as? Double) == 0.5)
        #expect((arguments["convergence"] as? Double) == ScrollSync.endConvergence)

        let withLine = ScrollSync(line: 12, fraction: 0.5, endLine: 40, toEndDistance: 3, source: .editor)
        let named = withLine.scriptArguments
        #expect((named["line"] as? NSNumber)?.doubleValue == 12)
        #expect((named["endLine"] as? NSNumber)?.doubleValue == 40)
        #expect((named["toEndDistance"] as? Double) == 3)
    }

    @Test func theFirstLineSendsAZeroAndNotNull() {
        let arguments = ScrollSync(line: 0, fraction: 0, endLine: 0).scriptArguments
        #expect((arguments["line"] as? NSNumber)?.doubleValue == 0)
        #expect((arguments["endLine"] as? NSNumber)?.doubleValue == 0)
    }

    @Test func thePreviewsMessageBecomesItsPosition() throws {
        let message: [String: Any] = ["line": 14.5, "endLine": 70, "fraction": 1.2, "toEndDistance": -3]
        let sync = try #require(ScrollSync(previewMessage: message))
        #expect(sync.line == 14.5)
        #expect(sync.endLine == 70)
        #expect(sync.fraction == 1)
        #expect(sync.toEndDistance == 0)
        #expect(sync.source == .preview)

        let unmapped = try #require(ScrollSync(previewMessage: [
            "line": NSNull(), "endLine": NSNull(), "fraction": 0.5, "toEndDistance": 20,
        ] as [String: Any]))
        #expect(unmapped.line == nil)
        #expect(unmapped.endLine == nil)
    }

    @Test func aMessageThatDoesntSayWhereIsIgnored() {
        #expect(ScrollSync(previewMessage: true) == nil)
        #expect(ScrollSync(previewMessage: ["line": 3, "fraction": 0.5] as [String: Any]) == nil)
        #expect(ScrollSync(previewMessage: ["fraction": "half", "toEndDistance": 0] as [String: Any]) == nil)
    }

    @Test func aJumpTakesBothPanesToTheLine() {
        let jump = ScrollSync.navigation(toLine: 4, lineCount: 10)
        #expect(jump.line == 4)
        #expect(jump.fraction == 0.4)
        #expect(jump.source == .navigation)
        #expect(ScrollSync.navigation(toLine: 0, lineCount: 0).fraction == 0)
    }
}
