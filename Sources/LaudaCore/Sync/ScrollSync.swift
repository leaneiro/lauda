import Foundation

/// Shared scroll position between the panes, anchored in the source text so
/// both show the same block even when images or tables make the preview much
/// taller than the text. `source` marks which pane the user scrolled, so the
/// other pane follows and echoes are ignored.
public struct ScrollSync: Equatable, Sendable {
    /// Which pane the user scrolled (the other follows, echoes are ignored),
    /// or `navigation` for a jump both panes follow, like the outline's.
    public enum Source: Sendable { case editor, preview, navigation }
    /// Fractional source line at the top of the pane; [-1, 0) is the padding
    /// above the first line. nil when the pane has no line map.
    public var line: Double?
    /// Proportional position, the fallback when there's no line map.
    public var fraction: CGFloat
    /// Source line at the top of this pane when scrolled all the way down.
    public var endLine: Double?
    /// Points left to scroll before the bottom. The follower uses it to
    /// absorb, over a short final stretch, the gap between where `endLine`
    /// lands in it and its own end, so both panes reach the bottom together
    /// while staying line-aligned everywhere before it.
    public var toEndDistance: Double
    public var source: Source

    public init(
        line: Double? = nil,
        fraction: CGFloat = 0,
        endLine: Double? = nil,
        toEndDistance: Double = 100_000,
        source: Source = .editor
    ) {
        self.line = line
        self.fraction = fraction
        self.endLine = endLine
        self.toEndDistance = toEndDistance
        self.source = source
    }

    /// Where a pane scrolled to `offset` of `maxOffset` is, given the
    /// source line at its top there (`line`) and at its top when scrolled
    /// all the way down (`endLine`).
    public init(offset: CGFloat, maxOffset: CGFloat, line: Double?, endLine: Double?, source: Source) {
        self.init(
            line: line,
            fraction: maxOffset > 0 ? min(max(offset / maxOffset, 0), 1) : 0,
            endLine: endLine,
            toEndDistance: Double(max(maxOffset - offset, 0)),
            source: source
        )
    }

    /// Where the preview is, from the script's `previewScrolled` message;
    /// nil when the message doesn't say.
    public init?(previewMessage body: Any) {
        guard let values = body as? [String: Any],
              let fraction = (values["fraction"] as? NSNumber)?.doubleValue,
              let toEndDistance = (values["toEndDistance"] as? NSNumber)?.doubleValue else { return nil }
        self.init(
            line: (values["line"] as? NSNumber)?.doubleValue,
            fraction: CGFloat(min(max(fraction, 0), 1)),
            endLine: (values["endLine"] as? NSNumber)?.doubleValue,
            toEndDistance: max(toEndDistance, 0),
            source: .preview
        )
    }

    /// A jump to `line`, like the outline's, which both panes follow.
    public static func navigation(toLine line: Int, lineCount: Int) -> ScrollSync {
        ScrollSync(
            line: Double(line),
            fraction: CGFloat(line) / CGFloat(max(lineCount, 1)),
            source: .navigation
        )
    }

    /// How much of the leader's final scrolling the follower spends closing
    /// that gap, in points. Kept short (about two lines) on purpose: spread
    /// over a whole screen, the follower visibly ran ahead well before the
    /// end; confined here, the panes stay line-aligned until the last
    /// moment and still land on the bottom together. The preview applies
    /// the same value, passed in from here.
    public static let endConvergence: Double = 60

    /// Where a pane that follows this position scrolls to, from 0 at its
    /// top to `maxOffset` at its end: the synced source line, placed by
    /// `offsetForLine`, or the same proportion when there's no line map.
    /// Over the leader's last `endConvergence` points, the follower also
    /// absorbs the gap between where the leader's final line lands in it
    /// and its own end, so both panes reach the bottom together while
    /// staying line-aligned everywhere before that. nil when the follower
    /// has nothing to scroll.
    public func followerOffset(
        maxOffset: CGFloat,
        viewportHeight: CGFloat,
        offsetForLine: (Double) -> CGFloat?
    ) -> CGFloat? {
        guard maxOffset > 0 else { return nil }
        guard let lineTarget = line.flatMap(offsetForLine) else {
            return min(max(fraction * maxOffset, 0), maxOffset)
        }
        var target = lineTarget
        if let endTarget = endLine.flatMap(offsetForLine) {
            let gap = max(maxOffset - endTarget, 0)
            let stretch = max(min(Self.endConvergence, Double(viewportHeight)), 1)
            target += gap * CGFloat(max(0, 1 - toEndDistance / stretch))
        }
        return min(max(target, 0), maxOffset)
    }

    /// The position as the preview's script reads it (`setScrollPosition`).
    /// A line the leader can't name is null there, not a zero: zero is the
    /// first line, and the script tells the two apart to decide whether to
    /// align by line at all.
    public var scriptArguments: [String: Any] {
        [
            "line": line.map(NSNumber.init(value:)) ?? NSNull(),
            "endLine": endLine.map(NSNumber.init(value:)) ?? NSNull(),
            "fraction": Double(fraction),
            "toEndDistance": toEndDistance,
            "convergence": Self.endConvergence,
        ]
    }

    public func differs(from other: ScrollSync) -> Bool {
        abs(fraction - other.fraction) > 0.001
            || abs(toEndDistance - other.toEndDistance) > 1
            || abs((line ?? -2) - (other.line ?? -2)) > 0.005
    }

    /// Whether the editor goes to this position: never to one it published
    /// itself, to the preview's only while the two panes scroll together
    /// (`linked`, which the chain on the divider sets), and to a jump, like
    /// the outline's, always.
    public func movesEditor(linked: Bool) -> Bool {
        switch source {
        case .editor: false
        case .preview: linked
        case .navigation: true
        }
    }

    /// The same, for the preview.
    public func movesPreview(linked: Bool) -> Bool {
        switch source {
        case .preview: false
        case .editor: linked
        case .navigation: true
        }
    }
}
