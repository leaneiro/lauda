import AppKit
import Foundation
import Testing
@testable import Lauda

/// What a published version left stored, opened by the code of today: the
/// reader updates with everything the last version wrote, while every other
/// test starts from nothing. The fixtures are in Tests/upgrade/<version>,
/// each with an estado.md that says what the reader sees on opening.
@MainActor
struct UpgradeTests {
    @Test(.enabled(if: UpgradeFixture.latest != nil, "No fixture in Tests/upgrade yet (CONTRIBUTING.md, Tests)"))
    func theLatestFixtureOpensAsItWasLeft() throws {
        let fixture = try #require(UpgradeFixture.latest, "no fixture in Tests/upgrade")
        let documents = try fixture.placeDocuments()
        defer { try? FileManager.default.removeItem(at: documents) }
        let defaults = try fixture.defaults()
        AppSettings.registerDefaults(in: defaults)

        #expect(AppearanceMode(rawValue: defaults[AppSettings.appearanceMode]) == .dark)
        #expect(defaults[AppSettings.editorFontName] == RichState.editorFontName)
        #expect(defaults[AppSettings.editorFontSize] == RichState.editorFontSize)
        #expect(PreviewStyle.current(in: defaults) == RichState.previewStyle)

        let workspace = Workspace(defaults: defaults, showsWindow: false)
        #expect(workspace.viewMode == .previewOnly)
        #expect(workspace.splitFraction == RichState.splitFraction)
        #expect(PreviewWidth.showing(level: defaults[AppSettings.previewWidthLevel], in: workspace.viewMode) == .wide)
        #expect(defaults[AppSettings.hasShownWelcomeGuide], "the welcome guide does not open again")

        let session = OpenSession.stored(defaults: defaults)
        #expect(session.urls.map { fixture.name(of: $0) } == RichState.tabsThatComeBack)
        #expect(session.selected.map { fixture.name(of: $0) } == RichState.frontTab)

        let recents = RecentDocuments.availableURLs(defaults: defaults)
        #expect(recents.map { fixture.name(of: $0) } == RichState.recentsThatComeBack)
        #expect(RecentDocuments.menuTitles(for: recents) == RichState.recentMenuTitles)
    }
}

/// The state the fixture scenario leaves and the upgrade test expects back:
/// every preference away from its default, tabs with one in front, recent
/// files that share a name, and a file deleted since.
enum RichState {
    static let documents: [String: String] = [
        "ideas.md": "# Ideas\n\n- a tab\n",
        "notes/draft.md": "# Draft in notes\n\nThe tab in front.\n",
        "archive/draft.md": "# Draft in the archive\n\nRecent, not open.\n",
        "Diário de bordo 🚢.md": "# Diário de bordo\n\nAcento, espaço e emoji no nome.\n",
        "gone.md": "# Gone\n\nDeleted after the app stored it.\n",
    ]
    static let deleted = "gone.md"

    /// In tab order, the deleted file among them.
    static let tabs = ["ideas.md", "gone.md", "notes/draft.md", "Diário de bordo 🚢.md"]
    static let frontTab = "notes/draft.md"
    static let tabsThatComeBack = tabs.filter { $0 != deleted }

    /// Most recent first.
    static let recents = ["notes/draft.md", "archive/draft.md", "Diário de bordo 🚢.md", "gone.md", "ideas.md"]
    static let recentsThatComeBack = recents.filter { $0 != deleted }
    static let recentMenuTitles = ["…/notes/draft.md", "…/archive/draft.md", "Diário de bordo 🚢.md", "ideas.md"]

    static let appearance = AppearanceMode.dark
    static let editorFontName = "Menlo"
    static let editorFontSize = 16.0
    static let previewStyle = PreviewStyle(fontName: FontOption.systemSerif, fontSize: 18, lineHeight: 1.8, strictLineBreaks: true)
    static let splitFraction = 0.62
    static let previewWidth = PreviewWidth.wide
}

