import AppKit
import SwiftUI

extension View {
    /// Runs an action on each turn of the mouse's wheel, or swipe of two
    /// fingers on the trackpad, with the pointer over the view. What it takes
    /// goes nowhere else. SwiftUI has no such gesture on the Mac.
    func onScrollWheel(isEnabled: Bool = true, perform action: @escaping (WheelTurn) -> Void) -> some View {
        background {
            ScrollWheelCatcher(isEnabled: isEnabled, action: action)
                .allowsHitTesting(false)
        }
    }
}

/// A turn of the wheel or a swipe of two fingers, as AppKit measures it
/// (`NSEvent.scrollingDeltaX` and `scrollingDeltaY`), natural scrolling
/// already applied: a negative `deltaY` scrolls a document down, a negative
/// `deltaX` takes a sideways area toward its end.
struct WheelTurn: Equatable {
    let deltaX: CGFloat
    let deltaY: CGFloat
    /// In points, as a trackpad or a Magic Mouse gives them; otherwise in
    /// lines, as a wheel that clicks does.
    let isPrecise: Bool
}

private struct ScrollWheelCatcher: NSViewRepresentable {
    let isEnabled: Bool
    let action: (WheelTurn) -> Void

    func makeNSView(context: Context) -> ScrollWheelView {
        ScrollWheelView()
    }

    func updateNSView(_ view: ScrollWheelView, context: Context) {
        view.isEnabled = isEnabled
        view.action = action
    }

    static func dismantleNSView(_ view: ScrollWheelView, coordinator: ()) {
        view.stopWatching()
    }
}

/// Takes the turns of the wheel that land in it.
final class ScrollWheelView: EventWatchingView {
    var action: (WheelTurn) -> Void = { _ in }

    override class var watchedEvents: NSEvent.EventTypeMask { .scrollWheel }

    override func takes(_ event: NSEvent) -> Bool {
        let turn = WheelTurn(
            deltaX: event.scrollingDeltaX, deltaY: event.scrollingDeltaY, isPrecise: event.hasPreciseScrollingDeltas)
        return takes(turn, at: event.locationInWindow, in: event.window)
    }

    /// Whether a turn with the pointer at `locationInWindow` is this view's,
    /// which it then acts on.
    func takes(_ turn: WheelTurn, at locationInWindow: NSPoint, in eventWindow: NSWindow?) -> Bool {
        guard takesEvents(in: eventWindow), visiblePoint(locationInWindow) != nil else { return false }
        action(turn)
        return true
    }
}
