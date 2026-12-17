import SwiftUI
import UniformTypeIdentifiers
import LaudaCore

/// The app's first screen and where the editor goes back to: Lauda's own
/// list of documents instead of the system's document browser (IPHONE-01.1).
/// A file opened from outside goes straight to the editor and stays out of
/// the list (IPHONE-01.5).
/// A file open in the editor, and whether New Document just made it.
struct DocumentRoute: Hashable {
    let url: URL
    var isNew = false
}

struct LibraryRoot: View {
    @State private var library = Library()
    @State private var path: [DocumentRoute] = []
    /// The selected document's path. It outlives the editor and the
    /// folding, so going back or opening the phone finds it again
    /// (LIBRARY-05).
    @State private var selection: String?
    @State private var topRow: String?
    @State private var isBrowsing = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack(path: $path) {
            LibraryScreen(
                library: library,
                selection: $selection,
                topRow: $topRow,
                open: { open($0) },
                create: create,
                browse: { isBrowsing = true }
            )
            // Whether the file is new rides along in the path: kept apart, it
            // reached the editor a moment late.
            .navigationDestination(for: DocumentRoute.self) { route in
                // A file of its own each: the duplicate takes the original's
                // place in the path, and must not inherit its session.
                DocumentHost(url: route.url, isNew: route.isNew, library: library, replace: replaceOpenDocument) { final in
                    documentClosed(opened: route.url, endedAt: final)
                }
                .id(route)
            }
        }
        .fileImporter(isPresented: $isBrowsing, allowedContentTypes: MarkdownFile.readableContentTypes) { result in
            if case .success(let url) = result {
                path.append(DocumentRoute(url: url))
            }
        }
        .onOpenURL { url in
            path = [DocumentRoute(url: url)]
        }
        // Files the Files app put in the folder meanwhile.
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active { library.reload() }
        }
    }

    /// A document of the list, which becomes the selected one.
    private func open(_ url: URL, isNew: Bool = false) {
        selection = url.path
        path.append(DocumentRoute(url: url, isNew: isNew))
    }

    /// A duplicate opens in the original's place, selected (IPHONE-07.4).
    private func replaceOpenDocument(with url: URL) {
        selection = url.path
        if !path.isEmpty {
            path[path.count - 1] = DocumentRoute(url: url)
        }
    }

    /// A renamed document stays the selected one, under its new name
    /// (IPHONE-07.2).
    private func documentClosed(opened: URL, endedAt final: URL) {
        if selection == opened.path {
            selection = final.path
        }
        library.reload()
    }

    private func create() {
        guard let url = try? library.createDocument() else { return }
        open(url, isNew: true)
    }
}

struct LibraryScreen: View {
    let library: Library
    @Binding var selection: String?
    @Binding var topRow: String?
    let open: (URL) -> Void
    let create: () -> Void
    let browse: () -> Void

    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass

    /// The same rule as the editor's (IPHONE-02): room both ways.
    private var hasRoomForTwo: Bool { widthClass == .regular && heightClass == .regular }

    /// With two panes one document is always selected, the newest when the
    /// reader picked none, so the preview is never blank (LIBRARY-02.3).
    /// With one pane no row is marked, though the choice is kept.
    private var selectedEntry: DocumentEntry? {
        let picked = library.entries.first { $0.url.path == selection }
        return hasRoomForTwo ? picked ?? library.entries.first : nil
    }

