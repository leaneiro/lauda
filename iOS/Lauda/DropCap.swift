import SwiftUI
import UIKit

/// The drop cap, the one place the brand shows inside the app (LIBRARY-06):
/// an "L" in Newsreader with lines of text beside and under it. The
/// handoff's placeholder art, until the icon's own arrives. At full size it
/// is 190 by 136 points; `scale` shrinks all of it.
struct DropCap: View {
    var scale: CGFloat = 1

    /// Newsreader Medium, embedded in the app (SIL Open Font License).
    static let fontName = "Newsreader16pt-Medium"

    private static let letterSize: CGFloat = 106
    private static let lineHeight: CGFloat = 7
    private static let linePitch: CGFloat = 24
    private static let width: CGFloat = 190
    private static let height: CGFloat = 136

    var body: some View {
        let font = UIFont(name: Self.fontName, size: Self.letterSize * scale) ?? .systemFont(ofSize: Self.letterSize * scale, weight: .medium)
        let letterWidth = ("L" as NSString).size(withAttributes: [.font: font]).width
        let pitch = Self.linePitch * scale
        let line = Self.lineHeight * scale
        let width = Self.width * scale
        // The L's cap height runs from the first line's top to the fourth
        // line's bottom.
        let capTop = font.ascender - font.capHeight
        let besideL = width - letterWidth - 14 * scale

        ZStack(alignment: .topLeading) {
            Text("L")
                .font(Font(font))
                .foregroundStyle(Palette.ink.color)
                .fixedSize()
                .offset(y: -capTop)
            ForEach(0..<4) { row in
                textLine(width: besideL, height: line)
                    .offset(x: width - besideL, y: CGFloat(row) * pitch)
            }
            textLine(width: width, height: line)
                .offset(y: 4 * pitch)
            textLine(width: width * 0.58, height: line)
                .offset(y: 5 * pitch)
        }
        .frame(width: width, height: Self.height * scale, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private func textLine(width: CGFloat, height: CGFloat) -> some View {
        Capsule()
            .fill(Palette.artLine.color)
            .frame(width: width, height: height)
    }
}
