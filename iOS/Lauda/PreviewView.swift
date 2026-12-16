import SwiftUI
import WebKit
import LaudaCore

/// The page, from the same template, stylesheet and script as the Mac's
/// preview: loaded once, then updated in place, with the Markdown parsed off
/// the main thread, one render at a time.
struct PreviewView: UIViewRepresentable {
    let markdown: String
    /// False while the editor takes the whole screen: the page waits, and
    /// renders the latest text when it shows again.
    let isShown: Bool
    let jump: OutlineJump?

    /// Where the preview script runs, apart from the document's raw HTML,
    /// as on the Mac.
    static let contentWorld = WKContentWorld.world(name: "LaudaPreview")
    /// What the page tells the Mac app. The iPhone has no scroll sync yet,
    /// but the script posts them, so someone has to listen.
    static let messageNames = ["previewScrolled", "previewScrollable"]

    /// The phone's margins: the Mac's 2.75rem at each side leaves too short
    /// a line on a 390-point screen. The page also fills the pane when the
    /// text is short, and WebKit doesn't enlarge the text when the phone
    /// turns sideways.
    static let phoneStyle = """
    const style = document.createElement("style");
    style.textContent = "html { -webkit-text-size-adjust: 100%; } body { min-height: 100vh; } article { padding: 1.5rem 1.25rem 4rem; }";
    document.head.appendChild(style);
    """

    /// The page's background (`--bg` in preview.css), behind it as well, so
    /// pulling past the top or the bottom shows the same colour. The editor
    /// takes it too.
    static let pageBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x1E / 255, green: 0x1E / 255, blue: 0x21 / 255, alpha: 1)
            : .white
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.dataDetectorTypes = []
        let controller = configuration.userContentController
        for source in [PreviewTemplate.script, Self.phoneStyle] {
            controller.addUserScript(WKUserScript(
                source: source,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true,
                in: Self.contentWorld
            ))
        }
        for name in Self.messageNames {
            controller.add(context.coordinator, contentWorld: Self.contentWorld, name: name)
        }

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = Self.pageBackground
        webView.scrollView.backgroundColor = Self.pageBackground
        webView.underPageBackgroundColor = Self.pageBackground
        context.coordinator.webView = webView
        webView.loadHTMLString(PreviewTemplate.html, baseURL: URL(string: "\(PreviewTemplate.documentScheme):///"))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let coordinator = context.coordinator
        guard isShown else { return }
        coordinator.setMarkdown(markdown)
        if let jump, jump != coordinator.lastJump {
            coordinator.lastJump = jump
            coordinator.scroll(to: jump)
        }
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        for name in messageNames {
            webView.configuration.userContentController.removeScriptMessageHandler(forName: name, contentWorld: contentWorld)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        weak var webView: WKWebView?
        var lastJump: OutlineJump?

        private var isReady = false
        private var lastMarkdown: String?
        private var isRendering = false
        private var needsRender = false
        private var pendingContent: RenderedContent?
        private var pendingJump: OutlineJump?

        func setMarkdown(_ markdown: String) {
            guard markdown != lastMarkdown else { return }
            lastMarkdown = markdown
            needsRender = true
            renderNextIfIdle()
        }

        /// Renders right away but never stacks work: while one render is in
        /// flight, newer text only marks it dirty, as on the Mac.
        private func renderNextIfIdle() {
            guard needsRender, !isRendering, let markdown = lastMarkdown else { return }
            needsRender = false
            isRendering = true
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let content = HTMLRenderer.renderWithLines(markdown)
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.push(content) {
                        self.isRendering = false
                        self.renderNextIfIdle()
                    }
                }
            }
        }

        private func push(_ content: RenderedContent, completion: @escaping () -> Void) {
            guard let webView, isReady else {
                pendingContent = content
                completion()
                return
            }
            webView.callAsyncJavaScript(
                "setContent(html, lines, lineCount)",
                arguments: ["html": content.html, "lines": content.anchorLines, "lineCount": content.lineCount],
                in: nil,
                in: PreviewView.contentWorld
            ) { [weak self] result in
                Self.logScriptFailure(result)
                if let jump = self?.pendingJump {
                    self?.pendingJump = nil
                    self?.scroll(to: jump)
                }
                completion()
            }
        }

        /// Puts the heading's line at the top of the page, the way the Mac's
        /// outline does.
        func scroll(to jump: OutlineJump) {
            guard let webView, isReady, pendingContent == nil else {
                pendingJump = jump
                return
            }
            let sync = ScrollSync(
                line: Double(jump.line),
                fraction: CGFloat(jump.line) / CGFloat(max(jump.lineCount, 1)),
                source: .navigation
            )
            let at: [String: Any] = [
                "line": sync.line.map(NSNumber.init(value:)) ?? NSNull(),
                "endLine": NSNull(),
                "fraction": Double(sync.fraction),
                "toEndDistance": sync.toEndDistance,
                "convergence": ScrollSync.endConvergence,
            ]
            webView.callAsyncJavaScript("setScrollPosition(at)", arguments: ["at": at], in: nil, in: PreviewView.contentWorld) {
                Self.logScriptFailure($0)
            }
        }

        private static func logScriptFailure(_ result: Result<Any, Error>) {
            if case .failure(let error) = result {
                Log.preview.error("Preview script failed: \(error.localizedDescription, privacy: .public)")
            }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {}

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isReady = true
            webView.callAsyncJavaScript(
                "setStyle(family, size, lineHeight)",
                arguments: ["family": #"-apple-system, "Helvetica Neue", sans-serif"#, "size": 17, "lineHeight": 1.6],
                in: nil,
                in: PreviewView.contentWorld
            ) { Self.logScriptFailure($0) }
            if let content = pendingContent {
                pendingContent = nil
                push(content) { [weak self] in
                    self?.renderNextIfIdle()
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            // Embeds (iframes) load inside the page.
            guard navigationAction.targetFrame?.isMainFrame ?? true else {
                decisionHandler(.allow)
                return
            }
            // A tapped link opens in Safari or Mail.
            if navigationAction.navigationType == .linkActivated {
                if let url = navigationAction.request.url,
                   let scheme = url.scheme?.lowercased(),
                   ExternalLinks.allowedSchemes.contains(scheme) {
                    UIApplication.shared.open(url)
                }
                decisionHandler(.cancel)
                return
            }
            // Only the template's own load moves the page: the document's raw
            // HTML can't redirect it.
            decisionHandler(isReady ? .cancel : .allow)
        }
    }
}