    var body: some View {
        GeometryReader { proxy in
            if let fold = proxy.foldAcross {
                // Reading on the standing half, touching on the base, and
                // the same open flat and held upright, where side by side
                // each column would be too narrow (LIBRARY-02.6).
                VStack(spacing: 0) {
                    readingSide(aboveList: true, besideRail: proxy.hasStatusRail)
                        .frame(height: fold.lowerBound)
                    Color.clear
                        .frame(height: fold.upperBound - fold.lowerBound)
                    list(width: proxy.size.width, inGrid: true, belowRail: false)
                }
            } else {
                HStack(spacing: 0) {
                    list(width: proxy.size.width, inGrid: false, belowRail: proxy.hasStatusRail)
                        .frame(width: hasRoomForTwo ? listWidth(proxy) : proxy.size.width)
                    if hasRoomForTwo {
                        Rectangle()
                            .fill(Palette.line.color)
                            .frame(width: 1)
                            .ignoresSafeArea()
                        readingSide(aboveList: false, besideRail: proxy.hasStatusRail)
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder private func readingSide(aboveList: Bool, besideRail: Bool) -> some View {
        if library.entries.isEmpty {
            BrandSide()
        } else {
            LibraryPreview(entry: selectedEntry, isAboveList: aboveList, actionsInRail: besideRail, open: open)
        }
    }

    /// Up to the fold on an unfolded iPhone Duo, half the screen elsewhere.
    private func listWidth(_ proxy: GeometryProxy) -> CGFloat {
        let half = (proxy.size.width / 2).rounded()
        guard let fold = proxy.verticalFoldX, (0...proxy.size.width).contains(fold) else { return half }
        return fold
    }

    /// With the status bar in a rail at the side, the system centers its own
    /// bars on a line this far down, the one through the camera of the iPhone
    /// Duo's outer screen (measured in the simulator, closed and open flat).
    /// The header keeps to that line, as the editor's title does.
    static let railBarLine: CGFloat = 48

    private func list(width: CGFloat, inGrid: Bool, belowRail: Bool) -> some View {
        let leading: CGFloat = hasRoomForTwo ? 22 : (width < 420 ? 12 : 14)
        let trailing: CGFloat = hasRoomForTwo ? 18 : leading
        return VStack(alignment: .leading, spacing: 12) {
            header
                .padding(.leading, leading + 14)
                .padding(.trailing, trailing)
            if library.entries.isEmpty {
                EmptyLibrary(showsDropCap: !hasRoomForTwo, create: create, browse: browse)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    // The laptop's base takes two columns, in the list's
                    // order from left to right.
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: inGrid ? 2 : 1), spacing: 4) {
                        ForEach(library.entries) { entry in
                            DocumentRow(
                                entry: entry,
                                isSelected: entry.url == selectedEntry?.url,
                                tap: { tap(entry) },
                                open: { open(entry.url) }
                            )
                            .id(entry.url.path)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.leading, leading)
                    .padding(.trailing, trailing)
                    .padding(.bottom, 24)
                }
                .scrollPosition(id: $topRow, anchor: .top)
            }
        }
        .padding(.top, belowRail ? Self.railBarLine - GlassCircleButton.diameter / 2 : 8)
        .background {
            LinearGradient(colors: [Palette.paperTop.color, Palette.paperBottom.color], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Documents")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Palette.ink.color)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            GlassCircleButton("Browse Files", systemImage: "folder", action: browse)
            GlassCircleButton("New Document", systemImage: "plus", action: create)
        }
    }

    /// One pane: the row opens. Two panes: the first tap selects and a
    /// second one opens (LIBRARY-02.4, LIBRARY-03.2).
    private func tap(_ entry: DocumentEntry) {
        if hasRoomForTwo && entry.url != selectedEntry?.url {
            selection = entry.url.path
        } else {
            open(entry.url)
        }
    }
}

/// A document's name, its first line of text and when it changed, with the
/// selection's fill and its Open button where two panes show.
private struct DocumentRow: View {
    let entry: DocumentEntry
    let isSelected: Bool
    let tap: () -> Void
    let open: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: tap) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.ink.color)
                        .lineLimit(1)
                    if !entry.excerpt.isEmpty {
                        Text(entry.excerpt)
                            .font(.system(size: 14))
                            .foregroundStyle(Palette.ink2.color)
                            .lineLimit(1)
                    }
                    Text(entry.details())
                        .font(.system(size: 12.5))
                        .foregroundStyle(Palette.ink2.color)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            if isSelected {
                GlassCircleButton("Open", systemImage: "chevron.right", action: open)
            }
        }
        .padding(.vertical, 11)
        .padding(.horizontal, 14)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 16).fill(Palette.selected.color)
            }
        }
    }
}

/// The selected document, read only. A tap anywhere on it, a link too,
/// opens it (LIBRARY-03), and so does Edit. Share sends the file itself.
private struct LibraryPreview: View {
    let entry: DocumentEntry?
    /// Above the list the page takes the screen's width, with wider margins.
    /// Beside it, it is a column.
    let isAboveList: Bool
    /// Where the status bar has a rail at the side, the actions stand in it,
    /// one over the other, the preview takes the whole width up to it, and
    /// its first heading keeps to the header's line.
    let actionsInRail: Bool
    let open: (URL) -> Void
    @State private var text = ""

    /// On the laptop's standing half, with the clock in the bar above, the
    /// actions sit at the top, side by side. Elsewhere they stand at the
    /// edge, one over the other.
    private var actionsOnTop: Bool { isAboveList && !actionsInRail }

    private var previewTopPadding: CGFloat {
        if actionsInRail { return LibraryScreen.railBarLine - Self.firstHeadingMiddle }
        return isAboveList ? 44 : 0
    }

