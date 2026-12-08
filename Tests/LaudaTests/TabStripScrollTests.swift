import AppKit
import Testing
@testable import Lauda

extension TabStripScroll {
    func showsWhole(tab index: Int) -> Bool {
        guard scrolls else { return true }
        let span = span(ofTab: index)
        return span.lowerBound >= offset && span.upperBound <= offset + width
    }
}

private enum Row {
    static let eightTabs = end(of: 8)

    static func tab(_ number: Int) -> Int { number - 1 }

    static func start(of number: Int) -> CGFloat {
        CGFloat(number - 1) * (TabStripScroll.minTabWidth + TabStripScroll.spacing)
    }

    static func end(of number: Int) -> CGFloat { start(of: number) + TabStripScroll.minTabWidth }
}

@Suite struct TabStripScrollTests {
    private func stripShowing(_ number: Int, among count: Int = 20, width: CGFloat = Row.eightTabs) -> TabStripScroll {
        var strip = TabStripScroll(width: width, count: count)
        strip.show(Row.tab(number), among: count)
        return strip
    }

    private func offset(after turn: WheelTurn) -> CGFloat {
        var strip = TabStripScroll(width: Row.eightTabs, count: 20)
        strip.scroll(by: 600)
        strip.scroll(by: TabStripScroll.distance(of: turn))
        return strip.offset
    }

    @Test("TABS-01.1 twenty tabs that don't fit at their least width scroll all the way to 20.md")
    func twentyTabsScrollAllTheWayToTheLastOne() {
        var strip = TabStripScroll(width: Row.eightTabs, count: 20)

        #expect(strip.scrolls)
        #expect(strip.offset == 0)
        #expect(strip.showsWhole(tab: Row.tab(1)))
        #expect(!strip.showsWhole(tab: Row.tab(9)))
        #expect(!strip.showsWhole(tab: Row.tab(20)))

        strip.scroll(by: 10_000)

        #expect(strip.offset == Row.end(of: 20) - Row.eightTabs)
        #expect(strip.showsWhole(tab: Row.tab(20)))
    }

    @Test("TABS-01.1 every tab keeps its least width and each one can be brought whole into view")
    func everyTabKeepsItsLeastWidthAndCanBeBroughtIntoView() {
        #expect(TabStripScroll(width: Row.eightTabs, count: 20).rowWidth == Row.end(of: 20))
        for number in 1...20 {
            let strip = stripShowing(number)
            let span = strip.span(ofTab: Row.tab(number))

            #expect(span.upperBound - span.lowerBound == TabStripScroll.minTabWidth)
            #expect(strip.showsWhole(tab: Row.tab(number)))
        }
    }

    @Test("TABS-01.1 tabs that fit don't scroll")
    func tabsThatFitDontScroll() {
        var strip = TabStripScroll(width: Row.eightTabs, count: 8)

        strip.scroll(by: 300)

        #expect(!strip.scrolls)
        #expect(strip.maxOffset == 0)
        #expect(strip.offset == 0)
        #expect((1...8).allSatisfy { strip.showsWhole(tab: Row.tab($0)) })
        #expect(TabStripScroll(width: Row.eightTabs, count: 9).scrolls)
    }

    @Test("TABS-01.1 closing tabs or widening the strip until they all fit stops the scrolling and shows them all")
    func closingOrWideningUntilTheyFitStopsTheScrolling() {
        var closing = stripShowing(20)
        for count in stride(from: 19, through: 8, by: -1) {
            closing.show(Row.tab(count), among: count)
        }

        #expect(!closing.scrolls)
        #expect(closing.offset == 0)
        #expect((1...8).allSatisfy { closing.showsWhole(tab: Row.tab($0)) })

        var widening = stripShowing(20)
        widening.resize(to: Row.end(of: 20), keepingInView: Row.tab(20))

        #expect(!widening.scrolls)
        #expect(widening.offset == 0)
        #expect((1...20).allSatisfy { widening.showsWhole(tab: Row.tab($0)) })
    }

    @Test("TABS-01.2 09.md, out of view, comes whole into view when it becomes the active tab")
    func theNextTabOutOfViewComesWholeIntoView() {
        var strip = stripShowing(8)
        #expect(!strip.showsWhole(tab: Row.tab(9)))

        strip.show(Row.tab(9), among: 20)

        #expect(strip.showsWhole(tab: Row.tab(9)))
    }

