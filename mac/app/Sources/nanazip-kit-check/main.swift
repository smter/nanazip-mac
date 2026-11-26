import Foundation
import NanaZipKit

// Checks NanaZipKit against real archives without any UI.
// usage: nanazip-kit-check <archive> <scratch dir> [password]

var failed = false
func check(_ condition: Bool, _ what: String) {
    print(condition ? "ok   " : "FAIL ", what)
    if !condition { failed = true }
}

let archiveURL = URL(fileURLWithPath: CommandLine.arguments[1])
let scratch = URL(fileURLWithPath: CommandLine.arguments[2])
let password = CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : nil
try? FileManager.default.removeItem(at: scratch)

var delegate = ArchiveDelegate()
delegate.password = { password }

func milliseconds<T>(_ body: () throws -> T) rethrows -> (T, Double) {
    let started = DispatchTime.now().uptimeNanoseconds
    let value = try body()
    return (value, Double(DispatchTime.now().uptimeNanoseconds - started) / 1e6)
}

let (archive, firstOpen) = try milliseconds { try Archive(url: archiveURL, delegate: delegate) }
let (_, secondOpen) = try milliseconds { try Archive(url: archiveURL, delegate: delegate) }
let (tree, treeBuild) = milliseconds { ArchiveTree(items: archive.items) }
print(String(format: "%d items: first open %.0f ms (loads the codec module), second open %.0f ms, tree of %d nodes %.0f ms",
             archive.items.count, firstOpen, secondOpen, tree.nodes.count, treeBuild))

let files = archive.items.filter { !$0.isDirectory }
check(tree.root.fileCount == files.count, "tree counts every file: \(tree.root.fileCount)")
check(tree.root.size == files.reduce(0) { $0 + ($1.size ?? 0) }, "root size is the sum of file sizes: \(tree.root.size)")
check(Set(tree.archiveIndices(under: [ArchiveTree.rootID])) == Set(archive.items.map(\.index)), "every item is reachable from the root")
check(tree.nodes.dropFirst().allSatisfy { tree.node(atPath: tree.path(of: $0.id)) == $0.id }, "path lookup round-trips for every node")

var progressCalls = 0
delegate.progress = { _ in progressCalls += 1; return true }
let test = archive.extract(ExtractionRequest(destination: nil), delegate: delegate)
check(test.outcome == .completed && test.failures.isEmpty, "test passes: \(test.fileCount) files, \(progressCalls) progress calls")

// A folder extracted on its own lands directly in the destination.
if let folder = tree.root.children.map({ tree[$0] }).filter(\.isDirectory).max(by: { $0.fileCount < $1.fileCount }) {
    var request = ExtractionRequest(
        indices: tree.archiveIndices(under: folder.children), destination: scratch.appendingPathComponent("partial"),
        stripPrefix: tree.path(of: folder.id))
    request.overwrite = .replaceAll
    let summary = archive.extract(request, delegate: delegate)
    let extracted = (try? FileManager.default.subpathsOfDirectory(atPath: request.destination!.path)) ?? []
    check(summary.outcome == .completed, "extracts the contents of '\(folder.name)'")
    check(summary.fileCount == folder.fileCount && summary.folderCount == folder.folderCount,
          "reports \(summary.fileCount) files and \(summary.folderCount) folders, not the items a solid block reads past")
    check(extracted.count == folder.fileCount + folder.folderCount,
          "wrote \(extracted.count) entries, the folder holds \(folder.fileCount + folder.folderCount)")
    check(!FileManager.default.fileExists(atPath: request.destination!.appendingPathComponent(folder.name).path)
          || folder.children.contains { tree[$0].name == folder.name },
          "the folder's own name is stripped from the output paths")

    var asked = 0
    delegate.overwrite = { _ in asked += 1; return .skipAll }
    request.overwrite = .ask
    _ = archive.extract(request, delegate: delegate)
    check(asked == 1, "extracting again asks about overwriting once, then honours 'skip all'")
}

delegate.progress = { _ in false }
var whole = ExtractionRequest(destination: scratch.appendingPathComponent("cancelled"))
whole.overwrite = .replaceAll
let cancelled = archive.extract(whole, delegate: delegate)
check(cancelled.outcome == .cancelled && cancelled.fileCount < files.count,
      "refusing the first progress report cancels before everything is written: \(cancelled.outcome), \(cancelled.fileCount) of \(files.count) files")

try? FileManager.default.removeItem(at: scratch)
exit(failed ? 1 : 0)
