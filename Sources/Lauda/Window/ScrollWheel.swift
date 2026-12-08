import AppKit
import SwiftUI

extension View {
    /// Runs an action on each turn of the mouse's wheel, or swipe of two
    /// fingers on the trackpad, with the pointer over the view, and on the
    /// rest of a gesture that began over it. What it takes goes nowhere else.
    /// SwiftUI has no such gesture on the Mac.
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
    var part: Part = .alone

    /// Where the turn falls in a gesture. Fingers on a trackpad make one
    /// gesture of many turns, its glide after they lift included, and the
    /// whole gesture belongs where it began, as with the system's scroll
    /// views; a wheel that clicks turns alone.
    enum Part {
        case alone, start, rest

        init(phase: NSEvent.Phase, momentumPhase: NSEvent.Phase) {
            if phase.contains(.began) || phase.contains(.mayBegin) {
                self = .start
            } else if phase.isEmpty && momentumPhase.isEmpty {
                self = .alone
            } else {
                self = .rest
            }
        }
    }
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

/// Takes the turns of the wheel that land in it, and the rest of a gesture
/// that began in it.
final class ScrollWheelView: EventWatchingView {
    var action: (WheelTurn) -> Void = { _ in }

    /// Whether the gesture under way began here.
    private var holdsGesture = false

    override class var watchedEvents: NSEvent.EventTypeMask { .scrollWheel }

    override func takes(_ event: NSEvent) -> Bool {
        let turn = WheelTurn(
            deltaX: event.scrollingDeltaX, deltaY: event.scrollingDeltaY, isPrecise: event.hasPreciseScrollingDeltas,
            part: WheelTurn.Part(phase: event.phase, momentumPhase: event.momentumPhase))
        return takes(turn, at: event.locationInWindow, in: event.window)
    }

    /// Whether a turn with the pointer at `locationInWindow` is this view's,
    /// which it then acts on: a turn of its own over it, or any turn of a
    /// gesture that began over it, wherever the pointer has gone since.
    func takes(_ turn: WheelTurn, at locationInWindow: NSPoint, in eventWindow: NSWindow?) -> Bool {
        let isOver = takesEvents(in: eventWindow) && visiblePoint(locationInWindow) != nil
        switch turn.part {
        case .alone:
            guard isOver else { return false }
        case .start:
            holdsGesture = isOver
            guard isOver else { return false }
        case .rest:
            guard holdsGesture, takesEvents(in: eventWindow) else { return false }
        }
        action(turn)
        return true
    }
}
