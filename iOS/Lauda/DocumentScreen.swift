import SwiftUI
import LaudaCore

/// Which panes the document shows. Both side by side only where there is
/// room for two (an unfolded iPhone Duo, an iPad). Elsewhere the editor and
/// the preview take turns.
enum ViewMode: String {
    case editor, split, preview
}

/// A pick in the outline. Each pick is new, so picking the same heading
/// twice still jumps back to it.
struct OutlineJump: Equatable {
    let id = UUID()
    let line: Int
    let lineCount: Int
}

struct DocumentScreen: View {
    @Binding var file: MarkdownFile
    /// False when the system opens the file for reading only.
    let systemAllowsEditing: Bool

    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass
    @AppStorage("viewMode") private var chosenMode = ViewMode.editor
    @State private var showsOutline = false
    @State private var jump: OutlineJump?
    @State private var counts = WordCountModel()
    @State private var modesShiftToFold: CGFloat = 0
    @State private var keyboardIsUp = false

    /// Two panes need room both ways, as the design handoff decides it: a
    /// large iPhone turned sideways is wide but short, and keeps one.
    private var hasRoomForTwo: Bool { widthClass == .regular && heightClass == .regular }

    /// From the edge of the screen to the text, for the editor and for the
    /// page and the counts below.
    private var editorMargin: CGFloat { hasRoomForTwo ? 24 : 18 }

    /// The banner explains only Lauda's own lock, the encoding it isn't sure
    /// of. A file the system lends read-only is plainly not editable.
    private var canWrite: Bool { systemAllowsEditing && file.canWrite }

    /// Split was chosen where there was room for it; on a narrow screen the
    /// editor shows instead, and split comes back when the room does.
    private var mode: ViewMode {
        chosenMode == .split && !hasRoomForTwo ? .editor : chosenMode
    }

