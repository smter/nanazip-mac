import AppKit
import NanaZipKit
import SwiftUI
import UniformTypeIdentifiers

/// The application: its menus, its welcome window and one window per archive.
@MainActor
public final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var archiveWindows: [ArchiveWindowController] = []
    private var creationWindows: [NewArchiveWindowController] = []
    private var welcomeWindow: NSWindow?
    private var pendingOpens = 0
    private let recentMenu = NSMenu(title: String(localized: "Open Recent"))
    private static var shared: AppController?

    public static func run() {
        let application = NSApplication.shared
        let controller = AppController()
        shared = controller
        application.delegate = controller
        application.setActivationPolicy(.regular)
        application.mainMenu = controller.makeMainMenu()
        application.run()
    }

    // MARK: Lifecycle

    public func applicationDidFinishLaunching(_ notification: Notification) {
        if let directory = ProcessInfo.processInfo.environment["NANAZIP_UI_CHECK_DIR"] {
            runUICheck(writingTo: URL(fileURLWithPath: directory))
            return
        }
        showWelcomeIfIdle()
        NSApp.activate()
    }

    public func application(_ application: NSApplication, open urls: [URL]) {
        openOrCompress(urls)
    }

    /// What dropping or opening `urls` means: folders are something to
    /// compress, files are archives to open.
    private func openOrCompress(_ urls: [URL]) {
        let folders = urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        urls.filter { !folders.contains($0) }.forEach(open)
        if !folders.isEmpty { newArchive(with: folders) }
    }

    private func newArchive(with inputs: [URL]) {
        let controller = NewArchiveWindowController(session: CreationSession(inputs: inputs))
        controller.onClose = { [weak self, weak controller] in
            self?.creationWindows.removeAll { $0 === controller }
            DispatchQueue.main.async { self?.showWelcomeIfIdle() }
        }
        creationWindows.append(controller)
        welcomeWindow?.close()
        welcomeWindow = nil
        controller.window.makeKeyAndOrderFront(nil)
    }

    @objc private func newDocument(_ sender: Any?) {
        newArchive(with: [])
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { showWelcomeIfIdle() }
        return true
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    public func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // MARK: Opening

    public func open(_ url: URL) {
        let url = url.standardizedFileURL
        if let existing = archiveWindows.first(where: { $0.session.archive.url == url }) {
            existing.window.makeKeyAndOrderFront(nil)
            return
        }
        pendingOpens += 1
        ArchiveOpener.open(url) { [self] result in
            pendingOpens -= 1
            switch result {
            case .success(let archive):
                show(archive)
            case .failure(.cancelled):
                showWelcomeIfIdle()
            case .failure(let error):
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = String(localized: "“\(url.lastPathComponent)” could not be opened")
                alert.informativeText = EngineText.localized(error.localizedDescription)
                alert.addButton(withTitle: String(localized: "OK"))
                if case .notAnArchive = error {
                    alert.addButton(withTitle: String(localized: "Compress It…"))
                }
                if alert.runModal() == .alertSecondButtonReturn {
                    newArchive(with: [url])
                } else {
                    showWelcomeIfIdle()
                }
            }
        }
    }

    private func show(_ archive: Archive) {
        let controller = ArchiveWindowController(session: ArchiveSession(archive: archive)) { [unowned self] in
            openOrCompress([$0])
        }
        controller.onClose = { [weak self, weak controller] in
            self?.archiveWindows.removeAll { $0 === controller }
        }
        archiveWindows.append(controller)
        NSDocumentController.shared.noteNewRecentDocumentURL(archive.url)
        welcomeWindow?.close()
        welcomeWindow = nil
        controller.window.makeKeyAndOrderFront(nil)
    }

    private func showWelcomeIfIdle() {
        guard archiveWindows.isEmpty, creationWindows.isEmpty, pendingOpens == 0 else { return }
        if welcomeWindow == nil {
            let window = NSWindow(
                contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            window.standardWindowButton(.zoomButton)?.isHidden = true
            window.contentViewController = NSHostingController(rootView: WelcomeView(
                recents: NSDocumentController.shared.recentDocumentURLs, version: Self.version,
                chooseArchive: { [unowned self] in openDocument(nil) },
                newArchive: { [unowned self] in newDocument(nil) },
                open: { [unowned self] in openOrCompress($0) }))
            window.center()
            welcomeWindow = window
        }
        welcomeWindow?.makeKeyAndOrderFront(nil)
    }

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    // MARK: Commands

    private var frontArchive: ArchiveWindowController? {
        let candidates = [NSApp.keyWindow, NSApp.mainWindow].compactMap { $0 } + NSApp.orderedWindows
        return candidates.lazy.compactMap { window in self.archiveWindows.first { $0.window === window } }.first
    }

    @objc public func openDocument(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = String(localized: "Choose an archive to open")
        if panel.runModal() == .OK { panel.urls.forEach(open) }
    }

    @objc private func openRecent(_ sender: NSMenuItem) {
        if let url = sender.representedObject as? URL { open(url) }
    }

    @objc private func clearRecents(_ sender: Any?) {
        NSDocumentController.shared.clearRecentDocuments(nil)
    }

    @objc private func extractSelection(_ sender: Any?) {
        guard let front = frontArchive else { return }
        front.chooseDestinationAndExtract(front.session.selection.isEmpty ? nil : front.session.selection)
    }

    @objc private func extractAll(_ sender: Any?) { frontArchive?.chooseDestinationAndExtract(nil) }
    @objc private func testArchive(_ sender: Any?) { frontArchive?.session.test() }
    @objc private func quickLook(_ sender: Any?) {
        guard let session = frontArchive?.session else { return }
        session.preview(session.selection)
    }
    @objc private func goBack(_ sender: Any?) { frontArchive?.session.goBack() }
    @objc private func goForward(_ sender: Any?) { frontArchive?.session.goForward() }
    @objc private func goUp(_ sender: Any?) { frontArchive?.session.goUp() }
    @objc private func openProjectPage(_ sender: Any?) {
        NSWorkspace.shared.open(URL(string: "https://github.com/M2Team/NanaZip")!)
    }

    public func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let session = frontArchive?.session
        switch item.action {
        case #selector(extractSelection), #selector(extractAll), #selector(testArchive):
            return session.map { !$0.isBusy } ?? false
        case #selector(quickLook):
            return session.map { !$0.isBusy && $0.canPreviewSelection } ?? false
        case #selector(goBack): return session?.canGoBack ?? false
        case #selector(goForward): return session?.canGoForward ?? false
        case #selector(goUp): return session?.canGoUp ?? false
        case #selector(clearRecents): return !NSDocumentController.shared.recentDocumentURLs.isEmpty
        default: return true
        }
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === recentMenu else { return }
        menu.removeAllItems()
        for url in NSDocumentController.shared.recentDocumentURLs {
            let item = NSMenuItem(title: url.lastPathComponent, action: #selector(openRecent), keyEquivalent: "")
            item.target = self
            item.representedObject = url
            item.toolTip = url.path
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 16, height: 16)
            item.image = icon
            menu.addItem(item)
        }
        if menu.items.isEmpty == false { menu.addItem(.separator()) }
        menu.addItem(own(String(localized: "Clear Menu"), #selector(clearRecents)))
    }

    // MARK: Menus

    private func own(_ title: String, _ action: Selector, _ key: String = "",
                     _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = self
        return item
    }

    private func standard(_ title: String, _ action: Selector, _ key: String = "",
                          _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        return item
    }

    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        func add(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            holder.submenu = menu
            main.addItem(holder)
            return menu
        }

        let services = NSMenuItem(title: String(localized: "Services"), action: nil, keyEquivalent: "")
        services.submenu = NSMenu(title: String(localized: "Services"))
        NSApp.servicesMenu = services.submenu
        _ = add("NanaZip", [
            standard(String(localized: "About NanaZip"), #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            services,
            .separator(),
            standard(String(localized: "Hide NanaZip"), #selector(NSApplication.hide(_:)), "h"),
            standard(String(localized: "Hide Others"), #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            standard(String(localized: "Show All"), #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            standard(String(localized: "Quit NanaZip"), #selector(NSApplication.terminate(_:)), "q"),
        ])

        let recent = NSMenuItem(title: recentMenu.title, action: nil, keyEquivalent: "")
        recent.submenu = recentMenu
        recentMenu.delegate = self
        _ = add(String(localized: "File"), [
            own(String(localized: "New Archive…"), #selector(newDocument), "n"),
            own(String(localized: "Open…"), #selector(openDocument), "o"),
            recent,
            .separator(),
            standard(String(localized: "Close"), #selector(NSWindow.performClose(_:)), "w"),
            .separator(),
            own(String(localized: "Extract…"), #selector(extractSelection), "e"),
            own(String(localized: "Extract All…"), #selector(extractAll), "e", [.command, .shift]),
            own(String(localized: "Test Archive"), #selector(testArchive), "t"),
            .separator(),
            own(String(localized: "Quick Look"), #selector(quickLook), "y"),
        ])

        _ = add(String(localized: "Edit"), [
            standard(String(localized: "Undo"), Selector(("undo:")), "z"),
            standard(String(localized: "Redo"), Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            standard(String(localized: "Cut"), #selector(NSText.cut(_:)), "x"),
            standard(String(localized: "Copy"), #selector(NSText.copy(_:)), "c"),
            standard(String(localized: "Paste"), #selector(NSText.paste(_:)), "v"),
            standard(String(localized: "Select All"), #selector(NSText.selectAll(_:)), "a"),
        ])

        _ = add(String(localized: "View"), [
            // AppKit appends Enter Full Screen to a menu named View by itself.
            standard(String(localized: "Show Sidebar"), #selector(NSSplitViewController.toggleSidebar(_:)), "s", [.command, .control]),
        ])

        _ = add(String(localized: "Go"), [
            own(String(localized: "Back"), #selector(goBack), "["),
            own(String(localized: "Forward"), #selector(goForward), "]"),
            own(String(localized: "Enclosing Folder"), #selector(goUp), String(UnicodeScalar(NSUpArrowFunctionKey)!)),
        ])

        NSApp.windowsMenu = add(String(localized: "Window"), [
            standard(String(localized: "Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m"),
            standard(String(localized: "Zoom"), #selector(NSWindow.performZoom(_:))),
            .separator(),
            standard(String(localized: "Bring All to Front"), #selector(NSApplication.arrangeInFront(_:))),
        ])

        NSApp.helpMenu = add(String(localized: "Help"), [
            own(String(localized: "NanaZip on GitHub"), #selector(openProjectPage)),
        ])
        return main
    }

    // MARK: Self-check

    /// Opens the archives named in NANAZIP_UI_CHECK_OPEN (or none, to get the
    /// welcome window), writes every window as a PNG plus the menu tree as
    /// text into `directory`, then quits.
    private func runUICheck(writingTo directory: URL) {
        let paths = ProcessInfo.processInfo.environment["NANAZIP_UI_CHECK_OPEN"] ?? ""
        paths.split(separator: ":").forEach { open(URL(fileURLWithPath: String($0))) }
        showWelcomeIfIdle()

        func finish() {
            if pendingOpens > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { finish() }
                return
            }
            Snapshot.settle(1.5)
            var lines: [String] = []
            func dump(_ menu: NSMenu, depth: Int) {
                menu.delegate?.menuNeedsUpdate?(menu)
                for item in menu.items {
                    let indent = String(repeating: "  ", count: depth)
                    if item.isSeparatorItem { lines.append(indent + "--"); continue }
                    var line = indent + item.title
                    if !item.keyEquivalent.isEmpty { line += "  [\(item.keyEquivalent)]" }
                    if item.submenu == nil, item.target === self, !validateMenuItem(item) { line += "  (disabled)" }
                    lines.append(line)
                    if let submenu = item.submenu { dump(submenu, depth: depth + 1) }
                }
            }
            dump(NSApp.mainMenu!, depth: 0)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try lines.joined(separator: "\n").write(
                    to: directory.appendingPathComponent("menu.txt"), atomically: true, encoding: .utf8)
                for (index, window) in NSApp.windows.filter(\.isVisible).enumerated() {
                    try Snapshot.write(window, to: directory.appendingPathComponent("window-\(index).png"))
                    print("window \(index): \(window.title) \(Int(window.frame.width))x\(Int(window.frame.height))")
                }
            } catch {
                print("ui check failed: \(error)")
                exit(1)
            }
            exit(0)
        }
        finish()
    }
}
