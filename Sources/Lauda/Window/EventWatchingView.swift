import AppKit

/// A view that takes some of the app's events when they land in it. It
/// watches them instead of taking part in hit testing: to be hit it would
/// have to sit in front of the SwiftUI view, in the way of its clicks, of
/// the pointer hovering over it and of its glass answering the pointer.
class EventWatchingView: NSView {
    var isEnabled = true

    private var monitor: Any?

    /// The kinds of events watched, which each kind of view names.
    class var watchedEvents: NSEvent.EventTypeMask { [] }

    override init(frame: NSRect) {
        super.init(frame: frame)
        monitor = NSEvent.addLocalMonitorForEvents(matching: Self.watchedEvents) { [weak self] event in
            guard let self else { return event }
            let isTaken = MainActor.assumeIsolated { self.takes(event) }
            return isTaken ? nil : event
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    deinit {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    func stopWatching() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }

    /// Whether an event is this view's, which nothing else then gets.
    func takes(_ event: NSEvent) -> Bool {
        false
    }

    /// SwiftUI counts from the top.
    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    /// Where a point of the window falls in this view, when it falls in the
    /// part of the view that shows: one scrolled out of sight, or partly, is
    /// cut by the views around it, and takes nothing there.
    func visiblePoint(_ locationInWindow: NSPoint) -> NSPoint? {
        let point = convert(locationInWindow, from: nil)
        return shownRect.contains(point) ? point : nil
    }

    /// The view's bounds cut by those of every view around it. AppKit's
    /// `visibleRect` reaches past the bounds now that views draw past them
    /// (measured: a point beside the view was in it).
    private var shownRect: NSRect {
        var shown = bounds
        var outer = superview
        while let view = outer {
            shown = shown.intersection(convert(view.bounds, from: view))
            outer = view.superview
        }
        return shown
    }

    /// A window under a sheet, or behind a modal one, takes no events. Its
    /// events being watched from outside would get around that.
    func takesEvents(in eventWindow: NSWindow?) -> Bool {
        guard isEnabled, let window, eventWindow === window, !isHiddenOrHasHiddenAncestor else { return false }
        guard window.attachedSheet == nil else { return false }
        return NSApp.modalWindow == nil || NSApp.modalWindow === window
    }
}
