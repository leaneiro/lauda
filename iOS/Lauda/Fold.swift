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
    /// How far the vertical fold is from the middle of this view, or 0
    /// without one. Measured on the content, the bar's own layout never
    /// feeds back into it.
    var foldShift: CGFloat {
        verticalFoldX.map { $0 - size.width / 2 } ?? 0
    }
}