    var body: some View {
        ZStack(alignment: actionsOnTop ? .topTrailing : .trailing) {
            Palette.bg.color.ignoresSafeArea()
            if let entry {
                PreviewView(markdown: text, isShown: true, jump: nil, sideMargin: isAboveList ? 44 : 26, folder: entry.url.deletingLastPathComponent()) {
                    open(entry.url)
                }
                .padding(.trailing, isAboveList || actionsInRail ? 0 : 52)
                .padding(.top, previewTopPadding)
                actions(for: entry)
                    .padding(.trailing, actionsInRail ? Self.railItemsCenter - Self.actionsWidth / 2 : 14)
                    .padding(.top, actionsOnTop ? 8 : 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: actionsOnTop ? .topTrailing : .trailing)
                    .ignoresSafeArea(.container, edges: actionsInRail ? .trailing : [])
            }
        }
        // Read again whenever the list did: the name, the date or the size
        // of the selected document changed.
        .task(id: entry) {
            guard let entry, let data = try? Data(contentsOf: entry.url) else {
                text = ""
                return
            }
            text = TextEncoding.decode(data).text
        }
    }

    /// How far down the page a first heading's middle sits (measured), to
    /// bring it onto the header's line beside the rail.
    private static let firstHeadingMiddle: CGFloat = 39.5

    /// How far from the screen's edge the rail's clock, the camera and the
    /// system's own buttons in the rail are centered (measured in the
    /// simulator), and so the actions too.
    private static let railItemsCenter: CGFloat = 48
    private static let actionsPadding: CGFloat = 4
    private static let actionsWidth = GlassCircleButton.diameter + 2 * actionsPadding

    private func actions(for entry: DocumentEntry) -> some View {
        let layout = actionsOnTop ? AnyLayout(HStackLayout(spacing: 4)) : AnyLayout(VStackLayout(spacing: 4))
        return layout {
            Button {
                open(entry.url)
            } label: {
                Label("Edit", systemImage: "pencil")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 19))
                    .foregroundStyle(Palette.ink.color)
                    .frame(width: GlassCircleButton.diameter, height: GlassCircleButton.diameter)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            ShareLink(item: entry.url) {
                Label("Share", systemImage: "square.and.arrow.up")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 19))
                    .foregroundStyle(Palette.ink.color)
                    .frame(width: GlassCircleButton.diameter, height: GlassCircleButton.diameter)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(Self.actionsPadding)
        .glassEffect(.regular, in: .capsule)
    }
}

/// No document in the folder yet: what to do next (LIBRARY-06.1). With one
/// pane the drop cap comes along at half its size, and no slogan, since
/// there is no left and right (LIBRARY-06.3).
private struct EmptyLibrary: View {
    let showsDropCap: Bool
    let create: () -> Void
    let browse: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if showsDropCap {
                DropCap(scale: 0.5)
                    .padding(.bottom, 22)
            }
            Text("No documents yet")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Palette.ink.color)
            Text("Start a new one, or open a Markdown file you already have.")
                .font(.system(size: 15))
                .foregroundStyle(Palette.ink2.color)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
                .padding(.top, 6)
            VStack(spacing: 10) {
                wideButton("New Document", systemImage: "plus", action: create)
                wideButton("Browse Files", systemImage: "folder", action: browse)
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.top, 20)
        }
        .padding(.horizontal, 24)
    }

    /// Both as wide as the wider label, and never under 220 points.
    private func wideButton(_ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Palette.ink.color)
                .frame(minWidth: 220, maxWidth: .infinity, minHeight: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}

/// Where the preview goes while there is no document: the drop cap and the
/// slogan (LIBRARY-06.2).
private struct BrandSide: View {
    var body: some View {
        ZStack {
            Palette.bg.color.ignoresSafeArea()
            VStack(spacing: 26) {
                DropCap()
                Text("Write on the left. Read on the right.")
                    .font(.custom(DropCap.fontName, size: 21))
                    .foregroundStyle(Palette.ink2.color)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
        }
    }
}

/// A round glass button with an icon, 44 points across, its name for
/// VoiceOver only.
struct GlassCircleButton: View {
    static let diameter: CGFloat = 44

    let title: LocalizedStringKey
    let systemImage: String
    let action: () -> Void

