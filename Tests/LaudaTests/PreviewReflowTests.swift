import AppKit
import Testing
import WebKit
@testable import Lauda
@testable import LaudaCore

/// The real preview page (template, stylesheet and script in its content
/// world), loaded in an offscreen web view the way the app loads it, with
/// the app's message handlers in place and nobody listening behind them.
@MainActor
private final class PreviewPage: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    let webView: WKWebView
    private let window: NSWindow
    private let schemeHandler = DocumentSchemeHandler()
    private var finished: CheckedContinuation<Void, Never>?

    init(width: CGFloat, height: CGFloat) {
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(schemeHandler, forURLScheme: PreviewTemplate.documentScheme)
        configuration.userContentController.addUserScript(WKUserScript(
            source: PreviewTemplate.script,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true,
            in: PreviewWebView.contentWorld
        ))
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: width, height: height), configuration: configuration)
        // The column's width animates, so the page has to run as if in view.
        webView.keepRunningOffscreen()
        window = NSWindow(
            contentRect: NSRect(x: -20_000, y: -20_000, width: width, height: height),
            styleMask: [.borderless], backing: .buffered, defer: false)
        super.init()
        for name in PreviewWebView.messageNames {
            configuration.userContentController.add(self, contentWorld: PreviewWebView.contentWorld, name: name)
        }
        window.contentView = webView
        window.orderFrontRegardless()
        webView.navigationDelegate = self
    }

    func load(markdown: String) async throws {
        await withCheckedContinuation { continuation in
            finished = continuation
            webView.loadHTMLString(PreviewTemplate.html, baseURL: DocumentSchemeHandler.baseURL)
        }
        let content = HTMLRenderer.renderWithLines(markdown)
        try await run("setContent(html, lines, lineCount)", [
            "html": content.html, "lines": content.anchorLines, "lineCount": content.lineCount,
        ])
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finished?.resume()
        finished = nil
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {}

    /// What switching view modes does to the preview pane.
    func resize(width: CGFloat) {
        let height = webView.frame.height
        window.setContentSize(NSSize(width: width, height: height))
        webView.frame = NSRect(x: 0, y: 0, width: width, height: height)
    }

    @discardableResult
    func run(_ script: String, _ arguments: [String: Any] = [:]) async throws -> Any? {
        try await webView.callAsyncJavaScript(script, arguments: arguments, contentWorld: PreviewWebView.contentWorld)
    }

    func number(_ script: String, _ arguments: [String: Any] = [:]) async throws -> Double {
        (try await run(script, arguments) as? NSNumber)?.doubleValue ?? .nan
    }

    /// Where the list item whose text starts with `text` sits, in points from
    /// the top of the viewport: the ground truth a synced line must land on.
    func offsetOfItem(startingWith text: String) async throws -> Double {
        try await number("""
            const item = Array.from(document.querySelectorAll("li"))
                .find((element) => element.textContent.startsWith(text));
            return item ? item.getBoundingClientRect().top : NaN;
            """, ["text": text])
    }

    /// The fractional source line at the top of the page.
    func topLine() async throws -> Double {
        try await number("return interpolate(lineAnchors(), window.scrollY, 1, 0)")
    }

    /// What following the editor does: the synced line goes to the top.
    func scroll(toLine line: Double) async throws {
        try await run("setScrollPosition(position(line, null, 0, 0, 1))", ["line": line])
    }

    /// Changes the column width the way nothing in the app does: without
    /// putting the page back, so the text drifts away from the synced line.
    func driftWithBareWidthChange(rem: Int) async throws {
        try await run("""
            document.documentElement.classList.add('reflowing');
            document.documentElement.style.setProperty('--article-max', rem + 'rem');
            document.body.getBoundingClientRect();
            document.documentElement.classList.remove('reflowing');
            """, ["rem": rem])
    }

    /// What the page shows on each frame it draws while the column's width
    /// eases, as the page itself sees it: the column's width and the top
    /// line. Read from the page rather than polled from here, since on a
    /// slow machine the polls could all land after the easing.
    func framesOnTheWay() async throws -> (easing: Bool, widths: [Double], lines: [Double]) {
        let frames = try await run("""
            const easing = widthIsEasing();
            return await new Promise((resolve) => {
                const widths = [];
                const lines = [];
                const sample = () => {
                    widths.push(document.querySelector('#content').getBoundingClientRect().width);
                    lines.push(interpolate(lineAnchors(), window.scrollY, 1, 0));
                    if (widthIsEasing()) requestAnimationFrame(sample);
                    else resolve({ easing, widths, lines });
                };
                requestAnimationFrame(sample);
            });
            """) as? [String: Any]
        return (
            frames?["easing"] as? Bool ?? false,
            (frames?["widths"] as? [NSNumber])?.map(\.doubleValue) ?? [],
            (frames?["lines"] as? [NSNumber])?.map(\.doubleValue) ?? []
        )
    }

    /// Polls until `condition` holds or two seconds pass; returns the last top line.
    func topLine(settlingWithin tolerance: Double, of target: Double) async throws -> Double {
        var line = try await topLine()
        for _ in 0..<40 where abs(line - target) >= tolerance {
            try await Task.sleep(for: .milliseconds(50))
            line = try await topLine()
        }
        return line
    }
}