extension OpenDocumentsSuites {
    /// The fixture of the version being published: the app used until it
    /// leaves the rich state, and what it stored written to the folder
    /// UPGRADE_FIXTURE_OUT names, which becomes Tests/upgrade/<version>.
    /// Only runs when that is set, on the tag being published.
    @MainActor
    @Suite(.serialized, .enabled(if: UpgradeFixture.outputFolder != nil))
    struct UpgradeFixtureScenario {
        @Test func leaveTheRichState() async throws {
            let output = try #require(UpgradeFixture.outputFolder)
            let version = try UpgradeFixture.publishedVersion()
            let folder = UpgradeFixture.documentsFolder(for: version)
            try? FileManager.default.removeItem(at: folder)
            defer { try? FileManager.default.removeItem(at: folder) }
            for (name, text) in RichState.documents {
                let url = folder.appendingPathComponent(name)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(text.utf8).write(to: url)
            }

            _ = NSApplication.shared
            let defaults = TestDefaults()
            defaults[AppSettings.appearanceMode] = RichState.appearance.rawValue
            defaults[AppSettings.editorFontName] = RichState.editorFontName
            defaults[AppSettings.editorFontSize] = RichState.editorFontSize
            defaults[AppSettings.previewFontName] = RichState.previewStyle.fontName
            defaults[AppSettings.previewFontSize] = RichState.previewStyle.fontSize
            defaults[AppSettings.previewLineHeight] = RichState.previewStyle.lineHeight
            defaults[AppSettings.strictLineBreaks] = RichState.previewStyle.strictLineBreaks
            defaults[AppSettings.previewWidthLevel] = RichState.previewWidth.rawValue
            defaults[AppSettings.hasShownWelcomeGuide] = true

            let workspace = Workspace(defaults: defaults, showsWindow: false)
            MarkdownDocument.host = workspace
            defer { MarkdownDocument.host = nil }
            var open: [String: MarkdownDocument] = [:]
            for name in RichState.tabs {
                let document = try MarkdownDocument(contentsOf: folder.appendingPathComponent(name), ofType: "net.daringfireball.markdown")
                workspace.add(document)
                open[name] = document
            }
            workspace.select(try #require(open[RichState.frontTab]))
            for name in RichState.recents.reversed() {
                RecentDocuments.note(folder.appendingPathComponent(name), defaults: defaults)
            }
            workspace.viewMode = .previewOnly
            workspace.splitFraction = RichState.splitFraction

            // Before any tab closes: closing is the reader closing tabs, and
            // the session would follow.
            let plist = try PropertyListSerialization.data(fromPropertyList: defaults.written, format: .xml, options: 0)
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            try plist.write(to: output.appendingPathComponent(UpgradeFixture.domainFile))
            for name in RichState.documents.keys where name != RichState.deleted {
                let copy = output.appendingPathComponent(UpgradeFixture.documentsName).appendingPathComponent(name)
                try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: folder.appendingPathComponent(name), to: copy)
            }
            for document in open.values {
                document.close()
            }
        }
    }
}

/// One version's fixture in Tests/upgrade.
struct UpgradeFixture {
    let version: String
    private let folder: URL

    static let domainFile = "com.carneirolabs.lauda.plist"
    static let documentsName = "documents"

    nonisolated static var outputFolder: URL? {
        ProcessInfo.processInfo.environment["UPGRADE_FIXTURE_OUT"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    private static let testsFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    /// The newest version with a fixture, compared as versions are.
    static var latest: UpgradeFixture? {
        let upgrade = testsFolder.appendingPathComponent("upgrade", isDirectory: true)
        let versions = (try? FileManager.default.contentsOfDirectory(atPath: upgrade.path)) ?? []
        let newest = versions
            .filter { $0.first?.isNumber == true }
            .max { $0.compare($1, options: .numeric) == .orderedAscending }
        return newest.map { UpgradeFixture(version: $0, folder: upgrade.appendingPathComponent($0, isDirectory: true)) }
    }

    /// The version in the app's Info.plist, which the fixture is named after.
    static func publishedVersion() throws -> String {
        let info = testsFolder.deletingLastPathComponent().appendingPathComponent("Support/Info.plist")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: info), format: nil) as? [String: Any]
        return try #require(plist?["CFBundleShortVersionString"] as? String)
    }

    /// Bookmarks hold a file's path, so a fixture's documents live at a path
    /// every Mac has, the same when the fixture is made and when it is read,
    /// rather than in a folder named afresh for each run.
    static func documentsFolder(for version: String) -> URL {
        URL(fileURLWithPath: "/tmp/lauda-upgrade-\(version)", isDirectory: true)
    }

    /// The documents back where the stored bookmarks point.
    func placeDocuments() throws -> URL {
        let destination = Self.documentsFolder(for: version)
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.copyItem(at: folder.appendingPathComponent(Self.documentsName), to: destination)
        return destination
    }

    /// The stored preferences, in preferences of the test's own.
    func defaults() throws -> TestDefaults {
        let data = try Data(contentsOf: folder.appendingPathComponent(Self.domainFile))
        let stored = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let defaults = TestDefaults()
        for (key, value) in stored {
            defaults.set(value, forKey: key)
        }
        return defaults
    }

    /// A file's path inside the documents folder, as RichState names it.
    func name(of url: URL) -> String {
        let base = Self.documentsFolder(for: version).canonicalPath + "/"
        let path = url.canonicalPath
        return path.hasPrefix(base) ? String(path.dropFirst(base.count)) : path
    }
}
