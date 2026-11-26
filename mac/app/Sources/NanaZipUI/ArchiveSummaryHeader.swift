import NanaZipKit
import SwiftUI

struct ArchiveBadge: View {
    let text: String
    var systemImage: String?

    var body: some View {
        HStack(spacing: 3) {
            if let systemImage { Image(systemName: systemImage).imageScale(.small) }
            Text(text)
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 7).padding(.vertical, 2)
        .background(.quaternary, in: Capsule())
    }
}

/// A thin capsule filled to `fraction`. Used for the compression ratio and
/// for progress, so both read as the same kind of measure.
struct FractionBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(.tint).frame(width: max(6, geometry.size.width * min(1, max(0, fraction))))
            }
        }
        .frame(height: 6)
    }
}

/// What the archive is and the main thing to do with it.
struct ArchiveSummaryHeader: View {
    let session: ArchiveSession
    var extract: (Set<ArchiveSession.NodeID>?) -> Void

    var body: some View {
        let info = session.archive.info
        let root = session.tree.root
        HStack(alignment: .center, spacing: 14) {
            Image(nsImage: FileKind.icon(forFileAt: session.archive.url))
                .resizable().interpolation(.high).frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(session.name).font(.title3.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                        .layoutPriority(1)
                    ArchiveBadge(text: info.formatLabel)
                    if !info.method.isEmpty { ArchiveBadge(text: info.method).lineLimit(1) }
                    if info.isSolid { ArchiveBadge(text: String(localized: "Solid")) }
                    if session.hasEncryptedItems {
                        ArchiveBadge(text: String(localized: "Encrypted"), systemImage: "lock.fill")
                    }
                }
                HStack(spacing: 10) {
                    FractionBar(fraction: root.size == 0 ? 0 : Double(info.physicalSize) / Double(root.size))
                        .frame(width: 150)
                        .help("Packed size compared with the original size")
                    Text(summary(info: info, root: root))
                        .font(.callout).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                }
            }
            Spacer(minLength: 12)
            Button {
                extract(session.selection.isEmpty ? nil : session.selection)
            } label: {
                Label(extractTitle, systemImage: "square.and.arrow.down").padding(.horizontal, 6)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .disabled(session.isBusy)
            .fixedSize()
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    private var extractTitle: String {
        switch session.selection.count {
        case 0: String(localized: "Extract All…")
        case 1: String(localized: "Extract 1 Item…")
        default: String(localized: "Extract \(session.selection.count.formatted()) Items…")
        }
    }

    private func summary(info: ArchiveInfo, root: ArchiveTree.Node) -> String {
        let files = Format.files(root.fileCount)
        let size = Format.bytes(root.size)
        guard let ratio = Format.ratio(packed: info.physicalSize, original: root.size) else {
            return String(localized: "\(files) · \(size)")
        }
        return String(localized: "\(files) · \(size) packed to \(Format.bytes(info.physicalSize)) (\(ratio))")
    }
}