    @Test("TABS-01.2 09.md, cut at the strip's edge, comes whole into view when clicked")
    func aTabCutAtTheEdgeComesWholeIntoView() {
        var strip = stripShowing(3, width: Row.end(of: 9) - 60)
        #expect(strip.offset == 0)
        #expect(Row.start(of: 9) < strip.width)
        #expect(!strip.showsWhole(tab: Row.tab(9)))

        strip.show(Row.tab(9), among: 20)

        #expect(strip.showsWhole(tab: Row.tab(9)))
    }

    @Test("TABS-01.2 a tab opened or created at the end comes whole into view")
    func aTabOpenedAtTheEndComesWholeIntoView() {
        var strip = stripShowing(3)

        strip.show(Row.tab(21), among: 21)

        #expect(strip.count == 21)
        #expect(strip.showsWhole(tab: Row.tab(21)))
    }

    @Test("TABS-01.2 the tab that takes over from a closed active tab comes whole into view")
    func theTabThatTakesOverFromAClosedOneComesWholeIntoView() {
        var middle = stripShowing(3)
        middle.scroll(by: 10_000)

        middle.show(Row.tab(3), among: 19)

        #expect(middle.showsWhole(tab: Row.tab(3)))

        var last = stripShowing(20)

        last.show(Row.tab(19), among: 19)

        #expect(last.showsWhole(tab: Row.tab(19)))
        #expect(last.offset <= last.maxOffset)
    }

    @Test("TABS-01.3 20.md, at the strip's right edge, stays whole when the strip gets narrower or wider")
    func theLastTabStaysWholeWhenTheStripChangesWidth() {
        var strip = stripShowing(20)

        strip.resize(to: Row.eightTabs - 200, keepingInView: Row.tab(20))

        #expect(strip.showsWhole(tab: Row.tab(20)))
        #expect(strip.offset <= strip.maxOffset)

        strip.resize(to: Row.eightTabs + 500, keepingInView: Row.tab(20))

        #expect(strip.scrolls)
        #expect(strip.showsWhole(tab: Row.tab(20)))
        #expect(strip.offset <= strip.maxOffset)
    }

    @Test("TABS-01.3 03.md stays whole when 01.md and 02.md close")
    func theActiveTabStaysWholeWhenTheTabsBeforeItClose() {
        var strip = stripShowing(20)
        strip.show(Row.tab(3), among: 20)
        #expect(strip.offset > 0)

        strip.show(Row.tab(2), among: 19)
        strip.show(Row.tab(1), among: 18)

        #expect(strip.showsWhole(tab: Row.tab(1)))
    }

    @Test("TABS-02.1 rolling down, by wheel or trackpad, moves the strip toward 20.md, and up toward 01.md")
    func rollingDownMovesTowardTheLastTabAndUpTowardTheFirst() {
        #expect(offset(after: WheelTurn(deltaX: 0, deltaY: -1, isPrecise: false)) > 600)
        #expect(offset(after: WheelTurn(deltaX: 0, deltaY: 1, isPrecise: false)) < 600)
        #expect(offset(after: WheelTurn(deltaX: 0, deltaY: -8, isPrecise: true)) > 600)
        #expect(offset(after: WheelTurn(deltaX: 0, deltaY: 8, isPrecise: true)) < 600)
    }

    @Test("TABS-02.1 a sideways swipe on the trackpad moves the strip the way the swipe goes")
    func aSidewaysSwipeMovesTheStripTheWayItGoes() {
        #expect(offset(after: WheelTurn(deltaX: -8, deltaY: 0, isPrecise: true)) > 600)
        #expect(offset(after: WheelTurn(deltaX: 8, deltaY: 0, isPrecise: true)) < 600)
    }

    @Test("TABS-02.1 the strip stops at 20.md and at 01.md")
    func theStripStopsAtTheLastTabAndAtTheFirst() {
        let down = TabStripScroll.distance(of: WheelTurn(deltaX: 0, deltaY: -1, isPrecise: false))
        let up = TabStripScroll.distance(of: WheelTurn(deltaX: 0, deltaY: 1, isPrecise: false))
        var strip = TabStripScroll(width: Row.eightTabs, count: 20)

        strip.scroll(by: 10_000)
        strip.scroll(by: down)

        #expect(strip.offset == strip.maxOffset)
        #expect(strip.showsWhole(tab: Row.tab(20)))

        strip.scroll(by: -10_000)
        strip.scroll(by: up)

        #expect(strip.offset == 0)
    }

    @Test("TABS-02.1 with every tab in place the wheel moves nothing")
    func withEveryTabInPlaceTheWheelMovesNothing() {
        var strip = TabStripScroll(width: Row.eightTabs, count: 8)

        strip.scroll(by: TabStripScroll.distance(of: WheelTurn(deltaX: 0, deltaY: -1, isPrecise: false)))
        strip.scroll(by: 500)

        #expect(strip.offset == 0)
    }

