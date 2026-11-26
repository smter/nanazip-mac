import NanaZipKit
import SwiftUI

// PROTOTYPE (ticket 07). One column: a summary header with the main action,
// then the table. No sidebar.

struct ArchiveBadge: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(.quaternary, in: Capsule())
    }
}

/// Packed size as a filled share of the original size.
struct RatioBar: View {
    let packed: UInt64
    let original: UInt64

    var body: some View {
        GeometryReader { geometry in
            let fraction = original == 0 ? 0 : min(1, Double(packed) / Double(original))
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(.tint).frame(width: max(4, geometry.size.width * fraction))
            }
        }
        .frame(height: 6)
    }
}

struct ArchiveSummaryHeader: View {
    let session: ArchiveSession
    var extractAll: () -> Void = {}

    var body: some View {
        let info = session.archive.info
        let root = session.tree.root
        HStack(alignment: .center, spacing: 14) {
            FileIcon(name: session.name, isDirectory: false, size: 56)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(session.name).font(.title3.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                    ArchiveBadge(text: info.formatLabel)
                    if !info.method.isEmpty { ArchiveBadge(text: info.method) }
                    if info.isSolid { ArchiveBadge(text: "Solid") }
                }
                HStack(spacing: 10) {
                    RatioBar(packed: info.physicalSize, original: root.size).frame(width: 160)
                    Text(summary(info: info, root: root)).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Spacer(minLength: 12)
            Button(action: extractAll) {
                Label("Extract All", systemImage: "square.and.arrow.down").padding(.horizontal, 6)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    private func summary(info: ArchiveInfo, root: ArchiveTree.Node) -> String {
        var text = "\(Format.files(root.fileCount)) · \(Format.bytes(root.size))"
        if let ratio = Format.ratio(packed: info.physicalSize, original: root.size) {
            text += " packed to \(Format.bytes(info.physicalSize)) (\(ratio))"
        }
        return text
    }
}

struct LayoutB: View {
    @Bindable var session: ArchiveSession

    var body: some View {
        VStack(spacing: 0) {
            ArchiveSummaryHeader(session: session)
            Divider()
            HStack {
                PathBar(session: session)
                Spacer()
                StatusLine(session: session).padding(.trailing, 12)
            }
            .padding(.vertical, 2)
            Divider()
            FileTable(session: session, extract: { _ in })
        }
        .navigationTitle(session.name)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                ControlGroup {
                    Button { session.goBack() } label: { Label("Back", systemImage: "chevron.left") }
                    Button { session.goForward() } label: { Label("Forward", systemImage: "chevron.right") }
                }
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button {} label: { Label("Test", systemImage: "checkmark.shield") }
                Button {} label: { Label("Quick Look", systemImage: "eye") }
            }
        }
        .searchable(text: $session.searchText, prompt: "Search")
    }
}
