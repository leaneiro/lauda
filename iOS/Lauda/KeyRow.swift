import SwiftUI
import UIKit

/// The Markdown keys over the screen's keyboard (IPHONE-08.1): one glass
/// capsule of icon keys, 44 points each and 2 apart, with Hide keyboard at
/// the far end. Task list joins in where the width takes nine keys.
struct KeyRow: View {
    /// The keys and the room above and under them.
    static let height: CGFloat = 58

    let keys: EditorKeys

    private static let keyWidth: CGFloat = 44
    private static let gap: CGFloat = 2

    var body: some View {
        GeometryReader { proxy in
            let room = proxy.size.width - 16
            let showsTaskList = room >= 9 * Self.keyWidth + 8 * Self.gap
            HStack(spacing: Self.gap) {
                key(.heading, "Heading", systemImage: "number")
                key(.bold, "Bold", systemImage: "bold")
                key(.italic, "Italic", systemImage: "italic")
                key(.link, "Link", systemImage: "link")
                key(.code, "Code", systemImage: "chevron.left.forwardslash.chevron.right")
                key(.quote, "Quote", systemImage: "text.quote")
                key(.bulletedList, "Bulleted list", systemImage: "list.bullet")
                if showsTaskList {
                    key(.taskList, "Task list", systemImage: "checklist")
                }
                Spacer(minLength: 0)
                key(.hideKeyboard, "Hide keyboard", systemImage: "keyboard.chevron.compact.down")
            }
            .frame(height: 44)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal, 8)
            .padding(.top, 6)
            .padding(.bottom, 8)
        }
    }

    private func key(_ key: EditorKeys.Key, _ title: LocalizedStringKey, systemImage: String) -> some View {
        Button {
            keys.perform(key)
        } label: {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .font(.system(size: 17))
                .foregroundStyle(Palette.ink.color)
                .frame(width: Self.keyWidth, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Holds the key row as the text view's input accessory.
final class KeyRowAccessory: UIView {
    private let host: UIHostingController<KeyRow>

    init(keys: EditorKeys) {
        host = UIHostingController(rootView: KeyRow(keys: keys))
        super.init(frame: CGRect(x: 0, y: 0, width: 0, height: KeyRow.height))
        autoresizingMask = .flexibleWidth
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: trailingAnchor),
            host.view.topAnchor.constraint(equalTo: topAnchor),
            host.view.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not in a storyboard") }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: KeyRow.height)
    }
}
