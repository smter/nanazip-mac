import NanaZipKit
import SwiftUI

// PROTOTYPE (ticket 07). Miller columns with an inspector for the selection.

struct LayoutC: View {
    @Bindable var session: ArchiveSession

    private var columns: [ArchiveTree.NodeID] {
        [ArchiveTree.rootID] + session.tree.ancestors(of: session.folder).map(\.id)
    }

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(columns, id: \.self) { id in
                        column(for: id)
                        Divider()
                    }
                }
            }
            Divider()
            inspector.frame(width: 240)
        }
        .navigationTitle(session.name)
        .toolbar { PrototypeToolbar(session: session) }
        .searchable(text: $session.searchText, prompt: "Search")
    }

    private func column(for id: ArchiveTree.NodeID) -> some View {
        let children = session.tree[id].children.map { session.tree[$0] }
            .sorted { ($0.isDirectory ? 0 : 1, $0.name) < ($1.isDirectory ? 0 : 1, $1.name) }
        let next = columns.drop { $0 != id }.dropFirst().first
        return List(children) { node in
            HStack(spacing: 6) {
                FileIcon(name: node.name, isDirectory: node.isDirectory)
                Text(node.name).lineLimit(1).truncationMode(.middle)
                Spacer()
                if node.isDirectory { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary) }
            }
            .listRowBackground(node.id == next || session.selection.contains(node.id)
                ? RoundedRectangle(cornerRadius: 5).fill(.selection).padding(.horizontal, 4) : nil)
        }
        .frame(width: 210)
    }

    private var inspector: some View {
        let id = session.selection.first ?? session.folder
        let node = session.tree[id]
        return VStack(spacing: 10) {
            FileIcon(name: node.name.isEmpty ? session.name : node.name, isDirectory: node.isDirectory && id != ArchiveTree.rootID, size: 96)
                .padding(.top, 24)
            Text(node.name.isEmpty ? session.name : node.name).font(.headline).multilineTextAlignment(.center)
            Text(Format.bytes(node.size)).foregroundStyle(.secondary)
            Divider().padding(.horizontal)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                GridRow { Text("Modified").foregroundStyle(.secondary); Text(Format.date(node.item?.modified)) }
                GridRow { Text("Contains").foregroundStyle(.secondary); Text(Format.files(node.fileCount)) }
                GridRow { Text("Method").foregroundStyle(.secondary); Text(session.archive.info.method) }
            }
            .font(.callout)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(.background.secondary)
    }
}
