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

/// The images a document's preview may show by a path relative to the
/// document: image files in its folder or below it, and nothing else, so a
/// malicious document can't read other local files. Both apps serve them
/// through `PreviewTemplate.documentScheme`.
public enum DocumentImages {
    /// The file `url` asks for, or nil when it is outside `folder` (a `..`,
    /// a symlink pointing out) or not an image.
    public static func file(for url: URL, in folder: URL) -> URL? {
        let relativePath = url.path.removingPercentEncoding ?? url.path
        guard !relativePath.isEmpty else { return nil }

        // Symlinks are resolved on both sides, so a link inside the folder
        // can't serve a file from outside it.
        let base = folder.standardizedFileURL.resolvingSymlinksInPath()
        let target = base.appendingPathComponent(relativePath).standardizedFileURL.resolvingSymlinksInPath()
        guard target.path == base.path || target.path.hasPrefix(base.path + "/") else {
            return nil
        }
        guard ImageFileTypes.isImage(target) else {
            return nil
        }
        return target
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
