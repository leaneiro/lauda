import AppKit

/// Holds, weakly, the workspace window, for AppKit calls that need one
/// (sheets). The workspace fills it in when it makes the window.
final class WindowReference {
    weak var window: NSWindow?
}
