import AppKit
import Testing
@testable import Lauda

@MainActor
@Suite(.serialized)
struct ScrollWheelViewTests {
    private static let size = NSSize(width: 600, height: 28)
    private static let down = WheelTurn(deltaX: 0, deltaY: -1, isPrecise: false)
    private static let turns = [
        WheelTurn(deltaX: 0, deltaY: -1, isPrecise: false),
        WheelTurn(deltaX: 0, deltaY: 1, isPrecise: false),
        WheelTurn(deltaX: 0, deltaY: -8, isPrecise: true),
        WheelTurn(deltaX: 0, deltaY: 8, isPrecise: true),
        WheelTurn(deltaX: -8, deltaY: 0, isPrecise: true),
        WheelTurn(deltaX: 8, deltaY: 0, isPrecise: true),
    ]

    private func makeView(onTurn: @escaping (WheelTurn) -> Void) -> (ScrollWheelView, NSWindow) {
        _ = NSApplication.shared
        let view = ScrollWheelView(frame: NSRect(origin: NSPoint(x: 100, y: 10), size: Self.size))
        view.isEnabled = true
        view.action = onTurn
        let window = NSWindow(
            contentRect: NSRect(x: -20_000, y: -20_000, width: 800, height: 60),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView?.addSubview(view)
        return (view, window)
    }

    private func location(_ x: CGFloat, _ y: CGFloat, in view: ScrollWheelView) -> NSPoint {
        view.convert(NSPoint(x: x, y: y), to: nil)
    }

    @Test("TABS-02.1 a turn over the strip is taken, so neither the text nor the preview scrolls, and handed over as it came")
    func aTurnOverTheStripIsTakenAndHandedOver() {
        var taken: [WheelTurn] = []
        let (view, window) = makeView { taken.append($0) }

        for turn in Self.turns {
            #expect(view.takes(turn, at: location(300, 14, in: view), in: window))
        }

        #expect(taken == Self.turns)
    }

    @Test("TABS-02.1 a turn anywhere over the strip counts, up to its edges")
    func aTurnAnywhereOverTheStripCounts() {
        var taken = 0
        let (view, window) = makeView { _ in taken += 1 }

        #expect(view.takes(Self.down, at: location(2, 2, in: view), in: window))
        #expect(view.takes(Self.down, at: location(598, 26, in: view), in: window))
        #expect(taken == 2)
    }

    @Test("TABS-02.1 a turn beside the strip is left for whatever is under the pointer")
    func aTurnBesideTheStripIsLeftAlone() {
        var taken = 0
        let (view, window) = makeView { _ in taken += 1 }

        for point in [location(-20, 14, in: view), location(620, 14, in: view), location(300, 40, in: view), location(300, -6, in: view)] {
            #expect(!view.takes(Self.down, at: point, in: window))
        }
        #expect(taken == 0)
    }

    @Test("TABS-02.1 a turn in another window is not this strip's")
    func aTurnInAnotherWindowIsNotThisStrips() {
        var taken = 0
        let (view, window) = makeView { _ in taken += 1 }
        let (_, other) = makeView { _ in }
        let centre = location(300, 14, in: view)

        #expect(!view.takes(Self.down, at: centre, in: other))
        #expect(!view.takes(Self.down, at: centre, in: nil))
        #expect(taken == 0)
        _ = window
    }

    @Test("TABS-02.1 with every tab in place the strip takes no turn")
    func withEveryTabInPlaceTheStripTakesNoTurn() {
        var taken = 0
        let (view, window) = makeView { _ in taken += 1 }
        view.isEnabled = false

        #expect(!view.takes(Self.down, at: location(300, 14, in: view), in: window))
        #expect(taken == 0)
    }

    @Test("TABS-02.1 nothing is taken while the strip is hidden or out of a window")
    func nothingIsTakenWhileHiddenOrOutOfAWindow() {
        var taken = 0
        let (view, window) = makeView { _ in taken += 1 }
        let centre = location(300, 14, in: view)

        view.superview?.isHidden = true
        #expect(!view.takes(Self.down, at: centre, in: window))
        view.superview?.isHidden = false

        view.removeFromSuperview()
        #expect(!view.takes(Self.down, at: centre, in: window))
        #expect(taken == 0)
    }

    @Test("TABS-02.1 nothing is taken while a sheet is open on the window")
    func nothingIsTakenUnderASheet() {
        var taken = 0
        let (view, window) = makeView { _ in taken += 1 }
        let centre = location(300, 14, in: view)
        let sheet = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 40),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.orderFrontRegardless()
        window.beginSheet(sheet)
        defer { window.endSheet(sheet) }

        #expect(window.attachedSheet === sheet)
        #expect(!view.takes(Self.down, at: centre, in: window))
        #expect(taken == 0)
    }

    /// Two fingers on the strip, then the pointer down over the text: the
    /// gesture and its glide stay the strip's, and the text doesn't scroll.
    @Test("TABS-02.1 a gesture that began over the strip keeps every turn, glide included, wherever the pointer goes")
    func aGestureThatBeganOverTheStripStaysWithIt() {
        var taken = 0
        let (view, window) = makeView { _ in taken += 1 }
        let start = WheelTurn(deltaX: 0, deltaY: -4, isPrecise: true, part: .start)
        let rest = WheelTurn(deltaX: 0, deltaY: -8, isPrecise: true, part: .rest)

        #expect(view.takes(start, at: location(300, 14, in: view), in: window))
        #expect(view.takes(rest, at: location(300, 14, in: view), in: window))
        #expect(view.takes(rest, at: location(300, 200, in: view), in: window))
        #expect(taken == 3)

        #expect(!view.takes(start, at: location(300, 200, in: view), in: window))
        #expect(!view.takes(rest, at: location(300, 14, in: view), in: window))
        #expect(taken == 3)
    }

    /// A gesture made over the text whose glide passes under the pointer on
    /// its way to a tab: the text keeps it, and the strip stays put.
    @Test("TABS-02.1 a gesture that began elsewhere passes over the strip untouched")
    func aGestureThatBeganElsewhereIsNotTheStrips() {
        var taken = 0
        let (view, window) = makeView { _ in taken += 1 }
        let start = WheelTurn(deltaX: 0, deltaY: -4, isPrecise: true, part: .start)
        let rest = WheelTurn(deltaX: 0, deltaY: -8, isPrecise: true, part: .rest)

        #expect(!view.takes(start, at: location(300, 200, in: view), in: window))
        #expect(!view.takes(rest, at: location(300, 14, in: view), in: window))
        #expect(taken == 0)
    }

    @Test func aGestureIsToldFromAWheelThatClicks() {
        #expect(WheelTurn.Part(phase: [], momentumPhase: []) == .alone)
        #expect(WheelTurn.Part(phase: .mayBegin, momentumPhase: []) == .start)
        #expect(WheelTurn.Part(phase: .began, momentumPhase: []) == .start)
        #expect(WheelTurn.Part(phase: .changed, momentumPhase: []) == .rest)
        #expect(WheelTurn.Part(phase: .ended, momentumPhase: []) == .rest)
        #expect(WheelTurn.Part(phase: [], momentumPhase: .changed) == .rest)
    }

    @Test("TABS-01.2 the wheel's view leaves a click to the tab under it")
    func theWheelsViewLeavesAClickToTheTabUnderIt() {
        let (view, _) = makeView { _ in }

        #expect(view.hitTest(NSPoint(x: 300, y: 24)) == nil)
    }
}
