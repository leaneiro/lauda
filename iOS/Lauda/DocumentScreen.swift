import SwiftUI
import LaudaCore

/// Which panes the document shows. Both side by side only where there is
/// room for two (an unfolded iPhone Duo, an iPad). Elsewhere the editor and
/// the preview take turns.
enum ViewMode: String {
    case editor, split, preview
}

struct DocumentScreen: View {
    @Binding var file: MarkdownFile
    /// Where the file is, for the images it names by a relative path.
    let folder: URL?
    /// Shown at the right of the counts (IPHONE-06.3).
    var saveStatus: SaveStatus = .saved(date: nil)
    /// False when the system opens the file for reading only.
    let systemAllowsEditing: Bool

    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass
    @AppStorage("viewMode") private var chosenMode = ViewMode.editor
    @State private var showsOutline = false
    @State private var scrollLink = ScrollLink()
    /// Whether the panes scroll together, which the chain between them
    /// flips; a document opens with them joined (IPHONE-10.9).
    @State private var panesLinked = true
    /// Whether each pane has more than fits in it: the chain shows only
    /// while both have (IPHONE-10.5).
    @State private var editorScrolls = false
    @State private var previewScrolls = false
    @State private var counts = WordCountModel()
    @State private var modesShiftToFold: CGFloat = 0
    @State private var shiftsMeasured: (beforeLast: CGFloat, last: CGFloat) = (.nan, .nan)
    @State private var keyboardIsUp = false
    @State private var keys = EditorKeys()
    /// Half folded and held upright, like a laptop (IPHONE-09).
    @State private var isLaptop = false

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
            if let fold = proxy.laptopFold {
                laptop(width: proxy.size.width, fold: fold)
            } else {
                panes(width: proxy.size.width, foldX: proxy.verticalFoldX)
            }
        }
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.laptopFold != nil
        } action: { bent in
            isLaptop = bent
        }
        // On the laptop the keyboard comes up on the base, under the keys,
        // and the writing above the fold stays where it is.
        .ignoresSafeArea(isLaptop ? .keyboard : [], edges: .bottom)
        // The editor and the page share one background, as on the Mac, also
        // under the panes while they grow after the keyboard goes down.
        .background(Palette.bg.color)
        .safeAreaInset(edge: .top, spacing: 0) {
            if !file.canWrite { LockBanner(margin: editorMargin) }
        }
        // With one pane the keyboard needs the room, so the counts step
        // aside while it is up.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isLaptop && (hasRoomForTwo || !keyboardIsUp) {
                StatusLine(counts: counts, saveStatus: saveStatus, margin: editorMargin)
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
        // The pane that comes on screen goes where the other was, and side
        // by side the panes scroll together (IPHONE-02.5, IPHONE-10).
        .onChange(of: mode, initial: true) { _, mode in
            scrollLink.showPanes(editor: mode != .preview, preview: mode != .editor)
        }
        .onChange(of: panesLinked) { _, linked in
            scrollLink.setLinked(linked)
        }
        .keepsTheBarUp()
        .toolbar {
            // Where there is room, the document's own controls sit in the
            // middle of the bar, as the editor style places them, in a glass
            // of their own that can move to the fold.
            ToolbarItem(placement: hasRoomForTwo ? .secondaryAction : .topBarTrailing) {
                modePicker
            }
            .sharedBackgroundVisibility(.hidden)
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
                scrollLink.jump(.navigation(toLine: item.line, lineCount: SourceLines.count(in: file.text)))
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
            EditorView(text: $file.text, canWrite: canWrite, isShown: mode != .preview, link: scrollLink, sideMargin: editorMargin, keys: keys, showsKeyRow: !isLaptop, onScrollable: { editorScrolls = $0 })
                .frame(width: mode == .split ? dividerX : width)
                .opacity(mode == .preview ? 0 : 1)
                .allowsHitTesting(mode != .preview)
                .accessibilityHidden(mode == .preview)
            PreviewView(markdown: file.text, isShown: mode != .editor, link: scrollLink, sideMargin: hasRoomForTwo ? 26 : 22, folder: folder, onScrollable: { previewScrolls = $0 })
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
            if mode == .split && editorScrolls && previewScrolls {
                PaneChain(linked: $panesLinked)
                    .frame(maxHeight: .infinity)
                    .offset(x: dividerX - GlassCircleButton.diameter / 2)
            }
        }
    }

    /// The laptop: the bar, the panes and the counts on the standing half,
    /// and the keys on the base just below the fold (IPHONE-09.1).
    private func laptop(width: CGFloat, fold: ClosedRange<CGFloat>) -> some View {
        let keysAboveTheFold = keyboardIsUp ? KeyRow.height : 0
        return VStack(spacing: 0) {
            // Pinned to the left: the panes lay themselves out from there,
            // and a stack would center them.
            panes(width: width, foldX: nil)
                .frame(width: width, height: max(fold.lowerBound - StatusLine.height - keysAboveTheFold, 0), alignment: .topLeading)
                .clipped()
            StatusLine(counts: counts, saveStatus: saveStatus, margin: editorMargin)
            // The screen's keyboard, with its row of suggestions as in every
            // other posture, takes nearly all of the base on the iPhone Duo's
            // simulator (445 of its 455 points, where the handoff assumed
            // 346): while it is up, the row of keys stands at the foot of
            // the standing half, right above the fold, and the deck comes
            // back on the base when it goes down. The row is ours and not
            // the keyboard's accessory, so it keeps under the counts.
            if keyboardIsUp {
                KeyRow(keys: keys)
                    .frame(height: KeyRow.height)
            }
            Color.clear
                .frame(height: fold.upperBound - fold.lowerBound)
            if !keyboardIsUp {
                KeyDeck(keys: keys, isEnabled: canWrite && mode != .preview)
            }
            Spacer(minLength: 0)
        }
    }

    /// The view modes as one glass capsule of icon segments, the chosen one
    /// on a pill (IPHONE-02.1, IPHONE-02.2): the Mac's three where both
    /// panes fit, in the middle of the bar, and the editor and the preview
    /// where they take turns.
    private var modePicker: some View {
        HStack(spacing: 0) {
            modeButton(.editor, "Editor Only", systemImage: "doc.plaintext")
            if hasRoomForTwo {
                modeButton(.split, "Editor and Preview", systemImage: "rectangle.split.2x1")
            }
            modeButton(.preview, "Preview Only", systemImage: "doc.richtext")
        }
        .glassEffect(.regular, in: .capsule)
        // On an unfolded iPhone Duo the modes meet the fold, by Leandro's
        // request of 16/12 (IPHONE-02.7). The bar keeps them centered in its
        // room, so room added on one side moves them by half of it, and the
        // split icon's middle line meets the fold. Measured with that room,
        // the distance stays the same as it grows, as long as nothing else
        // pushes the modes: the title keeps clear of them (DocumentHost).
        // When the bar does push them, as while the name is being edited,
        // each distance makes the next one, and jumping to it swung between
        // two places forever: when a measure comes back to the one before
        // last, the modes settle halfway.
        .padding(.leading, hasRoomForTwo ? max(0, 2 * modesShiftToFold) : 0)
        .padding(.trailing, hasRoomForTwo ? max(0, -2 * modesShiftToFold) : 0)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.foldShift
        } action: { shift in
            guard abs(shift - modesShiftToFold) > 0.5 else { return }
            let swingsBack = abs(shift - shiftsMeasured.beforeLast) < 0.5
            shiftsMeasured = (beforeLast: shiftsMeasured.last, last: shift)
            modesShiftToFold = swingsBack ? ((modesShiftToFold + shift) / 2).rounded() : shift
        }
    }

    /// 48 by 44 points, the pill 4 points in, the chosen icon in ink and the
    /// others a step lighter. Choosing the mode already shown changes
    /// nothing, so Split chosen on a wide screen survives a look at the
    /// narrow one (IPHONE-02.4).
    private func modeButton(_ target: ViewMode, _ title: LocalizedStringKey, systemImage: String) -> some View {
        Button {
            if mode != target { chosenMode = target }
        } label: {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .font(.system(size: 19))
                .foregroundStyle(mode == target ? Palette.ink.color : Palette.ink2.color)
                .frame(width: 48, height: 44)
                .background {
                    if mode == target {
                        Capsule().fill(Palette.segmentSelected.color).padding(4)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(mode == target ? .isSelected : [])
    }
}

private extension View {
    /// Keeps the bar up however the text scrolls, with one pane or two, so
    /// the modes and the outline stay in reach (IPHONE-02). iOS 27 tucks the
    /// bar away as the text scrolls down and brings it back as it scrolls
    /// up, moving the panes' top edge each time: side by side, every scroll
    /// the follower made moved the panes, which the leader then took for
    /// scrolling, and the two went on taking turns (measured on the iPhone
    /// Duo's simulator).
    @ViewBuilder func keepsTheBarUp() -> some View {
        if #available(iOS 27.0, *) {
            toolbarMinimizationBehavior(.never, for: .navigationBar)
        } else {
            self
        }
    }
}

/// The chain in the middle of the line between the panes, as on the Mac's
/// divider: closed while the panes scroll together, open while each scrolls
/// on its own (IPHONE-10.5 to IPHONE-10.8). With no pointer to bring it up,
/// it stays in view while both panes have something to scroll.
private struct PaneChain: View {
    @Binding var linked: Bool

    /// How the Mac's toolbar symbols, the chain among them, change state.
    private static let change = Animation.spring(response: 0.28, dampingFraction: 0.75)

    var body: some View {
        Button {
            linked.toggle()
        } label: {
            ChainIcon(linked: linked, ink: Palette.ink.color, change: Self.change)
                .frame(width: GlassCircleButton.diameter, height: GlassCircleButton.diameter)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(title)
    }

    /// What a tap does (IPHONE-10.6).
    private var title: LocalizedStringKey {
        linked ? "Scroll the panes separately" : "Scroll the panes together"
    }
}

/// The document's counts, as the Mac's status bar shows them, set
/// straight on the page with no bar of its own.
private struct StatusLine: View {
    let counts: WordCountModel
    let saveStatus: SaveStatus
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
            Text(saveStatus.label)
        }
        .font(.system(size: 12.5))
        .monospacedDigit()
        .foregroundStyle(Palette.muted.color)
        .lineLimit(1)
        .padding(.horizontal, margin)
        .frame(height: Self.height)
        .background(Palette.bg.color)
    }

    static let height: CGFloat = 34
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
