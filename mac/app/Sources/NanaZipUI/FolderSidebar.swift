import NanaZipKit
import SwiftUI

/// The archive's folders as an outline. Selecting one shows it in the table.
struct FolderSidebar: View {
    @Bindable var session: ArchiveSession

    var body: some View {
        List(selection: Binding(
            get: { Optional(session.folder) },
            set: { if let id = $0 { session.go(to: id) } })
        ) {
            FolderRow(session: session, id: ArchiveTree.rootID)
        }
        .listStyle(.sidebar)
    }
}

private struct FolderRow: View {
    @Bindable var session: ArchiveSession
    let id: ArchiveSession.NodeID

    var body: some View {
        let subfolders = session.subfolders(of: id)
        if subfolders.isEmpty {
            label
        } else {
            DisclosureGroup(isExpanded: Binding(
                get: { session.expandedFolders.contains(id) },
                set: { expanded in
                    if expanded { session.expandedFolders.insert(id) } else { session.expandedFolders.remove(id) }
                })
            ) {
                ForEach(subfolders, id: \.self) { FolderRow(session: session, id: $0) }
            } label: {
                label
            }
        }
    }

    private var label: some View {
        Label {
            Text(id == ArchiveTree.rootID ? session.name : session.tree[id].name)
                .lineLimit(1).truncationMode(.middle)
        } icon: {
            Image(systemName: id == ArchiveTree.rootID ? "doc.zipper" : "folder")
        }
        .tag(id)
    }
}
