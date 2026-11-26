import AppKit
import NanaZipKit
import NanaZipUI
import SwiftUI

// Drives ArchiveSession the way the window does and renders the window in
// each state it reaches, so behaviour and appearance are checked together.
// usage: nanazip-ui-check <archive> <password-protected archive> <password> <output dir> <folder in archive> <dir>
// The whole archive is left extracted under <dir> for the caller to verify.

@main
@MainActor
enum UICheck {
    static var failed = false
    static var output = URL(fileURLWithPath: ".")

    static func check(_ condition: Bool, _ what: String) {
        print(condition ? "ok   " : "FAIL ", what)
        if !condition { failed = true }
    }

    static func wait(_ what: String, timeout: TimeInterval = 60, until condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline { Snapshot.settle(0.02) }
        if !condition() { check(false, "timed out waiting for \(what)") }
    }

    static func shoot(_ window: NSWindow, _ name: String) {
        Snapshot.settle(0.4)
        do {
            try Snapshot.write(window, to: output.appendingPathComponent(name + ".png"))
            if let sheet = window.attachedSheet {
                try Snapshot.write(sheet, to: output.appendingPathComponent(name + "-sheet.png"))
            }
        } catch {
            check(false, "render \(name): \(error)")
        }
    }

    static func archiveWindow(_ session: ArchiveSession, dark: Bool = false) -> NSWindow {
        let window = Snapshot.window(size: CGSize(width: 1000, height: 640)) {
            ArchiveWindowView(session: session, extract: { _ in })
        }
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        return window
    }

