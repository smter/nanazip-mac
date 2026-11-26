import Foundation
import NanaZipKit
import Observation

/// What an operation is doing, for the progress display.
@MainActor @Observable
public final class Activity {
    public enum Kind { case extracting, testing, preparingPreview }
    public let kind: Kind
    public var progress: ExtractionProgress?
    private let cancelled = Flag()

    init(kind: Kind) { self.kind = kind }

    public func cancel() { cancelled.set() }
    nonisolated var isCancelled: Bool { cancelled.isSet }
}

final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.withLock { value } }
    func set() { lock.withLock { value = true } }
}

/// A question the engine is blocked on until the user answers.
public enum Prompt: Identifiable {
    case password(reply: (String?) -> Void)
    case overwrite(OverwritePrompt, reply: (OverwriteAnswer) -> Void)

    public var id: String {
        switch self {
        case .password: "password"
        case .overwrite(let prompt, _): "overwrite:" + prompt.existing.path
        }
    }
}

public struct OperationReport: Identifiable {
    public let id = UUID()
    public let kind: Activity.Kind
    public let summary: ExtractionSummary
    public let destination: URL?
}

/// One open archive and everything its window shows: where the user is in the
/// folder tree, what is selected, and what the engine is doing.
@MainActor @Observable
public final class ArchiveSession {
    public typealias NodeID = ArchiveTree.NodeID

    public let archive: Archive
    public let tree: ArchiveTree

    public private(set) var folder: NodeID = ArchiveTree.rootID
    public private(set) var rows: [BrowserRow] = []
    public var selection = Set<NodeID>()
    public var sortOrder = [KeyPathComparator(\BrowserRow.name, comparator: .localizedStandard)] {
        didSet { reload() }
    }
    public var searchText = "" {
        didSet { if searchText != oldValue { reload() } }
    }
    public var expandedFolders: Set<NodeID> = [ArchiveTree.rootID]

    public private(set) var activity: Activity?
    public var prompt: Prompt?
    public var report: OperationReport?
    public var previewURL: URL?

    private var backStack: [NodeID] = []
    private var forwardStack: [NodeID] = []
    private var previewDirectory: URL?

    public init(archive: Archive) {
        self.archive = archive
        tree = ArchiveTree(items: archive.items)
        reload()
    }

    public var name: String { archive.url.lastPathComponent }
    public var isSearching: Bool { !searchText.isEmpty }
    public var isBusy: Bool { activity != nil }

    // MARK: Navigation

    public var canGoBack: Bool { !backStack.isEmpty }
    public var canGoForward: Bool { !forwardStack.isEmpty }
    public var canGoUp: Bool { folder != ArchiveTree.rootID }

    public func go(to id: NodeID) {
        guard id != folder, tree[id].isDirectory else { return }
        backStack.append(folder)
        forwardStack.removeAll()
        show(id)
    }

    public func goBack() {
        guard let previous = backStack.popLast() else { return }
        forwardStack.append(folder)
        show(previous)
    }