    @Test("TABS-02.2 scrolling by hand can leave the active tab out of view, until the next tab is chosen")
    func scrollingByHandCanLeaveTheActiveTabOutOfView() {
        var strip = stripShowing(3)

        strip.scroll(by: 10_000)

        #expect(strip.offset == strip.maxOffset)
        #expect(!strip.showsWhole(tab: Row.tab(3)))

        strip.show(Row.tab(4), among: 20)

        #expect(strip.showsWhole(tab: Row.tab(4)))
    }

    @Test("TABS-02.3 09.md, out of view on the right, stops at the strip's right edge")
    func aTabFromTheRightStopsAtTheRightEdge() {
        var strip = stripShowing(8)

        strip.show(Row.tab(9), among: 20)

        #expect(strip.offset == Row.end(of: 9) - Row.eightTabs)
    }

    @Test("TABS-02.3 03.md, out of view on the left, stops at the strip's left edge")
    func aTabFromTheLeftStopsAtTheLeftEdge() {
        var strip = stripShowing(20)

        strip.show(Row.tab(3), among: 20)

        #expect(strip.offset == Row.start(of: 3))
    }

    @Test("TABS-02.3 clicking 05.md, already whole in view, leaves the strip where it is")
    func aTabAlreadyWholeInViewLeavesTheStripWhereItIs() {
        var strip = stripShowing(8)
        strip.show(Row.tab(9), among: 20)
        let before = strip

        strip.show(Row.tab(5), among: 20)

        #expect(strip == before)
    }

    @Test("TABS-02.3 a narrower strip moves only as far as keeps the active tab whole, and not at all when it still is")
    func aNarrowerStripMovesOnlyAsFarAsNeeded() {
        var atTheEdge = stripShowing(8)

        atTheEdge.resize(to: Row.eightTabs - 100, keepingInView: Row.tab(8))

        #expect(atTheEdge.offset == 100)

        var wellInside = stripShowing(3)

        wellInside.resize(to: Row.eightTabs - 100, keepingInView: Row.tab(3))

        #expect(wellInside.offset == 0)
    }

    @Test("TABS-02.4 halfway along, the tab across each edge of the strip is cut there and the ones between are whole")
    func halfwayAlongTheTabsAcrossTheEdgesAreCut() {
        var strip = TabStripScroll(width: Row.eightTabs, count: 20)

        strip.scroll(by: Row.start(of: 8) + 60)

        #expect(!strip.showsWhole(tab: Row.tab(7)))
        #expect(!strip.showsWhole(tab: Row.tab(8)))
        #expect((9...15).allSatisfy { strip.showsWhole(tab: Row.tab($0)) })
        #expect(!strip.showsWhole(tab: Row.tab(16)))
        #expect(!strip.showsWhole(tab: Row.tab(17)))
    }

    /// Scrolled by hand to the end, with the active tab out of view on the
    /// left: a wider strip brings it back without going past the last tab.
    @Test("TABS-01.3 a wider strip brings back an active tab scrolled out on the left and stops at the last tab")
    func aWiderStripStopsAtTheLastTab() {
        var strip = stripShowing(12, width: 1000)
        strip.scroll(by: 10_000)
        #expect(!strip.showsWhole(tab: Row.tab(12)))

        strip.resize(to: 1200, keepingInView: Row.tab(12))

        #expect(strip.offset == strip.maxOffset)
        #expect(strip.showsWhole(tab: Row.tab(12)))
    }
}

extension OpenDocumentsSuites {
@MainActor
@Suite(.serialized)
struct TabStripScrollWorkspaceTests {
    private static let down = WheelTurn(deltaX: 0, deltaY: -1, isPrecise: false)

    @MainActor private struct Scene {
        let workspace: Workspace
        let tabs: [MarkdownDocument]
        let folder: URL

        var strip: TabStripScroll { workspace.tabStrip }

        var activeIsWhole: Bool {
            workspace.selectedIndex.map { strip.showsWhole(tab: $0) } ?? false
        }

        func tab(_ number: Int) -> MarkdownDocument { tabs[number - 1] }

        func open(_ name: String) throws -> MarkdownDocument {
            let url = folder.appendingPathComponent(name)
            try Data("# \(name)".utf8).write(to: url)
            let document = try MarkdownDocument(contentsOf: url, ofType: "net.daringfireball.markdown")
            workspace.add(document)
            return document
        }

        func close(_ document: MarkdownDocument) async {
            document.close()
            for _ in 0..<50 where !isGone(document) {
                try? await Task.sleep(for: .milliseconds(20))
            }
        }