    var body: some View {
        GeometryReader { proxy in
            panes(width: proxy.size.width, foldX: proxy.verticalFoldX)
        }
        // The editor and the page share one background, as on the Mac, also
        // under the panes while they grow after the keyboard goes down.
        .background(Palette.bg.color)
        .safeAreaInset(edge: .top, spacing: 0) {
            if !file.canWrite { LockBanner(margin: editorMargin) }
        }
        // With one pane the keyboard needs the room, so the counts step
        // aside while it is up.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if hasRoomForTwo || !keyboardIsUp {
                StatusLine(counts: counts, margin: editorMargin)
            }
        }
        // The keyboard is in the screen's safe area, measured outside the
        // counts' own inset so their coming and going doesn't move it. The
        // keyboard's notifications did: on the folded iPhone Duo, hiding the
        // counts made the system announce the keyboard again, and the two
        // took turns without end.
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.safeAreaInsets.bottom > 100
        } action: { isUp in
            keyboardIsUp = isUp
        }
        .task(id: file.text) {
            await counts.update(for: file.text)
        }
        .toolbar {
            // Where there is room, the document's own controls sit in the
            // middle of the bar, as the editor style places them, in a glass
            // of their own that can move to the fold.
            ToolbarItem(placement: hasRoomForTwo ? .secondaryAction : .topBarTrailing) {
                modePicker
            }
            .sharedBackgroundVisibility(hasRoomForTwo ? .hidden : .automatic)
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsOutline = true
                } label: {
                    Label("Outline", systemImage: "list.bullet")
                }
            }
        }
        .sheet(isPresented: $showsOutline) {
            OutlineSheet(items: Outline.items(in: file.text)) { item in
                jump = OutlineJump(line: item.line, lineCount: SourceLines.count(in: file.text))
                showsOutline = false
            }
            .presentationDetents([.medium, .large])
        }
    }

    /// Both panes always exist and only move or hide, so switching keeps the
    /// editor's undo and scrolling and the preview's page.
    /// On an unfolded iPhone Duo the panes divide on the fold, also when the
    /// status bar takes a rail at one side and the middle of the room left
    /// is off it.
    private func panes(width: CGFloat, foldX: CGFloat?) -> some View {
        let dividerX = foldX.flatMap { (0...width).contains($0) ? $0 : nil } ?? (width / 2).rounded()
        return ZStack(alignment: .topLeading) {
            EditorView(text: $file.text, canWrite: canWrite, isShown: mode != .preview, jump: jump, sideMargin: editorMargin)
                .frame(width: mode == .split ? dividerX : width)
                .opacity(mode == .preview ? 0 : 1)
                .allowsHitTesting(mode != .preview)
                .accessibilityHidden(mode == .preview)
            PreviewView(markdown: file.text, isShown: mode != .editor, jump: jump, sideMargin: hasRoomForTwo ? 26 : 22)
                .background(Palette.bg.color)
                .frame(width: mode == .split ? width - dividerX : width)
                .offset(x: mode == .split ? dividerX : 0)
                .opacity(mode == .editor ? 0 : 1)
                .allowsHitTesting(mode != .editor)
                .accessibilityHidden(mode == .editor)
            // A Divider in a ZStack lies flat: the line between the panes
            // is drawn standing.
            if mode == .split {
                Rectangle()
                    .fill(Palette.line.color)
                    .frame(width: 1)
                    .offset(x: dividerX)
            }
        }
    }

    /// Three modes where both panes fit, as the Mac's toolbar has them: in
    /// the bar's glass, as tall as its other buttons, the chosen one on a
    /// pill. On a narrow screen there are two, so one button goes to the
    /// other, and shows where it goes.
    @ViewBuilder private var modePicker: some View {
        if hasRoomForTwo {
            HStack(spacing: 4) {
                modeButton(.editor, "Editor Only", systemImage: "doc.plaintext")
                modeButton(.split, "Editor and Preview", systemImage: "rectangle.split.2x1")
                modeButton(.preview, "Preview Only", systemImage: "doc.richtext")
            }
            .padding(4)
            .glassEffect(.regular, in: .capsule)
            // The bar keeps the modes centered in its room, so room added
            // on one side moves them by half of it, and the split icon's
            // middle line meets the fold. Measured with that room, the
            // distance stays the same as it grows.
            .padding(.leading, max(0, 2 * modesShiftToFold))
            .padding(.trailing, max(0, -2 * modesShiftToFold))
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.verticalFoldX.map { $0 - proxy.size.width / 2 } ?? 0
            } action: { shift in
                modesShiftToFold = shift
            }
        } else if mode == .preview {
            Button {
                chosenMode = .editor
            } label: {
                Label("Editor Only", systemImage: "doc.plaintext")
            }
        } else {
            Button {
                chosenMode = .preview
            } label: {
                Label("Preview Only", systemImage: "doc.richtext")
            }
        }
    }

    private func modeButton(_ target: ViewMode, _ title: LocalizedStringKey, systemImage: String) -> some View {
        Button {
            chosenMode = target
        } label: {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .font(.system(size: 19))
                .frame(width: 52, height: 36)
                .background {
                    if mode == target {
                        Capsule().fill(Color(uiColor: .tertiarySystemFill))
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(mode == target ? .isSelected : [])
    }
}

/// The document's counts, as the Mac's status bar shows them, set
/// straight on the page with no bar of its own.
private struct StatusLine: View {
    let counts: WordCountModel
    let margin: CGFloat

    var body: some View {
        HStack(spacing: 14) {
            if let words = counts.wordCount {
                Text("\(words) words")
            }
            if let characters = counts.characterCount {
                Text("\(characters) characters")
            }
            if let words = counts.wordCount, let reading = ReadingTime.label(forWordCount: words) {
                Text(reading)
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 12.5))
        .monospacedDigit()
        .foregroundStyle(Palette.muted.color)
        .lineLimit(1)
        .padding(.horizontal, margin)
        .frame(height: 34)
        .background(Palette.bg.color)
    }
}

/// Why the text can't be changed: Lauda isn't sure how the file was
/// encoded, so it never writes over it (ENCODING-01.3).
private struct LockBanner: View {
    let margin: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("This file opens read-only")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.ink.color)
            Text("Lauda isn't sure of the text encoding. Duplicate the file to edit a copy.")
                .font(.footnote)
                .foregroundStyle(Palette.ink2.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, margin)
        .padding(.vertical, 10)
        .background(Palette.codeBlock.color)
    }
}

/// The headings, indented by level. Picking one takes both panes to it.
private struct OutlineSheet: View {
    let items: [OutlineItem]
    let onSelect: (OutlineItem) -> Void

    /// A plain title and no navigation stack: inside the document's own
    /// stack, a sheet's stack showed a back button that led nowhere.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Outline")
                .font(.headline)
                .padding(.horizontal, 20)
                .padding(.top, 24)
                .padding(.bottom, 8)
            if items.isEmpty {
                ContentUnavailableView("No headings in the document", systemImage: "list.bullet")
            } else {
                let topLevel = items.map(\.level).min() ?? 1
                List(items) { item in
                    Button {
                        onSelect(item)
                    } label: {
                        Text(item.title)
                            .font(item.level == topLevel ? .body.weight(.semibold) : .body)
                            .padding(.leading, CGFloat(item.level - topLevel) * 16)
                    }
                    .foregroundStyle(.primary)
                }
                .listStyle(.plain)
            }
        }
    }
}

private extension GeometryProxy {
    /// Where the screen folds top to bottom, in this view's points, as on an
    /// iPhone Duo open like a book. Lying flat, the system still reports the
    /// fold but calls it inactive, so inactive regions count too.
    var verticalFoldX: CGFloat? {
        guard #available(iOS 27.1, *) else { return nil }
        guard let fold = reservedRegions(kind: .division, options: .includeInactive)
            .first(where: { $0.frame.height > $0.frame.width }) else { return nil }
        let margins = fold.margins
        return fold.frame.minX + margins.leading + (fold.frame.width - margins.leading - margins.trailing) / 2
    }
}
