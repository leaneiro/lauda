import SwiftUI

extension GeometryProxy {
    /// Where the screen folds top to bottom, in this view's points, as on an
    /// iPhone Duo open like a book. Lying flat, the system still reports the
    /// fold but calls it inactive, so inactive regions count too.
    var verticalFoldX: CGFloat? {
        guard #available(iOS 27.1, *) else { return nil }
        guard let fold = reservedRegions(kind: .division, options: .includeInactive)
            .first(where: { $0.frame.height > $0.frame.width }) else { return nil }
        let margins = fold.margins
        return fold.frame.minX + margins.leading + (fold.frame.width - margins.leading - margins.trailing) / 2
    }
}

extension GeometryProxy {
    /// The band where an iPhone Duo bends, half folded and held upright like
    /// a laptop: the standing half above it, the base below, in this view's
    /// points. Only while it is bent: open flat, the fold is inactive and
    /// the screen is one surface (IPHONE-09, LIBRARY-02.6).
    var laptopFold: ClosedRange<CGFloat>? {
        foldAcross(includingInactive: false)
    }

    /// The band where an iPhone Duo folds across the screen, held upright:
    /// half folded like a laptop, or open flat, where the system calls the
    /// fold inactive. The list of documents stands below it either way
    /// (LIBRARY-02.6), while the editor keeps the laptop's layout to the
    /// bent phone (IPHONE-09).
    var foldAcross: ClosedRange<CGFloat>? {
        foldAcross(includingInactive: true)
    }

    private func foldAcross(includingInactive: Bool) -> ClosedRange<CGFloat>? {
        guard #available(iOS 27.1, *) else { return nil }
        guard let fold = reservedRegions(kind: .division, options: includingInactive ? .includeInactive : [])
            .first(where: { $0.frame.width > $0.frame.height }) else { return nil }
        return fold.frame.minY...fold.frame.maxY
    }

    /// How far the vertical fold is from the middle of this view, or 0
    /// without one.
    var foldShift: CGFloat {
        verticalFoldX.map { $0 - size.width / 2 } ?? 0
    }
}

extension GeometryProxy {
    /// Whether the status bar stands in a rail at the trailing side, as on an
    /// iPhone Duo closed and open lying flat: the top is then free, and the
    /// safe area keeps that one side. An iPhone on its side keeps both.
    var hasStatusRail: Bool {
        let insets = safeAreaInsets
        return insets.top == 0 && insets.leading == 0 && insets.trailing > 0
    }
}
