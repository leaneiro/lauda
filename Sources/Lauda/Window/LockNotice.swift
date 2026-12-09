import AppKit
import SwiftUI

/// Over a document whose text takes no edits (MarkdownDocument.Lock): the
/// text fades into the background, as a tab not showing does, and a card in
/// front says why. It stays as long as the lock; the rest of the window (the
/// tabs, the menus, other documents) goes on as usual. A file Lauda isn't
/// sure of has the Trash's notice with its own words and no button, so the
/// two look alike (ENCODING-01.3).
struct LockNotice: View {
    let lock: MarkdownDocument.Lock
    let fileURL: URL?

    var body: some View {
        ZStack {
            // The panes' own paper, laid over them half see-through: the
            // text is still there, faded behind, and the clicks and the
            // scrolling stop here.
            Color(nsColor: .textBackgroundColor)
                .opacity(0.6)
                .contentShape(Rectangle())
            card
        }
    }

    private var card: some View {
        VStack(spacing: 6) {
            Image(systemName: words.symbol)
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(.secondary)
                .padding(.bottom, 6)
            Text(words.title)
                .font(.headline)
            Text(words.detail)
                .font(.callout)
                .foregroundStyle(.secondary)
            if lock == .inTrash, let fileURL {
                Button("Show in Trash") {
                    NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                }
                .controlSize(.large)
                .padding(.top, 12)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 36)
        .padding(.vertical, 28)
        .modifier(NoticeCard())
        .accessibilityElement(children: .contain)
    }

    private var words: (symbol: String, title: LocalizedStringKey, detail: LocalizedStringKey) {
        switch lock {
        case .inTrash:
            ("trash", "This file is in the Trash", "Put it back to keep editing.")
        case .unsureOfEncoding:
            ("lock.doc", "This file opens read-only", "Lauda isn't sure of the text encoding. Duplicate the file to edit a copy.")
        }
    }
}

/// Glass where the system has it, as the toolbar and the tabs; a material
/// card where it doesn't.
private struct NoticeCard: ViewModifier {
    private static let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: Self.shape)
        } else {
            content
                .background(.regularMaterial, in: Self.shape)
                .shadow(color: .black.opacity(0.12), radius: 16, y: 4)
        }
    }
}