/// Switching view modes resizes the preview pane, and the column width and
/// font settings reflow the text too; the synced line must stay at the top.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
struct PreviewReflowTests {
    /// 160 long paragraphs, one source line each with a blank line between:
    /// paragraph 80 starts on line 158.
    private static let markdown = (1...160).map { index in
        "Paragraph \(index). " + String(repeating: "The quick brown fox jumps over the lazy dog. ", count: 12)
    }.joined(separator: "\n\n")

    private func openPage(width: CGFloat = 1600) async throws -> PreviewPage {
        let page = PreviewPage(width: width, height: 700)
        try await page.load(markdown: Self.markdown)
        // The width the app gives a page as it arrives, set at once.
        try await page.run("setContentWidth(rem)", ["rem": 46])
        try await page.scroll(toLine: 158)
        return page
    }

    /// Guards the other tests: in this setup a reflow really moves the text.
    @Test func aBareWidthChangeLandsFarFromTheLine() async throws {
        let page = try await openPage()
        let before = try await page.topLine()
        try await page.driftWithBareWidthChange(rem: 90)
        let after = try await page.topLine()
        #expect(abs(before - 158) < 0.5, "setup: expected line 158 at the top, got \(before)")
        #expect(after - before > 20, "expected a jump like the reported one, got \(before) → \(after)")
    }