        private func isGone(_ document: MarkdownDocument) -> Bool {
            !workspace.documents.contains { $0 === document } && strip.count == workspace.documents.count
        }
    }

    private func run(
        tabs count: Int = 20, width: CGFloat = Row.eightTabs, _ body: (Scene) async throws -> Void
    ) async throws {
        _ = NSApplication.shared
        let workspace = Workspace(defaults: TestDefaults(), showsWindow: false)
        MarkdownDocument.host = workspace
        defer { MarkdownDocument.host = nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lauda-tab-strip-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let opener = Scene(workspace: workspace, tabs: [], folder: folder)
        var tabs: [MarkdownDocument] = []
        for number in 1...count {
            tabs.append(try opener.open(String(format: "%02d.md", number)))
        }
        let scene = Scene(workspace: workspace, tabs: tabs, folder: folder)
        workspace.select(scene.tab(3))
        workspace.tabStripResized(to: width)
        #expect(scene.strip.width == width)
        #expect(scene.strip.offset == 0)
        try await body(scene)
    }

    @Test("TABS-01.1 twenty tabs scroll, and a strip wide enough or tabs closed until the rest fit stop the scrolling")
    func twentyTabsScrollUntilTheyFit() async throws {
        try await run { scene in
            #expect(scene.strip.count == 20)
            #expect(scene.strip.scrolls)

            scene.workspace.tabStripResized(to: Row.end(of: 20))

            #expect(!scene.strip.scrolls)
            #expect(scene.strip.offset == 0)

            scene.workspace.tabStripResized(to: Row.eightTabs)
            scene.workspace.scrollTabStrip(by: 10_000)
            for number in 9...20 {
                await scene.close(scene.tab(number))
            }

            #expect(scene.workspace.documents.count == 8)
            #expect(scene.strip.count == 8)
            #expect(!scene.strip.scrolls)
            #expect(scene.strip.offset == 0)
            #expect((1...8).allSatisfy { scene.strip.showsWhole(tab: Row.tab($0)) })
        }
    }

    @Test("TABS-01.2 the next-tab shortcut from 08.md brings 09.md, out of view, whole into view")
    func theNextTabShortcutBringsTheNextTabIntoView() async throws {
        try await run { scene in
            scene.workspace.select(scene.tab(8))
            #expect(!scene.strip.showsWhole(tab: Row.tab(9)))

            scene.workspace.selectNext()

            #expect(scene.workspace.selected === scene.tab(9))
            #expect(scene.strip.showsWhole(tab: Row.tab(9)))
        }
    }

    @Test("TABS-01.2 the previous-tab shortcut brings the tab before, out of view, whole into view")
    func thePreviousTabShortcutBringsThePreviousTabIntoView() async throws {
        try await run { scene in
            scene.workspace.scrollTabStrip(by: 10_000)
            #expect(!scene.strip.showsWhole(tab: Row.tab(2)))

            scene.workspace.selectPrevious()

            #expect(scene.workspace.selected === scene.tab(2))
            #expect(scene.strip.showsWhole(tab: Row.tab(2)))
        }
    }

    @Test("TABS-01.2 clicking 09.md, cut at the strip's edge, brings it whole into view")
    func clickingATabCutAtTheEdgeBringsItWholeIntoView() async throws {
        try await run(width: Row.end(of: 9) - 60) { scene in
            #expect(!scene.strip.showsWhole(tab: Row.tab(9)))

            scene.workspace.select(scene.tab(9))

            #expect(scene.workspace.selected === scene.tab(9))
            #expect(scene.strip.showsWhole(tab: Row.tab(9)))
        }
    }

    @Test("TABS-01.2 a new document's tab, made with the strip at its start, comes whole into view")
    func aNewDocumentsTabComesWholeIntoView() async throws {
        try await run { scene in
            let new = MarkdownDocument()

            scene.workspace.add(new)

            #expect(scene.workspace.selected === new)
            #expect(scene.strip.count == 21)
            #expect(scene.strip.showsWhole(tab: Row.tab(21)))
        }
    }

    @Test("TABS-01.2 notas.md, opened with the strip at its start, comes whole into view")
    func anOpenedDocumentsTabComesWholeIntoView() async throws {
        try await run { scene in
            let notes = try scene.open("notas.md")

            #expect(scene.workspace.selected === notes)
            #expect(scene.strip.count == 21)
            #expect(scene.strip.showsWhole(tab: Row.tab(21)))
        }
    }

    @Test("TABS-01.2 closing the active tab brings the tab that takes over whole into view")
    func closingTheActiveTabBringsTheNextOneIntoView() async throws {
        try await run { scene in
            scene.workspace.scrollTabStrip(by: 10_000)

            await scene.close(scene.tab(3))

            #expect(scene.workspace.selected === scene.tab(4))
            #expect(scene.strip.count == 19)
            #expect(scene.activeIsWhole)

            scene.workspace.select(scene.tab(20))
            await scene.close(scene.tab(20))

            #expect(scene.workspace.selected === scene.tab(19))
            #expect(scene.strip.count == 18)
            #expect(scene.activeIsWhole)
        }
    }

    @Test("TABS-01.3 20.md, at the strip's right edge, stays whole when the strip gets narrower")
    func theLastTabStaysWholeWhenTheStripGetsNarrower() async throws {
        try await run { scene in
            scene.workspace.select(scene.tab(20))
            #expect(scene.strip.showsWhole(tab: Row.tab(20)))

            scene.workspace.tabStripResized(to: Row.eightTabs - 200)

            #expect(scene.strip.width == Row.eightTabs - 200)
            #expect(scene.strip.showsWhole(tab: Row.tab(20)))
        }
    }

    @Test("TABS-01.3 03.md stays whole when 01.md and 02.md close")
    func theActiveTabStaysWholeWhenTheTabsBeforeItClose() async throws {
        for scrolledFirst in [false, true] {
            try await run { scene in
                if scrolledFirst {
                    scene.workspace.select(scene.tab(20))
                    scene.workspace.select(scene.tab(3))
                    #expect(scene.strip.offset > 0)
                }

                await scene.close(scene.tab(1))
                await scene.close(scene.tab(2))

                #expect(scene.workspace.selected === scene.tab(3))
                #expect(scene.strip.count == 18)
                #expect(scene.strip.showsWhole(tab: Row.tab(1)))
            }
        }
    }

    @Test("TABS-02.1 the wheel over the strip scrolls it without changing the active tab, and stops at 20.md")
    func theWheelScrollsTheStripWithoutChangingTheActiveTab() async throws {
        try await run { scene in
            scene.workspace.scrollTabStrip(by: TabStripScroll.distance(of: Self.down))

            #expect(scene.strip.offset > 0)
            #expect(scene.workspace.selected === scene.tab(3))

            scene.workspace.scrollTabStrip(by: 10_000)
            let atTheEnd = scene.strip
            scene.workspace.scrollTabStrip(by: TabStripScroll.distance(of: Self.down))

            #expect(scene.strip == atTheEnd)
            #expect(scene.strip.offset == scene.strip.maxOffset)
            #expect(scene.strip.showsWhole(tab: Row.tab(20)))
            #expect(scene.workspace.selected === scene.tab(3))
        }
    }

    @Test("TABS-02.1 with every tab in place the wheel over the strip moves nothing")
    func withEveryTabInPlaceTheWheelMovesNothing() async throws {
        try await run(tabs: 5) { scene in
            #expect(!scene.strip.scrolls)

            scene.workspace.scrollTabStrip(by: TabStripScroll.distance(of: Self.down))
            scene.workspace.scrollTabStrip(by: 300)

            #expect(scene.strip.offset == 0)
        }
    }

    @Test("TABS-02.2 typing in 03.md leaves a strip scrolled by hand where it was, and the next-tab shortcut brings 04.md into view")
    func typingLeavesAStripScrolledByHandWhereItWas() async throws {
        try await run { scene in
            scene.workspace.scrollTabStrip(by: 10_000)
            let leftThere = scene.strip
            #expect(!scene.strip.showsWhole(tab: Row.tab(3)))

            scene.tab(3).text = "# 03.md and a few words more"
            try await Task.sleep(for: .milliseconds(200))

            #expect(scene.strip == leftThere)

            scene.workspace.selectNext()

            #expect(scene.workspace.selected === scene.tab(4))
            #expect(scene.strip.showsWhole(tab: Row.tab(4)))
            await scene.close(scene.tab(3))
        }
    }

    @Test("TABS-02.3 09.md, out of view on the right, stops at the strip's right edge, and clicking 05.md, already whole, moves nothing")
    func theStripScrollsOnlyAsFarAsTheActiveTabNeeds() async throws {
        try await run { scene in
            scene.workspace.select(scene.tab(8))
            #expect(scene.strip.offset == 0)

            scene.workspace.selectNext()

            #expect(scene.strip.offset == Row.end(of: 9) - Row.eightTabs)

            let before = scene.strip
            scene.workspace.select(scene.tab(5))

            #expect(scene.strip == before)
        }
    }
}
}
