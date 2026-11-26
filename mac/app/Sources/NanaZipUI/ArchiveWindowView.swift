import NanaZipKit
import QuickLook
import SwiftUI

/// Everything inside an archive's window.
public struct ArchiveWindowView: View {
    @Bindable var session: ArchiveSession
    /// Asks where to extract, then extracts the given entries; nil means all.
    var extract: (Set<ArchiveSession.NodeID>?) -> Void
    /// Opens another archive dropped onto this window.
    var open: (URL) -> Void
    @State private var failuresShown: OperationReport?

    public init(session: ArchiveSession, extract: @escaping (Set<ArchiveSession.NodeID>?) -> Void,
                open: @escaping (URL) -> Void = { _ in }) {
        self.session = session
        self.extract = extract
        self.open = open
    }

    public var body: some View {
        NavigationSplitView {
            FolderSidebar(session: session)
                .navigationSplitViewColumnWidth(min: 170, ideal: 220, max: 380)
        } detail: {
            VStack(spacing: 0) {
                ArchiveSummaryHeader(session: session, extract: extract)
                Divider()
                FileTable(session: session, extract: { extract($0) })
                Divider()
                BottomBar(session: session, showFailures: { failuresShown = $0 })
            }
            .navigationTitle(session.folder == ArchiveTree.rootID ? session.name : session.tree[session.folder].name)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    ControlGroup {
                        Button { session.goBack() } label: { Label("Back", systemImage: "chevron.left") }
                            .disabled(!session.canGoBack)
                        Button { session.goForward() } label: { Label("Forward", systemImage: "chevron.right") }
                            .disabled(!session.canGoForward)
                    }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { session.test() } label: { Label("Test Archive", systemImage: "checkmark.shield") }
                        .help("Check the archive for errors")
                        .disabled(session.isBusy)
                    Button { session.preview(session.selection) } label: { Label("Quick Look", systemImage: "eye") }
                        .help("Preview the selected file")
                        .disabled(session.isBusy || !session.canPreviewSelection)
                }
            }
            .searchable(text: $session.searchText, placement: .toolbar, prompt: Text("Search"))
        }
        .sheet(item: $session.prompt) { prompt in
            switch prompt {
            case .password(let reply):
                PasswordSheet(archiveName: session.name, reply: reply)
            case .overwrite(let details, let reply):
                OverwriteSheet(prompt: details, reply: reply)
            }
        }
        .sheet(item: $failuresShown) { FailuresSheet(report: $0) }
        .dropDestination(for: URL.self) { urls, _ in
            urls.forEach(open)
            return !urls.isEmpty
        }
        .quickLookPreview($session.previewURL)
        .onChange(of: session.previewURL) { _, url in
            if url == nil { session.discardPreview() }
        }
    }
}
