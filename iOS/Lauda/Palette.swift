import SwiftUI
import UIKit

/// One colour of the iPhone app, light and dark, from the design handoff's
/// tokens. The editor, the preview's page and the screens all read these,
/// so the page's CSS and the app's views never drift apart.
struct PaletteColor {
    let light: UInt32
    let dark: UInt32
    /// The fills drawn over glass are the ink at a low opacity.
    var lightOpacity: Double = 1
    var darkOpacity: Double = 1

    var uiColor: UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? Self.color(dark, opacity: darkOpacity)
                : Self.color(light, opacity: lightOpacity)
        }
    }

    var color: Color { Color(uiColor: uiColor) }

    /// For the page's stylesheet, which picks the theme itself.
    func css(dark isDark: Bool) -> String {
        String(format: "#%06X", isDark ? dark : light)
    }

    private static func color(_ hex: UInt32, opacity: Double) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: opacity
        )
    }
}

/// The handoff's colours (`tokens.json`). `muted` and the syntax colours are
/// measured for contrast on `bg` only: on the documents' paper, secondary
/// text is `ink2`.
enum Palette {
    /// The editor's and the preview's background.
    static let bg = PaletteColor(light: 0xFFFFFF, dark: 0x141311)
    static let ink = PaletteColor(light: 0x161512, dark: 0xEEECE5)
    static let ink2 = PaletteColor(light: 0x56544C, dark: 0xBDBAB0)
    static let muted = PaletteColor(light: 0x6B6A62, dark: 0xA3A096)
    /// The line between the panes, under the page's headings and around code.
    static let line = PaletteColor(light: 0xE6E4DC, dark: 0x2B2A26)
    static let chip = PaletteColor(light: 0xF1EFE8, dark: 0x24231F)
    static let codeBlock = PaletteColor(light: 0xF6F5F1, dark: 0x1C1B18)
    static let quoteBar = PaletteColor(light: 0xD8D5CC, dark: 0x3B3934)
    /// Headings, list markers and the caret in the editor. Never a control.
    static let accent = PaletteColor(light: 0x5850E8, dark: 0x9793F1)
    static let syntaxCode = PaletteColor(light: 0xB838D8, dark: 0xD68CEE)
    static let syntaxLink = PaletteColor(light: 0x3868B8, dark: 0x86ABEA)
    static let link = PaletteColor(light: 0x2B62BD, dark: 0x8DB1F2)
    static let paperTop = PaletteColor(light: 0xFAF8F3, dark: 0x201F1C)
    static let paperBottom = PaletteColor(light: 0xECE9E0, dark: 0x121110)
    static let artLine = PaletteColor(light: 0xCFCBC0, dark: 0x45423C)
    /// The chosen view mode's fill, over the glass of the control.
    static let segmentSelected = PaletteColor(light: 0x161512, dark: 0xFFFFFF, lightOpacity: 0.09, darkOpacity: 0.16)
    /// The selected document's row.
    static let selected = PaletteColor(light: 0x161512, dark: 0xFFFFFF, lightOpacity: 0.07, darkOpacity: 0.10)
}
