import NanaZipKit
import SwiftUI

// PROTOTYPE (ticket 07). Finder-style: folder tree in a sidebar, table on the right.

private struct FolderNode: Identifiable {
    let id: ArchiveTree.NodeID
    let name: String
    let children: [FolderNode]?
}

private func folderNodes(_ tree: ArchiveTree, under id: ArchiveTree.NodeID) -> [FolderNode]? {
    let folders = tree[id].children.filter { tree[$0].isDirectory }
        .sorted { tree[$0].name.localizedStandardCompare(tree[$1].name) == .orderedAscending }
    return folders.isEmpty ? nil : folders.map { FolderNode(id: $0, name: tree[$0].name, children: folderNodes(tree, under: $0)) }
}

struct LayoutA: View {
    @Bindable var session: ArchiveSession

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { Optional(session.folder) }, set: { if let id = $0 { session.go(to: id) } })) {
                Section("Archive") {
                    Label(session.name, systemImage: "doc.zipper").tag(ArchiveTree.rootID)
                }
                Section("Folders") {
                    OutlineGroup(folderNodes(session.tree, under: ArchiveTree.rootID) ?? [], children: \.children) { node in
                        Label(node.name, systemImage: "folder").tag(node.id)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 220)
        } detail: {
            VStack(spacing: 0) {
                FileTable(session: session, extract: { _ in })
                Divider()
                HStack {
                    PathBar(session: session)
                    Spacer()
                    StatusLine(session: session).padding(.trailing, 12)
                }
                .background(.bar)
            }
            .navigationTitle(session.tree[session.folder].name.isEmpty ? session.name : session.tree[session.folder].name)
            .navigationSubtitle("\(Format.files(session.tree.root.fileCount)), \(Format.bytes(session.tree.root.size))")
            .toolbar { PrototypeToolbar(session: session) }
            .searchable(text: $session.searchText, prompt: "Search")
        }
    }
}

struct PrototypeToolbar: ToolbarContent {
    let session: ArchiveSession

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            ControlGroup {
                Button { session.goBack() } label: { Label("Back", systemImage: "chevron.left") }
                    .disabled(!session.canGoBack)
                Button { session.goForward() } label: { Label("Forward", systemImage: "chevron.right") }
                    .disabled(!session.canGoForward)
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button {} label: { Label("Extract", systemImage: "square.and.arrow.down") }
            Button {} label: { Label("Test", systemImage: "checkmark.shield") }
            Button {} label: { Label("Quick Look", systemImage: "eye") }
        }
    }
}