    init(_ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .font(.system(size: 19))
                .foregroundStyle(Palette.ink.color)
                .frame(width: Self.diameter, height: Self.diameter)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
    }
}

/// The editor for one file: it opens the file, shows it, and when the
/// reader goes back, saves what changed and closes it before telling the
/// list where the file ended up (LIBRARY-05.2). The title is the file's
/// name and opens the document's menu (IPHONE-07).
struct DocumentHost: View {
    let url: URL
    let isNew: Bool
    let library: Library
    /// Opens another file in this one's place: its duplicate.
    let replace: (URL) -> Void
    let closed: (URL) -> Void

    @State private var session: DocumentSession?
    @State private var isRenaming = false
    @State private var draft = ""
    @State private var draftSelection: TextSelection?
    @State private var isSharing = false
    @State private var width: CGFloat = 0
    @State private var foldShift: CGFloat = 0
    @FocusState private var isEditingName: Bool
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass

    private var name: String { session?.name ?? url.deletingPathExtension().lastPathComponent }

    var body: some View {
        Group {
            if let session, session.state == .open {
                DocumentScreen(file: Bindable(session).file, folder: session.url.deletingLastPathComponent(), saveStatus: session.saveStatus, systemAllowsEditing: true)
            } else if session?.state == .failed {
                ContentUnavailableView("Lauda couldn't open this file", systemImage: "exclamationmark.triangle")
            } else {
                ProgressView()
            }
        }
        .onGeometryChange(for: CGSize.self) { proxy in
            CGSize(width: proxy.size.width, height: proxy.foldShift)
        } action: { measured in
            width = measured.width
            foldShift = measured.height
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarRole(.editor)
        .toolbar(removing: .title)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                title
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .sheet(isPresented: $isSharing) {
            if let session {
                ShareSheet(url: session.url)
                    .presentationDetents([.medium, .large])
            }
        }
        .task {
            guard session == nil else { return }
            let opened = DocumentSession(url: url, isNew: isNew)
            session = opened
            await opened.open()
        }
        .onDisappear {
            Task {
                await session?.close()
                closed(session?.url ?? url)
            }
        }
    }

    /// As wide as the bar leaves between the back button and the modes, so
    /// a long name ends in "…" and never pushes the modes off the middle
    /// (IPHONE-02.7, IPHONE-07.1). With two panes the modes are 144 points
    /// wide in the middle, plus the room that takes them to the fold. With
    /// one pane they stand at the end, 96 points wide, with the Outline
    /// button. Measured on the Duo held upright: the title starts 90 points
    /// from the edge, after the back button and the bar's own padding, and
    /// the bar moves the modes unless 24 points stay free before them.
    private var titleRoom: CGFloat {
        let titleStart: CGFloat = 90
        let gap: CGFloat = 24
        let room = widthClass == .regular && heightClass == .regular
            ? width / 2 - 72 - abs(foldShift) - titleStart - gap
            : width - titleStart - (96 + 8 + 44 + 20) - gap
        return max(room, 60)
    }

    @ViewBuilder private var title: some View {
        if isRenaming {
            TextField("Name", text: $draft, selection: $draftSelection)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.ink.color)
                .focused($isEditingName)
                .submitLabel(.done)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .frame(width: titleRoom)
                .onSubmit(commitRename)
                // The whole name selected once the field has the keyboard,
                // so typing replaces it (IPHONE-07.2). Set before that, the
                // selection doesn't take.
                .onChange(of: isEditingName) {
                    if isEditingName {
                        draftSelection = TextSelection(range: draft.startIndex..<draft.endIndex)
                    } else {
                        commitRename()
                    }
                }
        } else {
            Menu {
                Button("Rename", systemImage: "pencil", action: startRename)
                Button("Duplicate", systemImage: "plus.square.on.square", action: duplicate)
                Button("Share", systemImage: "square.and.arrow.up", action: share)
            } label: {
                HStack(spacing: 4) {
                    Text(name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Palette.ink.color)
                // Capped here, inside the label: a width set on the menu
                // from outside, the bar didn't keep, and a long name ran
                // under the modes.
                .frame(maxWidth: titleRoom, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .disabled(session?.state != .open)
        }
    }

    /// The name in a field on the bar, all of it selected (IPHONE-07.2).
    private func startRename() {
        draft = name
        isRenaming = true
        isEditingName = true
    }

    /// Return or a tap elsewhere. A name the folder can't take leaves the
    /// old one (IPHONE-07.3).
    private func commitRename() {
        guard isRenaming else { return }
        isRenaming = false
        let newName = draft
        Task { await session?.rename(to: newName) }
    }

    private func duplicate() {
        guard let session, let copy = try? session.duplicate(into: library) else { return }
        replace(copy)
    }

    private func share() {
        Task {
            await session?.save()
            isSharing = true
        }
    }
}

/// The system's share sheet with one file.
private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
