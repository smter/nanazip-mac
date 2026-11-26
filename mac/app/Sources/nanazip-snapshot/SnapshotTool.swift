import AppKit
import NanaZipKit
import NanaZipUI

// PROTOTYPE (ticket 07): renders one layout variant for one archive.
// usage: nanazip-snapshot <a|b|c> <archive> <folder path> <out.png> [dark]

@main
enum SnapshotTool {
    @MainActor
    static func main() throws {
        let arguments = CommandLine.arguments
        NSApplication.shared.setActivationPolicy(.accessory)

        let session = ArchiveSession(archive: try Archive(url: URL(fileURLWithPath: arguments[2])))
        if let folder = session.tree.node(atPath: arguments[3]) {
            session.go(to: folder)
            if let third = session.rows.dropFirst(2).first { session.selection = [third.id] }
        }
        let window = Snapshot.window(size: CGSize(width: 980, height: 620), title: session.name, dark: arguments.count > 5) {
            prototypeLayout(arguments[1], session: session)
        }
        try Snapshot.write(window, to: URL(fileURLWithPath: arguments[4]))
    }
}
