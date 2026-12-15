import SwiftUI
import WebKit
import LaudaCore

/// The preview's web view, which takes no keyboard while its document is
/// locked. A document that opens locked in a window of its own would
/// otherwise have it: AppKit handed it to the first view that takes it, the
/// editor taking none (measured with a file Lauda isn't sure of, which
/// opens locked, ENCODING-01.3).
final class PreviewPageView: WKWebView {
    var takesKeyboard = true

    override var acceptsFirstResponder: Bool { takesKeyboard && super.acceptsFirstResponder }
}

/// Rendered-markdown preview: a WKWebView loaded once with a styled template,
/// then updated in place via JS (no flicker, scroll preserved). Markdown is
/// parsed off the main thread, one render at a time (renderNextIfIdle).
struct PreviewWebView: NSViewRepresentable {
    let markdown: String
    let baseURL: URL?
    @Binding var scrollSync: ScrollSync
    /// Whether this pane follows the editor's scrolling.
    let scrollsLinked: Bool
    /// Whether the page is taller than the pane, for the divider's chain.
    @Binding var scrollable: Bool
    let contentWidthRem: Double
    let actions: PreviewActions
    /// False while the document is locked (MarkdownDocument.Lock): the page
    /// takes neither the pointer nor the keyboard.
    var isInteractive = true

    @AppStorage(AppSettings.previewFontName) private var fontName: String
    @AppStorage(AppSettings.previewFontSize) private var fontSize: Double
    @AppStorage(AppSettings.previewLineHeight) private var lineHeight: Double
    @AppStorage(AppSettings.strictLineBreaks) private var strictLineBreaks: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    /// Where the app's preview script runs: its own content world, apart from
    /// the document's raw HTML, which shares the page but can't run script
    /// under the template's Content-Security-Policy.
    static let contentWorld = WKContentWorld.world(name: "LaudaPreview")
    /// What the page tells the app: where it is, and whether it has more
    /// than fits in it.
    static let messageNames = ["previewScrolled", "previewScrollable"]

    func makeNSView(context: Context) -> PreviewPageView {
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(context.coordinator.schemeHandler, forURLScheme: PreviewTemplate.documentScheme)
        let controller = configuration.userContentController
        controller.addUserScript(WKUserScript(
            source: PreviewTemplate.script,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true,
            in: Self.contentWorld
        ))
        for name in Self.messageNames {
            controller.add(context.coordinator, contentWorld: Self.contentWorld, name: name)
        }

        let webView = PreviewPageView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.underPageBackgroundColor = .textBackgroundColor
        webView.allowsMagnification = true

        context.coordinator.webView = webView
        context.coordinator.schemeHandler.baseDirectory = baseURL
        // Custom-scheme base: relative images resolve through the scheme
        // handler (scoped to the document's folder) instead of file access.
        webView.loadHTMLString(PreviewTemplate.html, baseURL: DocumentSchemeHandler.baseURL)
        return webView
    }

    func updateNSView(_ webView: PreviewPageView, context: Context) {
        let coordinator = context.coordinator
        webView.takesKeyboard = isInteractive
        coordinator.parent = self
        actions.coordinator = coordinator
        coordinator.schemeHandler.baseDirectory = baseURL
        coordinator.setStyle(fontFamily: FontOption.cssFamily(for: fontName), size: fontSize, lineHeight: lineHeight)
        coordinator.setContentWidth(contentWidthRem)
        coordinator.setInert(!isInteractive)
        coordinator.setMarkdown(markdown, strictLineBreaks: strictLineBreaks)
        coordinator.isLinked = scrollsLinked
        coordinator.syncScroll(scrollSync)
    }

    static func dismantleNSView(_ webView: PreviewPageView, coordinator: Coordinator) {
        for name in Self.messageNames {
            webView.configuration.userContentController.removeScriptMessageHandler(
                forName: name, contentWorld: Self.contentWorld)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: PreviewWebView?
        weak var webView: WKWebView?
        let schemeHandler = DocumentSchemeHandler()

        private var isReady = false
        private var lastMarkdown: String?
        private var lastStyle: (family: String, size: Double, lineHeight: Double)?
        private var lastScroll = ScrollSync()
        private var isRendering = false
        private var needsRender = false
        private var pendingContent: RenderedContent?

        // MARK: - Content

        private var lastStrictLineBreaks = AppSettings.strictLineBreaks.defaultValue

        func setMarkdown(_ markdown: String, strictLineBreaks: Bool) {
            // Toggling the setting must re-render even when the text is unchanged.
            guard markdown != lastMarkdown || strictLineBreaks != lastStrictLineBreaks else { return }
            lastMarkdown = markdown
            lastStrictLineBreaks = strictLineBreaks
            needsRender = true
            renderNextIfIdle()
        }

        /// Renders immediately — no debounce — but never stacks work: while a
        /// render/apply is in flight, newer text only marks it dirty, and the
        /// latest text renders as soon as the current one finishes. Under a
        /// typing burst this self-paces to whatever the machine sustains.
        private func renderNextIfIdle() {
            guard needsRender, !isRendering, let markdown = lastMarkdown else { return }
            let strictLineBreaks = lastStrictLineBreaks
            needsRender = false
            isRendering = true
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let content = HTMLRenderer.renderWithLines(markdown, strictLineBreaks: strictLineBreaks)
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.pushContent(content) {
                        self.isRendering = false
                        self.renderNextIfIdle()
                    }
                }
            }
        }

