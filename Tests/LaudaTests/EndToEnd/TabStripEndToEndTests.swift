import AppKit
import Testing
@testable import Lauda

extension OpenDocumentsSuites {
@MainActor
@Suite(.serialized, .enabled(if: TestMachine.drawsWithMetal))
struct TabStripEndToEndTests {
    private static let down = WheelTurn(deltaX: 0, deltaY: -1, isPrecise: false)

    @MainActor private struct Scene {
        let stage: AuditStage
        let tabs: [MarkdownDocument]

        init() async throws {
            let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("lauda-e2e-\(UUID().uuidString)")
            let stage = try AuditStage(named: "e2e", into: scratch)
            try? FileManager.default.removeItem(at: scratch)
            self.stage = stage
            var tabs: [MarkdownDocument] = []
            do {
                for number in 1...20 {
                    tabs.append(try stage.open(String(format: "%02d.md", number), text: "# \(number)"))
                }
            } catch {
                await stage.close()
                throw error
            }
            self.tabs = tabs
            stage.resize(to: NSSize(width: 1440, height: 900))
            stage.workspace.select(tabs[2])
        }

        static func run(_ body: (Scene) async throws -> Void) async throws {
            let scene = try await Scene()
            do {
                #expect(await scene.stage.wait {
                    scene.workspace.tabsAreIn && scene.stripReportsItsWidth && scene.workspace.tabStrip.scrolls
                })
                try await body(scene)
            } catch {
                await scene.stage.close()
                throw error
            }
            await scene.stage.close()
        }

        var workspace: Workspace { stage.workspace }

        var window: NSWindow? { stage.window }

        var toolbarViews: [NSView] {
            (window?.toolbar?.items ?? []).compactMap(\.view)
                .filter { !$0.isHiddenOrHasHiddenAncestor && $0.bounds.width > 0 }
        }

        var strip: NSView? {
            toolbarViews.min { Self.frame(of: $0).minX < Self.frame(of: $1).minX }
        }

        var controls: [NSView] {
            let strip = strip
            return toolbarViews.filter { $0 !== strip }
        }

        var windowButtons: [NSView] {
            [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]
                .compactMap { window?.standardWindowButton($0) }
                .filter { !$0.isHiddenOrHasHiddenAncestor }
        }

        var wheel: ScrollWheelView? {
            Self.views(under: window?.contentView?.superview, as: ScrollWheelView.self).first
        }

        var stripReportsItsWidth: Bool {
            guard let strip else { return false }
            return abs(workspace.tabStrip.width - strip.bounds.width) < 1
        }

        var stripCentre: NSPoint? {
            strip.map { Self.frame(of: $0) }.map { NSPoint(x: $0.midX, y: $0.midY) }
        }

        /// How far each tab the window draws is from the strip's model, in
        /// points: its width from the least width, and its leading edge from
        /// where the strip's scroll puts it. Each tab carries a view of its
        /// own for the wheel's click (MiddleClickView), as wide as the tab and
        /// where the tab is.
        var drawnTabsOff: [(width: CGFloat, place: CGFloat)] {
            guard let strip else { return [] }
            let model = workspace.tabStrip
            return Self.views(under: strip, as: MiddleClickView.self)
                .map { $0.convert($0.bounds, to: strip) }
                .sorted { $0.minX < $1.minX }
                .enumerated()
                .map { index, frame in
                    (abs(frame.width - TabStripScroll.minTabWidth),
                     abs(frame.minX - (model.span(ofTab: index).lowerBound - model.offset)))
                }
        }

        static func isWithinAPoint(_ off: (width: CGFloat, place: CGFloat)) -> Bool {
            off.width < 1 && off.place < 1
        }

        func closeAllBut(_ count: Int) async -> Bool {
            for document in tabs.dropFirst(count) {
                document.close()
            }
            return await stage.wait { workspace.documents.count == count }
        }

        func whoGetsAClick(at point: NSPoint) -> NSView? {
            guard let frameView = window?.contentView?.superview else { return nil }
            return frameView.hitTest(frameView.convert(point, from: nil))
        }

        static func frame(of view: NSView) -> NSRect {
            view.convert(view.bounds, to: nil)
        }

