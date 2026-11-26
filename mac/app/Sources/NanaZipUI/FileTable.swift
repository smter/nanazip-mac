import AppKit
import NanaZipKit
import SwiftUI

struct FileIcon: View {
    let name: String
    let isDirectory: Bool
    var size: CGFloat = 16

    var body: some View {
        Image(nsImage: isDirectory ? FileKind.folderIcon : FileKind.icon(forFileNamed: name))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

/// The list of entries in the current folder, or the search results.
struct FileTable: View {
    @Bindable var session: ArchiveSession
    var extract: (Set<ArchiveSession.NodeID>) -> Void

    var body: some View {
        Table(session.rows, selection: $session.selection, sortOrder: $session.sortOrder) {
            TableColumn("Name", value: \.name, comparator: .localizedStandard) { row in
                HStack(spacing: 6) {
                    FileIcon(name: row.name, isDirectory: row.isDirectory)
                    Text(row.name).lineLimit(1).truncationMode(.middle)
                    if row.isEncrypted {
                        Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary)
                            .help("Encrypted")
                    }
                    if session.isSearching && !row.location.isEmpty {
                        Text(row.location).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.head)
                    }
                }
            }
            .width(min: 180, ideal: 320)

            TableColumn("Date Modified", value: \.modifiedSortKey) { row in
                Text(Format.date(row.modified)).foregroundStyle(.secondary)
            }
            .width(min: 110, ideal: 150)

            TableColumn("Size", value: \.size) { row in
                Text(Format.bytes(row.size)).foregroundStyle(.secondary).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 70, ideal: 86)

            TableColumn("Kind", value: \.kind) { row in
                Text(row.kind).foregroundStyle(.secondary).lineLimit(1)
            }
            .width(min: 90, ideal: 150)
        }
        .contextMenu(forSelectionType: ArchiveSession.NodeID.self) { ids in
            if !ids.isEmpty {
                if ids.count == 1, let id = ids.first, session.tree[id].isDirectory {
                    Button("Open") { session.go(to: id) }
                }
                Button("Quick Look") { session.preview(ids) }
                    .disabled(ids.allSatisfy { session.tree[$0].isDirectory })
                Divider()
                Button("Extract…") { extract(ids) }
                Divider()
                Button("Copy Name") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(
                        ids.sorted().map { session.tree[$0].name }.joined(separator: "\n"), forType: .string)
                }
            }
        } primaryAction: { ids in
            // Entering a folder replaces the rows, which the table must not
            // see while it is still delivering the double-click.
            DispatchQueue.main.async { session.activate(ids) }
        }
        .onKeyPress(.space) {
            guard session.canPreviewSelection else { return .ignored }
            session.preview(session.selection)
            return .handled
        }
        .overlay {
            if session.rows.isEmpty {
                if session.isSearching {
                    ContentUnavailableView.search(text: session.searchText)
                } else {
                    ContentUnavailableView("Empty Folder", systemImage: "folder")
                }
            }
        }
    }
}

/// Finder-style path bar: the archive, then each folder down to the current one.
struct PathBar: View {
    let session: ArchiveSession

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 3) {
                crumb(session.name, systemImage: "doc.zipper", id: ArchiveTree.rootID)
                ForEach(session.tree.ancestors(of: session.folder)) { node in
                    Image(systemName: "chevron.compact.right").foregroundStyle(.tertiary)
                    crumb(node.name, systemImage: "folder.fill", id: node.id)
                }
            }
        }
        .font(.callout)
    }

    private func crumb(_ title: String, systemImage: String, id: ArchiveSession.NodeID) -> some View {
        Button {
            session.go(to: id)
        } label: {
            Label(title, systemImage: systemImage).labelStyle(.titleAndIcon).lineLimit(1)
        }
        .buttonStyle(.plain)
        .foregroundStyle(id == session.folder ? .primary : .secondary)
    }
}

struct StatusLine: View {
    let session: ArchiveSession

    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).monospacedDigit()
    }

    private var text: String {
        let selected = session.selection
        if !selected.isEmpty {
            let size = selected.reduce(UInt64(0)) { $0 + session.tree[$1].size }
            return String(localized: "\(selected.count.formatted()) of \(session.rows.count.formatted()) selected, \(Format.bytes(size))")
        }
        if session.isSearching {
            return session.rows.count == 1
                ? String(localized: "1 match") : String(localized: "\(session.rows.count.formatted()) matches")
        }
        let folder = session.tree[session.folder]
        return String(localized: "\(Format.items(session.rows.count)), \(Format.bytes(folder.size))")
    }
}