    static func main() throws {
        let arguments = CommandLine.arguments
        setlinebuf(stdout)
        NSApplication.shared.setActivationPolicy(.accessory)
        output = URL(fileURLWithPath: arguments[4])
        let scratch = output.appendingPathComponent("scratch")
        try? FileManager.default.removeItem(at: scratch)

        // Browsing
        let session = ArchiveSession(archive: try Archive(url: URL(fileURLWithPath: arguments[1])))
        let window = archiveWindow(session)
        shoot(window, "01-root")

        guard let busiestID = session.tree.node(atPath: arguments[5]) else {
            print("no folder '\(arguments[5])' in the archive")
            exit(2)
        }
        let busiest = session.tree[busiestID]
        session.go(to: busiest.id)
        check(session.folder == busiest.id && session.rows.count == busiest.children.count, "go(to:) shows the folder's \(busiest.children.count) entries")
        check(session.rows.map(\.isDirectory) == session.rows.map(\.isDirectory).sorted { $0 && !$1 }, "folders are listed before files")
        session.sortOrder = [KeyPathComparator(\BrowserRow.size, order: .reverse)]
        let files = session.rows.filter { !$0.isDirectory }
        check(files.map(\.size) == files.map(\.size).sorted(by: >), "sorting by size orders the files largest first")
        session.sortOrder = [KeyPathComparator(\BrowserRow.name, comparator: .localizedStandard)]
        if let file = session.rows.first(where: { !$0.isDirectory }) { session.selection = [file.id] }
        shoot(window, "02-folder-selection")

        session.goBack()
        check(session.folder == ArchiveTree.rootID && session.canGoForward && !session.canGoBack, "back returns to the root and enables forward")
        session.goForward()
        check(session.folder == busiest.id, "forward returns to the folder")
        session.goUp()
        check(session.folder == busiest.parent, "up goes to the enclosing folder")

        // A real user's actions arrive one per run loop turn. The table
        // objects to its rows changing twice within one.
        session.go(to: ArchiveTree.rootID)
        Snapshot.settle(0.1)
        session.searchText = "gradle"
        let expected = session.tree.nodes.dropFirst().filter { $0.name.localizedCaseInsensitiveContains("gradle") }.count
        check(session.rows.count == expected, "searching from the root finds all \(expected) names containing 'gradle'")
        shoot(window, "03-search")
        session.searchText = ""
        Snapshot.settle(0.1)

        // Testing, with the window drawn mid-flight
        session.test()
        check(session.isBusy, "test() starts an activity")
        wait("progress") { (session.activity?.progress?.fraction ?? 0) > 0.15 || !session.isBusy }
        if session.isBusy { shoot(window, "04-testing") }
        wait("test to finish") { !session.isBusy }
        check(session.report?.summary.outcome == .completed && session.report?.summary.failures.isEmpty == true,
              "test reports no errors in \(session.report?.summary.fileCount ?? 0) files")
        shoot(window, "05-test-report")

        // Extracting a selection lands it directly in the destination
        session.go(to: busiest.id)
        let picked = Set(session.rows.prefix(3).map(\.id))
        let destination = scratch.appendingPathComponent("selection")
        session.extract(picked, into: destination)
        wait("extraction") { !session.isBusy }
        let top = Set((try? FileManager.default.contentsOfDirectory(atPath: destination.path)) ?? [])
        check(top == Set(picked.map { session.tree[$0].name }), "extracting \(picked.count) entries writes exactly those names at the top of the destination: \(top.sorted())")
        let wanted = picked.reduce(0) { $0 + (session.tree[$1].isDirectory ? session.tree[$1].fileCount : 1) }
        check(session.report?.summary.fileCount == UInt64(wanted), "the report counts the \(wanted) files inside them: \(session.report?.summary.fileCount ?? 0)")
        shoot(window, "06-extract-report")

        // Extracting again asks before replacing
        session.extract(picked, into: destination)
        wait("overwrite prompt") { session.prompt != nil || !session.isBusy }
        if case .overwrite(let details, let reply) = session.prompt {
            check(details.existing.path.hasPrefix(destination.path), "the overwrite prompt names the existing file")
            shoot(window, "07-overwrite")
            reply(.skipAll)
        } else {
            check(false, "extracting over existing files raises an overwrite prompt")
        }
        wait("second extraction") { !session.isBusy }
        check(session.prompt == nil && session.report?.summary.outcome == .completed, "'skip all' finishes without asking again")

        // Cancelling
        session.go(to: ArchiveTree.rootID)
        session.extractEverything(into: scratch.appendingPathComponent("cancelled"), overwrite: .replaceAll)
        wait("progress") { session.activity?.progress != nil || !session.isBusy }
        session.activity?.cancel()
        wait("cancellation") { !session.isBusy }
        if session.tree.root.size > 100 << 20 {
            check(session.report == nil, "a cancelled extraction leaves no report")
        } else {
            // Too small to cancel in time: it may finish first, but must not fail.
            check(session.report.map { $0.summary.outcome == .completed } ?? true,
                  "a small extraction either cancels or completes: \(session.report == nil ? "cancelled" : "completed")")
        }

        // Extracting everything, left on disk for verify-extract.py
        let everything = URL(fileURLWithPath: arguments[6])
        session.extractEverything(into: everything, overwrite: .replaceAll)
        wait("full extraction", timeout: 300) { !session.isBusy }
        check(session.report?.summary.outcome == .completed && session.report?.summary.fileCount == UInt64(session.tree.root.fileCount),
              "extracting everything reports all \(session.tree.root.fileCount) files")
        print("extracted to: \(session.destinationForEverything(in: everything).path)")

        // Dark appearance
        session.go(to: busiest.id)
        let dark = archiveWindow(session, dark: true)
        shoot(dark, "08-dark")
        dark.close()
        window.close()

        // Password-protected data
        let locked = ArchiveSession(archive: try Archive(url: URL(fileURLWithPath: arguments[2])))
        let lockedWindow = archiveWindow(locked)
        check(locked.hasEncryptedItems, "the encrypted archive is recognised as encrypted")
        locked.test()
        wait("password prompt") { locked.prompt != nil || !locked.isBusy }
        if case .password(let reply) = locked.prompt {
            shoot(lockedWindow, "09-password")
            reply("definitely wrong")
        } else {
            check(false, "testing an encrypted archive asks for the password")
        }
        wait("test with wrong password") { !locked.isBusy }
        check(locked.report?.summary.outcome == .wrongPassword, "a wrong password is reported as such")
        shoot(lockedWindow, "10-wrong-password")
        if let report = locked.report {
            let sheet = Snapshot.window(size: CGSize(width: 480, height: 320)) { FailuresSheetPreview(report: report) }
            shoot(sheet, "11-failures")
            sheet.close()
        }

        locked.test()
        wait("second password prompt") { locked.prompt != nil || !locked.isBusy }
        if case .password(let reply) = locked.prompt { reply(arguments[3]) } else { check(false, "the password is asked for again after a wrong one") }
        wait("test with right password") { !locked.isBusy }
        check(locked.report?.summary.outcome == .completed, "the right password passes the test")

        if let file = locked.rows.first(where: { !$0.isDirectory && $0.size > 0 }) {
            locked.preview([file.id])
            wait("preview") { !locked.isBusy }
            let url = locked.previewURL
            check(url.map { FileManager.default.fileExists(atPath: $0.path) } == true, "Quick Look gets a real file: \(url?.lastPathComponent ?? "none")")
            let size = url.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? UInt64 }
            check(size == file.size, "the previewed file has the archived size")
            locked.previewURL = nil
            locked.discardPreview()
            check(url.map { !FileManager.default.fileExists(atPath: $0.path) } == true, "closing the preview removes the temporary copy")
        }
        lockedWindow.close()

