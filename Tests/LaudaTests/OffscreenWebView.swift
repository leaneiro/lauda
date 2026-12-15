import AppKit
import WebKit

extension WKWebView {
    /// Off screen, WebKit takes the page for hidden and holds its rendering
    /// updates: CSS transitions, animation frames, scroll events. This is
    /// WebKit's own switch for that, called through its selector (tests
    /// only; the app's pages are on screen). A page in view draws through
    /// Metal, so the switch stays off where that can't be done.
    ///
    /// WebKit reads the switch only when it next asks whether the page is in
    /// view, which it does as the page joins a window and when the window
    /// says its occlusion changed. A page already in a window off screen
    /// stays hidden until then, so the window says it here. Measured with
    /// the page of a tab that had just opened: with the switch alone, none
    /// of three drew a frame in 3 s; after the window's notice, all three
    /// did at once.
    func keepRunningOffscreen() {
        guard TestMachine.drawsWithMetal else { return }
        let occlusion = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
        guard responds(to: occlusion), let setter = method(for: occlusion) else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
        unsafeBitCast(setter, to: Setter.self)(self, occlusion, false)
        if let window {
            NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
        }
    }
}
