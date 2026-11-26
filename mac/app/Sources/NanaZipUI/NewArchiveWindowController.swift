import AppKit
import SwiftUI

/// Owns one New Archive window and its open and save panels.
@MainActor
final class NewArchiveWindowController: NSObject, NSWindowDelegate {
    let session: CreationSession
    let window: NSWindow
    var onClose: (() -> Void)?

    init(session: CreationSession) {
        self.session = session
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 460),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        super.init()
        window.title = String(localized: "New Archive")
        window.contentViewController = NSHostingController(rootView: NewArchiveView(
            session: session,
            chooseInputs: { [unowned self] in chooseInputs() },
            create: { [unowned self] in chooseDestinationAndCreate() },
            close: { [unowned self] in window.performClose(nil) }))
        window.setContentSize(NSSize(width: 720, height: 460))
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
    }

    private func chooseInputs() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.prompt = String(localized: "Add")
        panel.beginSheetModal(for: window) { [session] response in
            if response == .OK { session.add(panel.urls) }
        }
    }

    private func chooseDestinationAndCreate() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = session.suggestedName
        panel.directoryURL = session.suggestedDirectory
        panel.prompt = String(localized: "Create")
        panel.beginSheetModal(for: window) { [session] response in
            if response == .OK, let url = panel.url { session.create(at: url) }
        }
    }

    func windowWillClose(_ notification: Notification) {
        session.activity?.cancel()
        onClose?()
    }
}
