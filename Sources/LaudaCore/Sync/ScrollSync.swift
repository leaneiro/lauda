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

    /// How much of the leader's final scrolling the follower spends closing
    /// that gap, in points. Kept short (about two lines) on purpose: spread
    /// over a whole screen, the follower visibly ran ahead well before the
    /// end; confined here, the panes stay line-aligned until the last
    /// moment and still land on the bottom together. The preview applies
    /// the same value, passed in from here.
    public static let endConvergence: Double = 60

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