        private func pushContent(_ content: RenderedContent, completion: @escaping () -> Void) {
            guard let webView, isReady else {
                pendingContent = content
                completion()
                return
            }
            webView.callAsyncJavaScript(
                "setContent(html, lines, lineCount)",
                arguments: [
                    "html": content.html,
                    "lines": content.anchorLines,
                    "lineCount": content.lineCount,
                ],
                in: nil,
                in: PreviewWebView.contentWorld
            ) { [weak self] result in
                Self.logScriptFailure(result)
                self?.alignScrollAfterContentChange()
                completion()
            }
        }

        /// The app's script normally never fails; when it does, the page and
        /// the app disagree, which is worth a line in the log. The message
        /// comes from our own script, not from the document.
        private static func logScriptFailure(_ result: Result<Any, Error>) {
            guard case .failure(let error) = result else { return }
            let message = (error as NSError).userInfo["WKJavaScriptExceptionMessage"] as? String
                ?? error.localizedDescription
            Log.preview.error("Preview script failed: \(message, privacy: .public)")
        }

        // MARK: - Style

        func setStyle(fontFamily: String, size: Double, lineHeight: Double) {
            if let lastStyle, lastStyle == (fontFamily, size, lineHeight) { return }
            lastStyle = (fontFamily, size, lineHeight)
            guard let webView, isReady else { return }
            webView.callAsyncJavaScript(
                "setStyle(family, size, lineHeight)",
                arguments: ["family": fontFamily, "size": size, "lineHeight": lineHeight],
                in: nil,
                in: PreviewWebView.contentWorld
            ) { Self.logScriptFailure($0) }
        }

        // MARK: - Content width (preview-only mode levels)

        private var lastContentWidthRem: Double?

        func setContentWidth(_ rem: Double) {
            guard rem != lastContentWidthRem else { return }
            lastContentWidthRem = rem
            guard let webView, isReady else { return }
            webView.callAsyncJavaScript(
                "setContentWidth(rem)",
                arguments: ["rem": rem],
                in: nil,
                in: PreviewWebView.contentWorld
            ) { Self.logScriptFailure($0) }
        }

        private var isInert = false

        /// An inert page answers nothing: no clicks, no selection, and the
        /// arrow over its text, where WebKit would show the text cursor
        /// through the notice laid over a file in the Trash.
        func setInert(_ inert: Bool) {
            guard inert != isInert else { return }
            isInert = inert
            applyInert()
        }

        private func applyInert() {
            guard let webView, isReady else { return }
            webView.callAsyncJavaScript(
                "document.body.inert = inert",
                arguments: ["inert": isInert],
                in: nil,
                in: PreviewWebView.contentWorld
            ) { Self.logScriptFailure($0) }
        }

        // MARK: - Find in preview (⌘3 mode)

        func find(
            _ query: String,
            forward: Bool,
            restart: Bool,
            completion: @escaping (Int, Int) -> Void
        ) {
            guard let webView, isReady else {
                completion(0, 0)
                return
            }
            webView.callAsyncJavaScript(
                "return findRun(query, forward, restart)",
                arguments: ["query": query, "forward": forward, "restart": restart],
                in: nil,
                in: PreviewWebView.contentWorld
            ) { result in
                if case .success(let value) = result,
                   let counts = value as? [String: Any],
                   let current = (counts["current"] as? NSNumber)?.intValue,
                   let total = (counts["total"] as? NSNumber)?.intValue {
                    completion(current, total)
                } else {
                    Self.logScriptFailure(result)
                    completion(0, 0)
                }
            }
        }

        func clearFind() {
            guard let webView, isReady else { return }
            webView.callAsyncJavaScript("findClear()", arguments: [:], in: nil, in: PreviewWebView.contentWorld) { Self.logScriptFailure($0) }
        }

