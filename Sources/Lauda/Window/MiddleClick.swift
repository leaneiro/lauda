import AppKit
import SwiftUI

extension View {
    /// Runs an action on a click of the mouse's middle button (the wheel)
    /// inside a shape. SwiftUI has gestures for the other two buttons only.
    func onMiddleClick(
        in shape: some Shape, isEnabled: Bool = true, perform action: @escaping () -> Void
    ) -> some View {
        background {
            MiddleClickCatcher(shape: AnyShape(shape), isEnabled: isEnabled, action: action)
                .allowsHitTesting(false)
        }
    }
}

private struct MiddleClickCatcher: NSViewRepresentable {
    let shape: AnyShape
    let isEnabled: Bool
    let action: () -> Void

    func makeNSView(context: Context) -> MiddleClickView {
        MiddleClickView()
    }

    func updateNSView(_ view: MiddleClickView, context: Context) {
        view.shape = shape
        view.isEnabled = isEnabled
        view.action = action
    }

    static func dismantleNSView(_ view: MiddleClickView, coordinator: ()) {
        view.stopWatching()
    }
}

/// Takes the middle button's clicks that land in it.
final class MiddleClickView: EventWatchingView {
    var shape = AnyShape(Rectangle())
    var action: () -> Void = {}

    private var click = ClickInPlace()

    private static let middleButton = 2

    override class var watchedEvents: NSEvent.EventTypeMask { [.otherMouseDown, .otherMouseUp] }

    override func takes(_ event: NSEvent) -> Bool {
        takes(event.type, button: event.buttonNumber, at: event.locationInWindow, in: event.window)
    }

    /// Whether an event is part of a click here, which nothing else then
    /// gets. The button's number tells the wheel from a mouse's extra
    /// buttons, which are "other" buttons too.
    func takes(
        _ type: NSEvent.EventType, button: Int, at locationInWindow: NSPoint, in eventWindow: NSWindow?
    ) -> Bool {
        guard button == Self.middleButton else { return false }
        let isInside = takesEvents(in: eventWindow) && contains(locationInWindow)
        switch type {
        case .otherMouseDown:
            return click.press(inside: isInside)
        case .otherMouseUp:
            let release = click.release(inside: isInside)
            if release.isClick {
                action()
            }
            return release.wasPressedHere
        default:
            return false
        }
    }

    /// The shape is SwiftUI's, which counts from the top, as the view does.
    private func contains(_ locationInWindow: NSPoint) -> Bool {
        guard let point = visiblePoint(locationInWindow) else { return false }
        return shape.path(in: bounds).contains(point)
    }
}

/// A button's click on one place: pressed there and let go there. A press
/// that wanders off before the button comes up is no click, and neither is a
/// release that began somewhere else.
struct ClickInPlace {
    private var isPressed = false

    /// A press; whether it is this place's.
    mutating func press(inside: Bool) -> Bool {
        isPressed = inside
        return inside
    }

    /// A release: whether it ends a press made here, and whether the two
    /// make a click.
    mutating func release(inside: Bool) -> (wasPressedHere: Bool, isClick: Bool) {
        defer { isPressed = false }
        return (isPressed, isPressed && inside)
    }
}
