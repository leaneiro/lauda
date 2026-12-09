import Foundation

/// File extensions the app treats as images: dropped or pasted into the
/// editor, and served to the preview from the document's folder.
public enum ImageFileTypes {
    static let extensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "bmp", "tiff", "tif", "heic", "avif", "svg", "ico",
    ]

    public static func isImage(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }
}

/// Link schemes allowed to leave the app: the renderer keeps them, clicks in
/// the preview open them in the browser, and pasting one over a selection
/// makes a link.
public enum ExternalLinks {
    public static let allowedSchemes: Set<String> = ["http", "https", "mailto"]

    static func isLikelyURL(_ string: String) -> Bool {
        guard !string.isEmpty, !string.contains(where: { $0.isWhitespace }) else { return false }
        guard let url = URL(string: string), let scheme = url.scheme?.lowercased() else { return false }
        return allowedSchemes.contains(scheme) && (url.host != nil || scheme == "mailto")
    }
}
