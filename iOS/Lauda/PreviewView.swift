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
    /// The scroll position shared with the editor; nil where the page is
    /// shown alone, as in the list's preview.
    var link: ScrollLink? = nil
    /// From the pane's edge to the text: wider where both panes show.
    let sideMargin: CGFloat
    /// The document's folder, where its images are read from by their
    /// relative path (IPHONE-04).
    let folder: URL?
    /// Set where the page is only a look at the document, as in the list's
    /// preview: a tap anywhere, a link too, calls it instead of following
    /// the link (LIBRARY-03.3). Dragging still scrolls.
    var onTap: (() -> Void)? = nil
    /// Told whether the page has more than fits in the pane, which is when
    /// the chain between the panes has something to part (IPHONE-10).
    var onScrollable: ((Bool) -> Void)? = nil

    /// Where the preview script runs, apart from the document's raw HTML,
    /// as on the Mac.
    static let contentWorld = WKContentWorld.world(name: "LaudaPreview")
    /// What the page tells the app: where it is, and whether it has more
    /// than fits in it.
    static let messageNames = ["previewScrolled", "previewScrollable"]

    /// The page as the design handoff draws it on the phone, over the Mac's
    /// stylesheet, which stays as it is: the handoff's colours, smaller
    /// headings (smaller still in a narrow pane), rounder code and
    /// underlined links. The side margin comes from the screen (`--side`),
    /// since the Mac's 2.75rem leaves too short a line on a phone. The page
    /// also fills the pane when the text is short, and WebKit doesn't
    /// enlarge the text when the phone turns sideways.
    static let phoneStyle: String = {
        let colors: [(String, PaletteColor)] = [
            ("--bg", Palette.bg), ("--fg", Palette.ink), ("--muted", Palette.muted), ("--faint", Palette.muted),
            ("--rule-strong", Palette.line), ("--rule-soft", Palette.line), ("--border", Palette.line),
            ("--code-bg", Palette.chip), ("--code-border", Palette.line), ("--code-block", Palette.codeBlock),
            ("--link", Palette.link), ("--quote-border", Palette.quoteBar),
        ]
        func variables(dark: Bool) -> String {
            colors.map { "\($0.0): \($0.1.css(dark: dark));" }.joined(separator: " ")
        }
        let css = """
        html { -webkit-text-size-adjust: 100%; }
        :root { \(variables(dark: false)) }
        @media (prefers-color-scheme: dark) { :root { \(variables(dark: true)) } }
        body { min-height: 100vh; }
        article { padding: 1.5rem var(--side, 22px) 4rem; }
        h1 { font-size: 26px; margin: 1.1em 0 0.6em; }
        article > :first-child { margin-top: 0; }
        h2 { font-size: 20px; margin: 1.1em 0 0.55em; border-bottom-color: var(--rule-strong); }
        h3, h4, h5, h6 { margin: 1.1em 0 0.5em; }
        p { margin: 0.6em 0; }
        ul, ol { margin: 0.6em 0; }
        blockquote { margin: 0.8em 0; padding: 0.1em 1em; }
        pre { margin: 0.8em 0; }
        @media (max-width: 335px) { h1 { font-size: 24px; } h2 { font-size: 19px; } }
        a { text-decoration: underline; }
        code { font-size: 14px; border-radius: 6px; }
        pre { background: var(--code-block); border-radius: 10px; line-height: 22px; }
        pre code { font-size: 14px; }
        """
        return "const style = document.createElement(\"style\"); style.textContent = `\(css)`; document.head.appendChild(style);"
    }()

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.dataDetectorTypes = []
        configuration.setURLSchemeHandler(context.coordinator.images, forURLScheme: PreviewTemplate.documentScheme)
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
        if onTap != nil {
            let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped))
            tap.delegate = context.coordinator
            webView.addGestureRecognizer(tap)
        }
        webView.isOpaque = false
        // Behind the page as well, so pulling past the top or the bottom
        // shows the same colour.
        webView.backgroundColor = Palette.bg.uiColor
        webView.scrollView.backgroundColor = Palette.bg.uiColor
        webView.underPageBackgroundColor = Palette.bg.uiColor
        context.coordinator.webView = webView
        context.coordinator.link = link
        if let link {
            // A page made again, as the fold makes it when the phone bends,
            // starts where the panes were.
            context.coordinator.follow(link.position)
            link.movePreview = { [weak coordinator = context.coordinator] sync in coordinator?.follow(sync) }
            link.previewPosition = { [weak coordinator = context.coordinator] in coordinator?.position }
        }
        webView.loadHTMLString(PreviewTemplate.html, baseURL: URL(string: "\(PreviewTemplate.documentScheme):///"))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onTap = onTap
        coordinator.onScrollable = onScrollable
        coordinator.images.folder = folder
        coordinator.setSideMargin(sideMargin)
        coordinator.isShown = isShown
        guard isShown else { return }
        coordinator.setMarkdown(markdown)
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        for name in messageNames {
            webView.configuration.userContentController.removeScriptMessageHandler(forName: name, contentWorld: contentWorld)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler, UIGestureRecognizerDelegate {
        weak var webView: WKWebView?
        var onTap: (() -> Void)?
        var onScrollable: ((Bool) -> Void)?
        weak var link: ScrollLink?
        /// A hidden page never leads the editor.
        var isShown = true
        let images = DocumentImageHandler()

        @objc func tapped() {
            onTap?()
        }

        /// The page's own taps (on a link) still happen, and are turned
        /// down in the navigation policy.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }

        private var isReady = false
        private var lastMarkdown: String?
        private var isRendering = false
        private var needsRender = false
        private var pendingContent: RenderedContent?
        /// Where the page goes: where the reader scrolled it, or the last
        /// position it was given, kept across new content.
        private var lastScroll = ScrollSync()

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
                // Edits move where each source line sits on the page: back
                // to its line, as on the Mac.
                if let self { self.applyScroll(self.lastScroll) }
                completion()
            }
        }

        /// Where the page is, as the shared position would say it: where the
        /// reader scrolled it, or the last position it was given. Nil before
        /// the page is up.
        var position: ScrollSync? {
            guard isReady else { return nil }
            var here = lastScroll
            here.source = .preview
            return here
        }

        /// Goes where the shared position says, or, before the page is up,
        /// as soon as its text is in.
        func follow(_ sync: ScrollSync) {
            lastScroll = sync
            applyScroll(sync)
        }

        private func applyScroll(_ sync: ScrollSync) {
            guard let webView, isReady else { return }
            webView.callAsyncJavaScript(
                "setScrollPosition(at)",
                arguments: ["at": sync.scriptArguments],
                in: nil,
                in: PreviewView.contentWorld
            ) { Self.logScriptFailure($0) }
        }

        private static func logScriptFailure(_ result: Result<Any, Error>) {
            if case .failure(let error) = result {
                Log.preview.error("Preview script failed: \(error.localizedDescription, privacy: .public)")
            }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "previewScrollable", let scrollable = message.body as? Bool {
                onScrollable?(scrollable)
                return
            }
            guard message.name == "previewScrolled", let sync = ScrollSync(previewMessage: message.body) else { return }
            lastScroll = sync
            if isShown {
                link?.publish(sync)
            }
        }

        private var sideMargin: CGFloat?

        func setSideMargin(_ margin: CGFloat) {
            guard margin != sideMargin else { return }
            sideMargin = margin
            guard isReady else { return }
            applySideMargin()
        }

        private func applySideMargin() {
            guard let webView, let sideMargin else { return }
            webView.callAsyncJavaScript(
                "document.documentElement.style.setProperty('--side', side)",
                arguments: ["side": "\(Int(sideMargin))px"],
                in: nil,
                in: PreviewView.contentWorld
            ) { Self.logScriptFailure($0) }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isReady = true
            applySideMargin()
            webView.callAsyncJavaScript(
                "setStyle(family, size, lineHeight)",
                arguments: ["family": #"-apple-system, "Helvetica Neue", sans-serif"#, "size": 16, "lineHeight": 1.5],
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
            // A tapped link opens in Safari or Mail, unless a tap on the
            // page means something else here.
            if navigationAction.navigationType == .linkActivated {
                if onTap == nil,
                   let url = navigationAction.request.url,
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
