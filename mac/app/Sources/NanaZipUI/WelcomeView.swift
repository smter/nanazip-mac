import AppKit
import SwiftUI

/// The window shown when no archive is open.
public struct WelcomeView: View {
    let recents: [URL]
    let version: String
    var chooseArchive: () -> Void
    var open: (URL) -> Void
    @State private var selection = Set<URL>()
    @State private var isDropTarget = false

    public init(recents: [URL], version: String, chooseArchive: @escaping () -> Void, open: @escaping (URL) -> Void) {
        self.recents = recents
        self.version = version
        self.chooseArchive = chooseArchive
        self.open = open
    }

    public var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 6) {
                Spacer()
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().interpolation(.high).frame(width: 128, height: 128)
                Text(verbatim: "NanaZip").font(.system(size: 34, weight: .bold))
                Text("Version \(version)").foregroundStyle(.secondary)
                Spacer()
                Button(action: chooseArchive) {
                    Label("Open Archive…", systemImage: "folder").frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                Text("or drop an archive anywhere in this window")
                    .font(.callout).foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .padding(28)
            .frame(width: 300)

            Divider()

            Group {
                if recents.isEmpty {
                    ContentUnavailableView(
                        "No Recent Archives", systemImage: "clock",
                        description: Text("Archives you open appear here."))
                } else {
                    List(recents, id: \.self, selection: $selection) { url in
                        HStack(spacing: 10) {
                            Image(nsImage: FileKind.icon(forFileAt: url))
                                .resizable().interpolation(.high).frame(width: 32, height: 32)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                Text((url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
                                    .font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                    .contextMenu(forSelectionType: URL.self) { urls in
                        if !urls.isEmpty {
                            Button("Open") { urls.forEach(open) }
                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(Array(urls)) }
                        }
                    } primaryAction: { urls in
                        urls.forEach(open)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.background)
        }
        .frame(width: 720, height: 420)
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 10).strokeBorder(.tint, lineWidth: 3).padding(4)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            urls.forEach(open)
            return !urls.isEmpty
        } isTargeted: {
            isDropTarget = $0
        }
    }
}
