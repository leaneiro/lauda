import Foundation
import Testing
import UIKit
import WebKit
import LaudaCore
@testable import LaudaPhone

/// The images a document of Lauda's folder shows by a relative path
/// (IPHONE-04.7) and the ones it never gets (IPHONE-04.8), on the folder of
/// the Rules' context: `viagem.md` next to `mapa.png`, a copy in `imagens`,
/// and `fora.png` one folder up. Each test works in a folder of its own under
/// the temporary folder, removed at the end.
@MainActor
@Suite(.timeLimit(.minutes(1)))
final class DocumentImagesTests {
    nonisolated private let root: URL
    private let png: Data

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "DocumentImagesTests-\(UUID().uuidString)")
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        png = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2), format: format).pngData { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }
        let lauda = root.appending(path: "Lauda")
        let upper = root.appending(path: "Upper")
        try FileManager.default.createDirectory(at: lauda.appending(path: "imagens"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: upper, withIntermediateDirectories: true)
        try png.write(to: root.appending(path: "fora.png"))
        try Data("# Viagem\n\n![Mapa](mapa.png)\n".utf8).write(to: lauda.appending(path: "viagem.md"))
        try png.write(to: lauda.appending(path: "mapa.png"))
        try png.write(to: lauda.appending(path: "imagens/mapa.png"))
        try Data("# Notas da viagem\n".utf8).write(to: lauda.appending(path: "notas.md"))
        try Data("a senha do cofre\n".utf8).write(to: lauda.appending(path: "segredo.txt"))
        try FileManager.default.createSymbolicLink(atPath: lauda.appending(path: "atalho.png").path, withDestinationPath: "../fora.png")
        try Data("# Viagem\n\n![Mapa](MAPA.PNG)\n".utf8).write(to: upper.appending(path: "viagem.md"))
        try png.write(to: upper.appending(path: "MAPA.PNG"))
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    /// IPHONE-04.7: next to the document, in a subfolder, and in capitals.
    @Test(arguments: [("Lauda", "mapa.png"), ("Lauda", "imagens/mapa.png"), ("Upper", "MAPA.PNG")])
    func anImageInsideTheFolderIsTheFileThere(folderName: String, path: String) throws {
        let folder = root.appending(path: folderName)
        let url = try documentURL(path)

        let file = DocumentImages.file(for: url, in: folder)

        #expect(file?.resolvingSymlinksInPath().path == folder.appending(path: path).resolvingSymlinksInPath().path)
    }

    /// IPHONE-04.7: the Mac's image extensions, in small letters and in capitals.
    @Test(arguments: ["png", "jpg", "jpeg", "gif", "webp", "bmp", "tiff", "tif", "heic", "avif", "svg", "ico"])
    func everyImageExtensionCountsInEitherCase(pathExtension: String) throws {
        let folder = root.appending(path: "Lauda")
        let names = ["small.\(pathExtension)", "CAPITAL.\(pathExtension.uppercased())"]
        for name in names {
            try png.write(to: folder.appending(path: name))
        }

        for name in names {
            let url = try documentURL(name)
            #expect(DocumentImages.file(for: url, in: folder) != nil, "\(name)")
        }
    }

    /// IPHONE-04.7: the page decodes the 2 × 2 px map.
    @Test(arguments: [("Lauda", "mapa.png"), ("Lauda", "imagens/mapa.png"), ("Upper", "MAPA.PNG")])
    func anImageInsideTheFolderShowsInThePage(folderName: String, path: String) async throws {
        let page = PreviewPage(folder: root.appending(path: folderName))

        try await page.load("<img src=\"\(path)\">")
        let size = try await page.imageSize()

        #expect(size == "2x2")
    }

    /// IPHONE-04.8: out of the folder by `../` or by a link, or not an image.
    @Test(arguments: ["../fora.png", "atalho.png", "notas.md", "segredo.txt"])
    func aPathOutOfTheFolderOrNotAnImageHasNoFile(path: String) throws {
        let url = try documentURL(path)

        let file = DocumentImages.file(for: url, in: root.appending(path: "Lauda"))

        #expect(file == nil)
    }

    /// IPHONE-04.8: a broken image, and nothing of the file reaches the page,
    /// where the map next to it does.
    @Test(arguments: ["../fora.png", "atalho.png", "notas.md", "segredo.txt"])
    func aPathOutOfTheFolderOrNotAnImageBreaksInThePage(path: String) async throws {
        let folder = root.appending(path: "Lauda")
        let page = PreviewPage(folder: folder)

        try await page.load("<img src=\"\(path)\">")
        let size = try await page.imageSize()
        let map = try await page.fetch("mapa.png")
        let fetched = try await page.fetch(path)

        #expect(size == "0x0")
        #expect(map == png)
        let content = try Data(contentsOf: folder.appending(path: path))
        #expect(fetched.range(of: content) == nil)
    }

    private func documentURL(_ path: String) throws -> URL {
        try #require(URL(string: "\(PreviewTemplate.documentScheme):///\(path)"))
    }
}

/// A web view with the app's image handler, the preview's base address and a
/// page of the test's own. Its website data stays in memory.
@MainActor
private final class PreviewPage: NSObject, WKNavigationDelegate {
    private let handler: DocumentImageHandler
    private let webView: WKWebView
    private var loading: CheckedContinuation<Void, Error>?

    init(folder: URL) {
        let handler = DocumentImageHandler()
        handler.folder = folder
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(handler, forURLScheme: PreviewTemplate.documentScheme)
        self.handler = handler
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 402, height: 600), configuration: configuration)
        super.init()
        webView.navigationDelegate = self
    }

    func load(_ html: String) async throws {
        let base = try #require(URL(string: "\(PreviewTemplate.documentScheme):///"))
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            loading = continuation
            webView.loadHTMLString(html, baseURL: base)
        }
    }

    /// "2x2" for the map, "0x0" for a broken image.
    func imageSize() async throws -> String? {
        try await webView.callAsyncJavaScript("""
            const image = document.images[0];
            if (!image.complete) {
                await new Promise(resolve => { image.onload = resolve; image.onerror = resolve; });
            }
            return image.naturalWidth + "x" + image.naturalHeight;
            """, contentWorld: .page) as? String
    }

    /// The bytes the page gets for the path, none when the request fails.
    func fetch(_ path: String) async throws -> Data {
        let bytes = try await webView.callAsyncJavaScript("""
            try {
                const response = await fetch(path);
                return Array.from(new Uint8Array(await response.arrayBuffer()));
            } catch {
                return [];
            }
            """, arguments: ["path": path], contentWorld: .page)
        return Data((bytes as? [NSNumber] ?? []).map(\.uint8Value))
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finishLoading(with: nil)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finishLoading(with: error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finishLoading(with: error)
    }

    private func finishLoading(with error: Error?) {
        if let error {
            loading?.resume(throwing: error)
        } else {
            loading?.resume()
        }
        loading = nil
    }
}