    public func goForward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(folder)
        show(next)
    }

    public func goUp() {
        if let parent = tree[folder].parent { go(to: parent) }
    }

    private func show(_ id: NodeID) {
        folder = id
        selection = []
        searchText = ""
        expandedFolders.formUnion(tree.ancestors(of: id).compactMap(\.parent))
        reload()
    }

    private func reload() {
        let ids = isSearching ? tree.search(searchText, under: folder) : tree[folder].children
        var sorted = ids.map { BrowserRow(tree[$0], in: tree) }
        sorted.sort(using: sortOrder)
        rows = sorted.filter(\.isDirectory) + sorted.filter { !$0.isDirectory }
        selection.formIntersection(ids)
    }

    /// Double-click or Return: enter a folder, preview a file.
    public func activate(_ ids: Set<NodeID>) {
        if ids.count == 1, let id = ids.first, tree[id].isDirectory {
            go(to: id)
        } else {
            preview(ids)
        }
    }

    // MARK: Operations

    /// Where "extract everything" should put files under `base`: straight
    /// into it when the archive has a single top-level entry, otherwise into
    /// a folder named after the archive so the contents stay together.
    public func destinationForEverything(in base: URL) -> URL {
        tree.root.children.count > 1
            ? base.appendingPathComponent(archive.url.deletingPathExtension().lastPathComponent)
            : base
    }

    public func extractEverything(into base: URL, overwrite: OverwritePolicy = .ask) {
        var request = ExtractionRequest(destination: destinationForEverything(in: base))
        request.overwrite = overwrite
        run(.extracting, request)
    }

    /// Extracts the given entries, with folders' contents, so they land
    /// directly in `destination`.
    public func extract(_ ids: Set<NodeID>, into destination: URL, overwrite: OverwritePolicy = .ask) {
        guard !ids.isEmpty else { return }
        var request = ExtractionRequest(
            indices: tree.archiveIndices(under: ids), destination: destination, stripPrefix: commonParentPath(of: ids))
        request.overwrite = overwrite
        run(.extracting, request)
    }

    public func test() {
        run(.testing, ExtractionRequest(destination: nil))
    }

    /// Extracts the files among `ids` to a temporary folder and hands the
    /// first one to Quick Look.
    public func preview(_ ids: Set<NodeID>) {
        let files = ids.filter { !tree[$0].isDirectory }.sorted()
        guard let first = files.first else { return }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NanaZip Preview \(UUID().uuidString)")
        discardPreview()
        previewDirectory = directory
        var request = ExtractionRequest(
            indices: tree.archiveIndices(under: files), destination: directory, stripPrefix: commonParentPath(of: ids))
        request.overwrite = .replaceAll
        let relative = String(tree.path(of: first).dropFirst(commonParentPath(of: ids).count))
        run(.preparingPreview, request) { [weak self] summary in
            guard summary.outcome == .completed else { return true }
            self?.previewURL = directory.appendingPathComponent(relative)
            return false
        }
    }

    public func discardPreview() {
        if let previewDirectory { try? FileManager.default.removeItem(at: previewDirectory) }
        previewDirectory = nil
    }

    private func commonParentPath(of ids: Set<NodeID>) -> String {
        let parents = Set(ids.compactMap { tree[$0].parent })
        let parent = parents.count == 1 ? parents.first! : folder
        return tree.path(of: parent)
    }

    /// Runs `request` off the main thread. `finish` returns whether to show
    /// a report.
    private func run(_ kind: Activity.Kind, _ request: ExtractionRequest,
                     finish: @escaping @MainActor (ExtractionSummary) -> Bool = { _ in true }) {
        guard activity == nil else { return }
        let activity = Activity(kind: kind)
        self.activity = activity
        report = nil

        var delegate = ArchiveDelegate()
        delegate.progress = { progress in
            DispatchQueue.main.async { activity.progress = progress }
            return !activity.isCancelled
        }
        delegate.password = { [weak self] in
            self?.ask { reply in .password(reply: reply) } ?? nil
        }
        delegate.overwrite = { [weak self] prompt in
            self?.ask { reply in .overwrite(prompt, reply: reply) } ?? .cancel
        }

        let archive = self.archive
        DispatchQueue.global(qos: .userInitiated).async {
            let summary = archive.extract(request, delegate: delegate)
            DispatchQueue.main.async {
                self.activity = nil
                self.prompt = nil
                if finish(summary), summary.outcome != .cancelled {
                    self.report = OperationReport(kind: kind, summary: summary, destination: request.destination)
                }
            }
        }
    }

    /// Called on the engine's thread: shows a prompt and waits for the answer.
    private nonisolated func ask<Answer>(_ make: @escaping (@escaping (Answer) -> Void) -> Prompt) -> Answer {
        let answered = DispatchSemaphore(value: 0)
        var answer: Answer!
        DispatchQueue.main.async {
            self.prompt = make { given in
                answer = given
                self.prompt = nil
                answered.signal()
            }
        }
        answered.wait()
        return answer
    }
}
