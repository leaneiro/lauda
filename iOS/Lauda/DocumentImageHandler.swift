import WebKit
import UniformTypeIdentifiers
import LaudaCore

/// Serves the preview the images the document names by a path relative to
/// its folder, through the Mac preview's scheme. Only image files inside the
/// folder, as `DocumentImages` decides, so the page can't read other files.
final class DocumentImageHandler: NSObject, WKURLSchemeHandler {
    /// The document's folder, or nil while there is none to read from.
    var folder: URL?

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url, let folder else {
            task.didFailWithError(CocoaError(.fileReadNoSuchFile))
            return
        }
        guard let file = DocumentImages.file(for: url, in: folder) else {
            // Refused on purpose, and it shows as a broken image.
            Log.preview.notice("Refused a preview image outside the document's folder or not an image file")
            task.didFailWithError(CocoaError(.fileReadNoPermission))
            return
        }
        guard let data = try? Data(contentsOf: file) else {
            task.didFailWithError(CocoaError(.fileReadNoSuchFile))
            return
        }
        let mimeType = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        task.didReceive(URLResponse(url: url, mimeType: mimeType, expectedContentLength: data.count, textEncodingName: nil))
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