        static func views<Kind: NSView>(under view: NSView?, as kind: Kind.Type) -> [Kind] {
            guard let view else { return [] }
            return ((view as? Kind).map { [$0] } ?? []) + view.subviews.flatMap { views(under: $0, as: kind) }
        }
    }

    @Test("TABS-01.1 twenty tabs scroll in the strip the window gives them, and closing tabs until the rest fit stops the scrolling")
    func twentyTabsScrollUntilTheRestFit() async throws {
        try await Scene.run { scene in
            #expect(scene.workspace.tabStrip.count == 20)
            #expect(scene.workspace.tabStrip.scrolls)

            #expect(await scene.closeAllBut(4))

            #expect(await scene.stage.wait { !scene.workspace.tabStrip.scrolls && scene.stripReportsItsWidth })
            #expect(scene.workspace.tabStrip.offset == 0)
            #expect((0..<4).allSatisfy { scene.workspace.tabStrip.showsWhole(tab: $0) })
        }
    }

    /// What the window draws agrees with the strip's model, once it has
    /// caught up with it. The model changes at once, and SwiftUI carries the
    /// tabs' views there a frame at a time, as the strip slides to the tab
    /// and the tabs come in (scaled from 0.94). On a busy machine, 600 ms
    /// after the change every tab was still drawn at 0.94 of its width and
    /// more than a thousand points from its place, so the test waits for
    /// the views to arrive rather than for a set time.
    @Test("TABS-01.1 every tab in the window keeps the least width and stands where the strip's scroll puts it")
    func everyTabStandsWhereTheScrollPutsIt() async throws {
        try await Scene.run { scene in
            scene.workspace.select(scene.tabs[9])
            _ = await scene.stage.wait {
                scene.drawnTabsOff.count == 20 && scene.drawnTabsOff.allSatisfy(Scene.isWithinAPoint)
            }
            let drawn = scene.drawnTabsOff

            #expect(scene.workspace.tabStrip.offset > 0)
            #expect(drawn.count == 20)
            for off in drawn {
                #expect(off.width < 1)
                #expect(off.place < 1)
            }
        }
    }

    @Test("TABS-01.3 20.md stays whole in view when the window gets narrower")
    func theLastTabStaysWholeWhenTheWindowGetsNarrower() async throws {
        try await Scene.run { scene in
            scene.workspace.select(scene.tabs[19])
            #expect(await scene.stage.wait { scene.workspace.tabStrip.showsWhole(tab: 19) })
            let wide = scene.workspace.tabStrip.width

            scene.stage.resize(to: NSSize(width: 1100, height: 800))

            #expect(await scene.stage.wait { scene.workspace.tabStrip.width < wide && scene.stripReportsItsWidth })
            #expect(scene.workspace.tabStrip.scrolls)
            #expect(scene.workspace.tabStrip.showsWhole(tab: 19))
        }
    }

    @Test("TABS-02.1 a turn of the wheel over the strip scrolls it and leaves the active tab, and with every tab in place it is left alone")
    func aTurnOfTheWheelOverTheStripScrollsIt() async throws {
        try await Scene.run { scene in
            let window = try #require(scene.window)
            let wheel = try #require(scene.wheel)
            let centre = try #require(scene.stripCentre)
            scene.workspace.scrollTabStrip(by: -10_000)
            #expect(wheel.isEnabled)

            #expect(wheel.takes(Self.down, at: centre, in: window))

            #expect(await scene.stage.wait { scene.workspace.tabStrip.offset > 0 })
            #expect(scene.workspace.selected === scene.tabs[2])

            #expect(await scene.closeAllBut(4))
            #expect(await scene.stage.wait { !scene.workspace.tabStrip.scrolls && scene.wheel?.isEnabled != true })
            let fitted = try #require(scene.stripCentre)

            if let wheel = scene.wheel {
                #expect(!wheel.takes(Self.down, at: fitted, in: window))
            }
            #expect(scene.workspace.tabStrip.offset == 0)
        }
    }

    @Test("TABS-02.4 a strip scrolled halfway stays between the title bar's controls, and a click on a control goes to the control")
    func aStripScrolledHalfwayStaysBetweenTheControls() async throws {
        try await Scene.run { scene in
            scene.workspace.scrollTabStrip(by: scene.workspace.tabStrip.maxOffset / 2)
            #expect(await scene.stage.wait { scene.workspace.tabStrip.offset > 0 })
            let strip = try #require(scene.strip)
            let stripFrame = Scene.frame(of: strip)

            #expect(!scene.windowButtons.isEmpty)
            #expect(!scene.controls.isEmpty)
            for button in scene.windowButtons {
                #expect(Scene.frame(of: button).maxX <= stripFrame.minX)
            }
            for control in scene.controls {
                #expect(stripFrame.maxX <= Scene.frame(of: control).minX)
            }
            for control in scene.windowButtons + scene.controls {
                let frame = Scene.frame(of: control)
                let hit = scene.whoGetsAClick(at: NSPoint(x: frame.midX, y: frame.midY))

                #expect(hit === control || hit?.isDescendant(of: control) == true)
                #expect(hit?.isDescendant(of: strip) != true)
            }
        }
    }
}
}