    @Test func wideningTheColumnKeepsTheSyncedLine() async throws {
        let page = try await openPage()
        try await page.run("setContentWidth(rem)", ["rem": 90])
        try await Task.sleep(for: .milliseconds(500))
        #expect(try await page.number("return document.querySelector('#content').getBoundingClientRect().width") > 1000,
                "the column really got wider")
        let later = try await page.topLine()
        #expect(abs(later - 158) < 0.5, "half a second later the top line is \(later)")
    }

    /// The column eases to its new width, and the synced line stays at the
    /// top all the way.
    @Test(.enabled(if: TestMachine.drawsWithMetal, "the page draws its frames through Metal"))
    func theColumnEasesAndTheSyncedLineStaysOnTheWay() async throws {
        let page = try await openPage()
        let width = "return document.querySelector('#content').getBoundingClientRect().width"
        // Reduce Motion takes the column's transition away (preview.css):
        // the width then changes at once, which the test below covers, and
        // there is no way to watch here.
        let duration = try await page.number("return parseFloat(getComputedStyle(document.querySelector('#content')).transitionDuration)")
        guard duration > 0 else {
            print("theColumnEases: the page has no transition here (Reduce Motion?), nothing to watch")
            return
        }
        let before = try await page.number(width)
        try await page.run("setContentWidth(rem)", ["rem": 90])
        let frames = try await page.framesOnTheWay()
        let after = try await page.number(width)
        #expect(frames.easing, "the width changed without easing")
        // A machine that draws frames on the way shows the column between
        // its widths on one of them.
        if frames.widths.count > 1 {
            #expect(frames.widths.contains { $0 > before + 1 && $0 < after - 1 }, "no width on the way: \(before) \(frames.widths) \(after)")
        }
        #expect(frames.lines.allSatisfy { abs($0 - 158) < 0.5 }, "the top line moved on the way: \(frames.lines)")
    }

    /// Every tab's preview gets a new width, and one out of view holds its
    /// transition and its frames until it is back in view: then the column
    /// eases, and the page follows it to the end.
    @Test(.enabled(if: TestMachine.drawsWithMetal, "the page draws its frames through Metal"))
    func aPageOutOfViewKeepsTheSyncedLineWhenBackInView() async throws {
        let page = try await openPage()
        page.webView.isHidden = true
        try await page.run("setContentWidth(rem)", ["rem": 90])
        try await Task.sleep(for: .milliseconds(500))
        page.webView.isHidden = false
        var lines: [Double] = []
        for _ in 0..<12 {
            try await Task.sleep(for: .milliseconds(50))
            lines.append(try await page.topLine())
        }
        #expect(try await page.number("return document.querySelector('#content').getBoundingClientRect().width") > 1000)
        #expect(lines.allSatisfy { abs($0 - 158) < 0.5 }, "back in view, the top line went \(lines)")
    }

    /// With no transition to follow (the stylesheet drops it when less
    /// motion is asked for), the width changes at once, the line kept.
    @Test func withoutATransitionTheWidthChangesAtOnce() async throws {
        let page = try await openPage()
        try await page.run("""
            const still = document.createElement('style');
            still.textContent = 'article { transition: none; }';
            document.head.appendChild(still);
            """)
        try await page.run("setContentWidth(rem)", ["rem": 90])
        #expect(try await page.number("return document.querySelector('#content').getBoundingClientRect().width") > 1000)
        #expect(abs(try await page.topLine() - 158) < 0.5)
    }

    @Test func changingTheFontSizeKeepsTheSyncedLine() async throws {
        let page = try await openPage()
        try await page.run("setStyle(family, size, lineHeight)", ["family": "Georgia, serif", "size": 24, "lineHeight": 1.8])
        #expect(abs(try await page.topLine() - 158) < 0.5)
    }

    /// Entering or leaving preview-only mode resizes the pane; the reported
    /// jumps came from this, not only from the column width.
    @Test(arguments: [700.0, 1200.0])
    func resizingThePaneKeepsTheSyncedLine(width: Double) async throws {
        let page = try await openPage(width: width == 700 ? 1600 : 700)
        page.resize(width: width)
        let line = try await page.topLine(settlingWithin: 0.5, of: 158)
        #expect(try await page.number("return window.innerWidth") == width, "the pane really resized")
        #expect(abs(line - 158) < 0.5, "after resizing to \(width) px the top line is \(line)")
    }

    /// The version this replaces kept whatever line was at the top when the
    /// width changed, even if the text had already drifted, and locked that in.
    @Test func aWidthChangeGoesBackToTheSyncedLineNotTheDriftedOne() async throws {
        let page = try await openPage()
        try await page.driftWithBareWidthChange(rem: 90)
        let drifted = try await page.topLine()
        #expect(abs(drifted - 158) > 20, "setup: the text drifted (\(drifted))")
        try await page.run("setContentWidth(rem)", ["rem": 66])
        let after = try await page.topLine(settlingWithin: 0.5, of: 158)
        #expect(abs(after - 158) < 0.5, "expected the synced line 158, got \(after)")
    }

    /// Editing at the end of a document keeps both panes at their ends.
    @Test func aPageFollowingAnEditorAtItsEndStaysAtTheEnd() async throws {
        let page = try await openPage()
        try await page.run("setScrollPosition(position(300, 300, 1, 0, 60))")
        try await page.run("setContentWidth(rem)", ["rem": 90])
        try await Task.sleep(for: .milliseconds(500))
        let offset = try await page.number("return window.scrollY")
        let max = try await page.number("return maxScroll()")
        #expect(max > 0)
        #expect(abs(offset - max) < 1, "scrollY \(offset) of \(max)")
    }
}

/// A document shaped like the ones that drift: hundreds of source lines under
/// a handful of top-level blocks. Anchoring only those blocks left the preview
/// interpolating by line number across a whole list, which lands wide of the
/// mark when the items wrap into very different heights.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
struct PreviewListAnchorTests {
    /// 200 items on consecutive lines after a heading and a blank line, so
    /// item N starts on source line N + 1. Every fifth one is long enough to
    /// wrap several times, and the narrower the page the more it wraps.
    private static let markdown = "# List\n\n" + (1...200).map { index in
        "\(index). Item \(index). " + String(repeating: "palavra ", count: index % 5 == 0 ? 60 : 3)
    }.joined(separator: "\n")

    private func openPage(width: CGFloat) async throws -> PreviewPage {
        let page = PreviewPage(width: width, height: 700)
        try await page.load(markdown: Self.markdown)
        return page
    }

    /// The synced line has to land on the item that starts it, at any width:
    /// the window size is the user's, not something the sync can assume.
    @Test(arguments: [1600.0, 900.0, 640.0])
    func aSyncedLineLandsOnItsItem(width: Double) async throws {
        let page = try await openPage(width: width)
        try await page.scroll(toLine: 121)
        let offset = try await page.offsetOfItem(startingWith: "Item 120.")
        #expect(abs(offset) < 8, "at \(width) px wide, item 120 sits \(offset) px from the top")
    }

