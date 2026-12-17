import Foundation

/// What the counts' line says about saving, with the words of the Mac's
/// status bar (`Sources/Lauda/Window/SaveStatus.swift`), as text only: the
/// handoff draws no icon (IPHONE-06.3).
enum SaveStatus: Equatable {
    /// A new document the editor hasn't written yet.
    case notSavedYet
    /// The text on screen is the one last written, at `date`, or the file
    /// as it was opened when `date` is nil.
    case saved(date: Date?)
    /// The text changed since, and the document will save it on its own.
    case editing

    var label: String {
        switch self {
        case .notSavedYet:
            String(localized: "Not saved yet")
        case .saved(let date?):
            String(localized: "Saved · \(date.formatted(date: .omitted, time: .shortened))")
        case .saved(nil):
            String(localized: "Saved")
        case .editing:
            String(localized: "Editing…")
        }
    }
}