        /// Gives the preview the keyboard, which is what scrolls it from
        /// there; false while it isn't in a window yet.
        func focus() -> Bool {
            guard let webView, let window = webView.window else { return false }
            return window.makeFirstResponder(webView)
        }

        // MARK: - Scroll sync (bidirectional)

        private var pendingScroll: ScrollSync?
        /// Whether this pane scrolls together with the editor.
        var isLinked = true

        /// Where the page is, as the shared position would say it: where
        /// the reader scrolled it, or the last position it was given. Nil
        /// before the page is up.
        var position: ScrollSync? {
            guard isReady else { return nil }
            var here = lastScroll
            here.source = .preview
            return here
        }

        func syncScroll(_ sync: ScrollSync) {
            // Template (or content) not loaded yet, e.g. this pane was just
            // (re)created by a view-mode switch. Remember the position and
            // apply it once the content lands, whichever pane scrolled last.
            guard isReady else {
                pendingScroll = sync
                return
            }
            // Track preview-sourced positions so a later editor push compares
            // against where the preview actually is, then follow the editor
            // while the panes scroll together, and a jump always.
            if sync.source == .preview {
                lastScroll = sync
                return
            }
            guard sync.movesPreview(linked: isLinked), sync.differs(from: lastScroll) else { return }
            lastScroll = sync
            applyScroll(sync)
        }

        /// Runs after each content push: applies a position that arrived
        /// before the page was ready, or re-aligns to the last one, since
        /// edits shift where each source line sits in the preview.
        private func alignScrollAfterContentChange() {
            if let pending = pendingScroll {
                pendingScroll = nil
                lastScroll = pending
            }
            applyScroll(lastScroll)
        }

        /// The position as the script reads it. A line the leader can't name
        /// is null there, not a zero: zero is the first line, and the script
        /// tells the two apart to decide whether to align by line at all.
        static func scrollArguments(for sync: ScrollSync) -> [String: Any] {
            [
                "line": sync.line.map(NSNumber.init(value:)) ?? NSNull(),
                "endLine": sync.endLine.map(NSNumber.init(value:)) ?? NSNull(),
                "fraction": Double(sync.fraction),
                "toEndDistance": sync.toEndDistance,
                "convergence": ScrollSync.endConvergence,
            ]
        }

        private func applyScroll(_ sync: ScrollSync) {
            guard let webView, isReady else { return }
            webView.callAsyncJavaScript(
                "setScrollPosition(at)",
                arguments: ["at": Self.scrollArguments(for: sync)],
                in: nil,
                in: PreviewWebView.contentWorld
            ) { Self.logScriptFailure($0) }
        }

        // MARK: - WKScriptMessageHandler (preview → editor)

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            if message.name == "previewScrollable" {
                if let scrollable = message.body as? Bool {
                    parent?.scrollable = scrollable
                }
                return
            }
            guard message.name == "previewScrolled",
                  let values = message.body as? [String: Any],
                  let fraction = (values["fraction"] as? NSNumber)?.doubleValue,
                  let toEndDistance = (values["toEndDistance"] as? NSNumber)?.doubleValue else { return }
            let sync = ScrollSync(
                line: (values["line"] as? NSNumber)?.doubleValue,
                fraction: CGFloat(min(max(fraction, 0), 1)),
                endLine: (values["endLine"] as? NSNumber)?.doubleValue,
                toEndDistance: max(toEndDistance, 0),
                source: .preview
            )
            lastScroll = sync
            parent?.scrollSync = sync
        }

        // MARK: - WKNavigationDelegate

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isReady = true
            if let style = lastStyle {
                lastStyle = nil
                setStyle(fontFamily: style.family, size: style.size, lineHeight: style.lineHeight)
            }
            if let widthRem = lastContentWidthRem {
                lastContentWidthRem = nil
                setContentWidth(widthRem)
            }
            if isInert {
                applyInert()
            }
            if let content = pendingContent {
                pendingContent = nil
                pushContent(content) { [weak self] in
                    self?.renderNextIfIdle()
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            // Subframes (iframe embeds) load inside the preview.
            guard navigationAction.targetFrame?.isMainFrame ?? true else {
                decisionHandler(.allow)
                return
            }
            // Real link clicks open in the browser.
            if navigationAction.navigationType == .linkActivated {
                if let url = navigationAction.request.url,
                   let scheme = url.scheme?.lowercased(),
                   ExternalLinks.allowedSchemes.contains(scheme) {
                    NSWorkspace.shared.open(url)
                }
                decisionHandler(.cancel)
                return
            }
            // Otherwise only the initial template load may navigate the main
            // frame (blocks JS/meta redirects from raw HTML in the document).
            decisionHandler(isReady ? .cancel : .allow)
        }
    }
}
