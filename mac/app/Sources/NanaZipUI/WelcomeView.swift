import AppKit
import SwiftUI

/// The window shown when no archive is open.
public struct WelcomeView: View {
    let recents: [URL]
    let version: String
    var chooseArchive: () -> Void
    var newArchive: () -> Void
    /// Handles dropped or chosen files and folders.
    var open: ([URL]) -> Void
    @State private var selection = Set<URL>()
    @State private var isDropTarget = false

    public init(recents: [URL], version: String, chooseArchive: @escaping () -> Void,
                newArchive: @escaping () -> Void, open: @escaping ([URL]) -> Void) {
        self.recents = recents
        self.version = version
        self.chooseArchive = chooseArchive
        self.newArchive = newArchive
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
                Button(action: newArchive) {
                    Label("New Archive…", systemImage: "plus").frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                Text("or drop an archive to open it, a folder to compress it")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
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
                            Button("Open") { open(Array(urls)) }
                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(Array(urls)) }
                        }
                    } primaryAction: { urls in
                        open(Array(urls))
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
            open(urls)
            return !urls.isEmpty
        } isTargeted: {
            isDropTarget = $0
        }
    }
}
