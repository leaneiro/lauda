import SwiftUI

/// Lauda on the iPhone and the iPad: Markdown files from the Files app,
/// written in the editor and read in the preview, as on the Mac. The text
/// core (the page, the highlighting rules, the outline and the counts) is the
/// Mac's own LaudaCore.
@main
struct LaudaApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: MarkdownFile()) { file in
            DocumentScreen(file: file.$document, systemAllowsEditing: file.isEditable)
        }
    }
}
