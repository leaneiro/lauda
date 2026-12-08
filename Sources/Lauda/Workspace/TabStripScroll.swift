import CoreGraphics

/// How far the tab strip is scrolled. Tabs that don't fit side by side even
/// at their narrowest stay at that width, and the strip scrolls sideways
/// instead, as Safari's and Firefox's do (F02, TABS-01 and TABS-02). Each
/// time the tab showing changes, or the tabs or the strip change, the strip
/// scrolls just enough for the tab showing to be wholly in view; turned by
/// hand, it stays where it is left, the tab showing in view or not. The
/// Electron edition follows the same rules.
struct TabStripScroll: Equatable {
    /// The narrowest a tab gets, and the gap between two tabs.
    static let minTabWidth: CGFloat = 120
    static let spacing: CGFloat = 6
    /// How far a line of a wheel that turns in lines moves the strip: as far
    /// as it moves a scroll view of the system (`NSScrollView.lineScroll`,
    /// measured at 10). The system already speeds the lines up as the wheel
    /// turns faster.
    static let wheelLine: CGFloat = 10

    /// The room the strip has, between the window's buttons and the controls.
    private(set) var width: CGFloat
    private(set) var count: Int
    /// How far the row of tabs has moved toward its end: at 0 the first tab
    /// stands at the strip's leading edge.
    private(set) var offset: CGFloat = 0
    /// Whether the last move is one to slide through, a tab brought into view
    /// as the tabs change, rather than one to follow as it comes: the wheel,
    /// or the window being resized.
    private(set) var slides = false

    init(width: CGFloat, count: Int) {
        self.width = width
        self.count = count
    }

    /// The tabs side by side at their narrowest.
    var rowWidth: CGFloat {
        count > 0 ? CGFloat(count) * Self.minTabWidth + CGFloat(count - 1) * Self.spacing : 0
    }

    var scrolls: Bool { rowWidth > width }

    var maxOffset: CGFloat { max(0, rowWidth - width) }

    /// Where the tab at `index` stands in the row when the strip scrolls.
    func span(ofTab index: Int) -> ClosedRange<CGFloat> {
        let leading = CGFloat(index) * (Self.minTabWidth + Self.spacing)
        return leading...(leading + Self.minTabWidth)
    }

    func showsWhole(tab index: Int) -> Bool {
        guard scrolls else { return true }
        let span = span(ofTab: index)
        return span.lowerBound >= offset && span.upperBound <= offset + width
    }

    /// The tabs as they are now, `count` of them, with the one at `index`
    /// showing.
    mutating func show(_ index: Int?, among count: Int) {
        self.count = count
        slides = true
        offset = offset(keepingInView: index)
    }

    mutating func resize(to width: CGFloat, keepingInView index: Int?) {
        self.width = width
        slides = false
        offset = offset(keepingInView: index)
    }

    /// Turned by hand: `distance` toward the end, or toward the start when
    /// negative, no further than either end.
    mutating func scroll(by distance: CGFloat) {
        slides = false
        offset = clamped(offset + distance)
    }

    /// How far a turn moves the strip toward its end. The strip follows
    /// either axis, whichever the turn is mostly along: down the document
    /// goes toward the end, as a sideways swipe toward the end does.
    static func distance(of turn: WheelTurn) -> CGFloat {
        let delta = abs(turn.deltaX) > abs(turn.deltaY) ? turn.deltaX : turn.deltaY
        return -delta * (turn.isPrecise ? 1 : wheelLine)
    }

    /// The least move from where the strip stands that has the tab at
    /// `index` wholly in view, against the edge on the side it comes from.
    private func offset(keepingInView index: Int?) -> CGFloat {
        guard let index, scrolls, (0..<count).contains(index) else { return clamped(offset) }
        let span = span(ofTab: index)
        if span.lowerBound < offset { return clamped(span.lowerBound) }
        if span.upperBound > offset + width { return clamped(span.upperBound - width) }
        return clamped(offset)
    }

    private func clamped(_ offset: CGFloat) -> CGFloat {
        min(max(offset, 0), maxOffset)
    }
}