    /// Resizing the pane re-measures every anchor, so the line stays put.
    @Test func narrowingThePaneKeepsTheSyncedLineOnItsItem() async throws {
        let page = try await openPage(width: 1600)
        try await page.scroll(toLine: 121)
        page.resize(width: 640)
        _ = try await page.topLine(settlingWithin: 0.5, of: 121)
        let offset = try await page.offsetOfItem(startingWith: "Item 120.")
        #expect(abs(offset) < 8, "after narrowing, item 120 sits \(offset) px from the top")
    }

    /// Measuring walks every item and reads its position, and a scroll event
    /// asks for the anchors: reading them again costs nothing until the text
    /// moves, or a long list makes every scroll event expensive.
    @Test func theAnchorsAreMeasuredOnceUntilTheTextMoves() async throws {
        let page = try await openPage(width: 900)
        try await page.run("""
            window.__measures = 0;
            const measured = measureLineAnchors;
            globalThis.measureLineAnchors = function () {
                window.__measures += 1;
                return measured.apply(null, arguments);
            };
            """)

        for line in [10.0, 40.0, 80.0, 120.0] {
            try await page.scroll(toLine: line)
        }
        let afterScrolls = try await page.number("return window.__measures")
        #expect(afterScrolls == 1, "measured \(afterScrolls) times")

        // New text moves them, and the next read measures again.
        let content = HTMLRenderer.renderWithLines(Self.markdown + "\n\nAnd a last paragraph.")
        try await page.run("setContent(html, lines, lineCount)", [
            "html": content.html, "lines": content.anchorLines, "lineCount": content.lineCount,
        ])
        try await page.scroll(toLine: 10)
        let afterNewText = try await page.number("return window.__measures")
        #expect(afterNewText == 2, "measured \(afterNewText) times")
    }

    /// A line the leader can't name reaches the script as null, never as a
    /// zero, which is the first line and means "align by line".
    @Test func aPositionWithoutALineSendsNull() {
        let withoutLine = ScrollSync(line: nil, fraction: 0.5, endLine: nil, toEndDistance: 0, source: .editor)
        let arguments = PreviewWebView.Coordinator.scrollArguments(for: withoutLine)
        #expect(arguments["line"] is NSNull)
        #expect(arguments["endLine"] is NSNull)
        #expect((arguments["fraction"] as? Double) == 0.5)

        let withLine = ScrollSync(line: 12, fraction: 0.5, endLine: 40, toEndDistance: 3, source: .editor)
        let named = PreviewWebView.Coordinator.scrollArguments(for: withLine)
        #expect((named["line"] as? NSNumber)?.doubleValue == 12)
        #expect((named["endLine"] as? NSNumber)?.doubleValue == 40)
    }

    /// The page reads it and puts itself where it says, without the pane
    /// having to be measured first.
    @Test func aPositionWithoutALineFallsBackToTheFraction() async throws {
        let page = try await openPage(width: 900)
        try await page.run("setScrollPosition(at)", ["at": [
            "line": NSNull(), "endLine": NSNull(), "fraction": 0.5, "toEndDistance": 0, "convergence": 1,
        ] as [String: Any]])
        let scrolled = try await page.number("return window.scrollY / Math.max(maxScroll(), 1)")
        #expect(abs(scrolled - 0.5) < 0.02, "landed at \(scrolled) of the page")
    }

    @Test func everyItemIsAnAnchor() async throws {
        let page = try await openPage(width: 900)
        // The padding above the text, the heading, the list, its 200 items
        // (the first shares the list's line) and the document's end.
        #expect(try await page.number("return lineAnchors().length") == 203)
    }
}

/// An element the document names after a method of the page's takes that
/// method's place on `document` (an <img name="createElement"> hides the
/// method), in the script's own world too, since the name is the DOM's.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct PreviewScriptTests {
    @Test func elementsNamedLikeThePagesMethodsLeaveThePreviewWorking() async throws {
        let page = PreviewPage(width: 900, height: 700)
        try await page.load(markdown: "<img name=\"createElement\" alt=\"\"><form name=\"getElementById\"></form>\n\n# Title\n")
        let next = HTMLRenderer.renderWithLines("# Title\n\nStill updating\n")
        try await page.run("setContent(html, lines, lineCount)", [
            "html": next.html, "lines": next.anchorLines, "lineCount": next.lineCount,
        ])
        let text = try await page.run("return document.querySelector('#content p')?.textContent ?? ''") as? String
        #expect(text == "Still updating")
    }
}