        // Welcome
        let recents = [arguments[1], arguments[2]].map { URL(fileURLWithPath: $0) }
        for (name, list) in [("12-welcome", recents), ("13-welcome-empty", [])] {
            let welcome = Snapshot.window(size: CGSize(width: 720, height: 420)) {
                WelcomeView(recents: list, version: "7.0", chooseArchive: {}, newArchive: {}, open: { _ in })
            }
            welcome.titlebarAppearsTransparent = true
            welcome.titleVisibility = .hidden
            shoot(welcome, name)
            welcome.close()
        }

        // Creating an archive from what was extracted above
        let source = session.destinationForEverything(in: everything)
        let smallest = session.tree.root.children.map { session.tree[$0] }.sorted { $0.size < $1.size }.prefix(4).map(\.name)
        let picks = smallest.sorted().map { source.appendingPathComponent($0) }
        let creation = CreationSession()
        let creationWindow = Snapshot.window(size: CGSize(width: 720, height: 460)) {
            NewArchiveView(session: creation, chooseInputs: {}, create: {}, close: {})
        }
        creationWindow.title = "New Archive"
        shoot(creationWindow, "14-new-archive-empty")
        check(!creation.canCreate, "an archive cannot be created from nothing")
        creation.add(picks)
        creation.add(picks)
        check(creation.inputs.count == picks.count, "adding the same \(picks.count) items twice lists them once")
        creation.method = creation.format.methods.first { $0.id == "zstd" }
        creation.password = "correct horse"
        creation.passwordAgain = "correct"
        creation.encryptsNames = true
        Snapshot.settle(0.2)
        check(!creation.canCreate, "mismatched passwords block creation")
        shoot(creationWindow, "15-new-archive-mismatch")
        creation.passwordAgain = "correct horse"
        check(creation.canCreate && creation.suggestedName.hasSuffix(".7z"), "matching passwords allow it; suggested name: \(creation.suggestedName)")
        creation.format = .tar
        check(creation.method == nil && !creation.usesPassword && creation.suggestedName.hasSuffix(".tar"), "switching to TAR drops the method and the password")
        creation.format = .sevenZip
        creation.method = creation.format.methods.first { $0.id == "zstd" }
        shoot(creationWindow, "16-new-archive")

        let created = everything.appendingPathComponent("created.7z")
        try? "old".write(to: created, atomically: true, encoding: .utf8)
        creation.create(at: created)
        wait("compression", timeout: 300) { !creation.isBusy }
        check(creation.report?.summary.outcome == .completed, "the archive is created: \(creation.report?.summary.fileCount ?? 0) files")
        shoot(creationWindow, "17-new-archive-done")
        let strays = ((try? FileManager.default.contentsOfDirectory(atPath: everything.path)) ?? []).filter { $0.hasPrefix(".") && $0.hasSuffix(".7z") }
        check(strays.isEmpty, "no partial archive is left beside the result")
        var reader = ArchiveDelegate()
        reader.password = { "correct horse" }
        if let reopened = try? Archive(url: created, delegate: reader) {
            let made = ArchiveTree(items: reopened.items)
            let names = Set(made.root.children.map { made[$0].name })
            check(names == Set(picks.map(\.lastPathComponent)), "the new archive replaced the old file and holds the chosen items at its top level")
            check(reopened.info.method.contains("ZSTD") && reopened.info.method.contains("7zAES"), "it is Zstandard with AES: \(reopened.info.method)")
            check(reopened.extract(ExtractionRequest(destination: nil), delegate: reader).outcome == .completed, "it tests clean with the password")
        } else {
            check(false, "the created archive opens with its password")
        }
        var noPassword = ArchiveDelegate()
        noPassword.password = { nil }
        check((try? Archive(url: created, delegate: noPassword)) == nil, "it does not open without the password")
        creationWindow.close()

        try? FileManager.default.removeItem(at: scratch)
        exit(failed ? 1 : 0)
    }
}
