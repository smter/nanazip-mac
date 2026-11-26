import AppKit
import NanaZipKit
import SwiftUI

/// Owns one archive window and the AppKit side of its commands.
@MainActor
final class ArchiveWindowController: NSObject, NSWindowDelegate {
    let session: ArchiveSession
    let window: NSWindow
    var onClose: (() -> Void)?

    init(session: ArchiveSession, open: @escaping (URL) -> Void) {
        self.session = session
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        super.init()

        let host = NSHostingController(rootView: ArchiveWindowView(
            session: session,
            extract: { [unowned self] ids in self.chooseDestinationAndExtract(ids) },
            open: open))
        host.sceneBridgingOptions = [.all]
        window.contentViewController = host
        window.setContentSize(NSSize(width: 1000, height: 640))
        window.minSize = NSSize(width: 640, height: 400)
        window.representedURL = session.archive.url
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("ArchiveWindow")
    }

    /// Asks for a folder, then extracts `ids` into it; nil extracts everything.
    func chooseDestinationAndExtract(_ ids: Set<ArchiveSession.NodeID>?) {
        guard !session.isBusy else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = session.archive.url.deletingLastPathComponent()
        panel.prompt = String(localized: "Extract")
        panel.message = ids == nil
            ? String(localized: "Choose where to extract “\(session.name)”")
            : String(localized: "Choose where to extract the selected items")
        panel.beginSheetModal(for: window) { [session] response in
            guard response == .OK, let destination = panel.url else { return }
            if let ids {
                session.extract(ids, into: destination)
            } else {
                session.extractEverything(into: destination)
            }
        }
    }

    func windowWillClose(_ notification: Notification) {
        session.activity?.cancel()
        session.discardPreview()
        onClose?()
    }
}
