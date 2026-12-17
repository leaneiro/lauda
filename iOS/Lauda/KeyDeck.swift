import SwiftUI

/// The laptop's twelve Markdown keys, in two rows of six on the base below
/// the fold, with icon and label (IPHONE-09.1). They work with the keyboard
/// up or down and never move it (IPHONE-09.2). Read only, or with the
/// preview alone, they stay in place, dimmed (IPHONE-09.6).
struct KeyDeck: View {
    let keys: EditorKeys
    let isEnabled: Bool

    private typealias Key = (key: EditorKeys.Key, title: LocalizedStringKey, systemImage: String)

    private let rows: [[Key]] = [
        [
            (.heading, "Heading", "number"),
            (.bold, "Bold", "bold"),
            (.italic, "Italic", "italic"),
            (.link, "Link", "link"),
            (.code, "Code", "chevron.left.forwardslash.chevron.right"),
            (.quote, "Quote", "text.quote"),
        ],
        [
            (.bulletedList, "List", "list.bullet"),
            (.taskList, "Tasks", "checklist"),
            (.outdent, "Outdent", "decrease.indent"),
            (.indent, "Indent", "increase.indent"),
            (.undo, "Undo", "arrow.uturn.backward"),
            (.redo, "Redo", "arrow.uturn.forward"),
        ],
    ]

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            VStack(spacing: 8) {
                ForEach(rows.indices, id: \.self) { row in
                    HStack(spacing: 8) {
                        ForEach(rows[row].indices, id: \.self) { index in
                            button(rows[row][index])
                        }
                    }
                }
            }
        }
        // 8 points above and below, not the handoff's 12: on the base, the
        // keys and the screen's keyboard need all of its height.
        .padding(.vertical, 8)
        .padding(.horizontal, 14)
    }

    private func button(_ key: Key) -> some View {
        Button {
            keys.perform(key.key)
        } label: {
            Label(key.title, systemImage: key.systemImage)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Palette.ink.color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 16))
        .disabled(!enables(key.key))
        .opacity(enables(key.key) ? 1 : 0.4)
    }

    /// Undo and Redo only when there is something to undo or redo
    /// (IPHONE-09.5).
    private func enables(_ key: EditorKeys.Key) -> Bool {
        guard isEnabled else { return false }
        switch key {
        case .undo: return keys.canUndo
        case .redo: return keys.canRedo
        default: return true
        }
    }
}
