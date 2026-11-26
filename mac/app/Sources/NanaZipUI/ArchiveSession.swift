import Foundation
import NanaZipKit
import Observation

/// What an operation is doing, for the progress display.
@MainActor @Observable
public final class Activity {
    public enum Kind: Sendable { case extracting, testing, preparingPreview, compressing }
    public let kind: Kind
    public var progress: OperationProgress?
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
    public let summary: OperationSummary
    /// The folder extracted into, or the archive that was created.
    public let destination: URL?
    /// Size of everything that was asked for.
    public let requestedBytes: UInt64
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

    @ObservationIgnored private var subfolderCache: [NodeID: [NodeID]] = [:]

    public init(archive: Archive) {
        self.archive = archive
        tree = ArchiveTree(items: archive.items)
        hasEncryptedItems = archive.items.contains(where: \.isEncrypted)
        reload()
    }

    public let hasEncryptedItems: Bool

    /// The folders directly inside `id`, in display order.
    public func subfolders(of id: NodeID) -> [NodeID] {
        if let cached = subfolderCache[id] { return cached }
        let folders = tree[id].children.filter { tree[$0].isDirectory }
            .sorted { tree[$0].name.localizedStandardCompare(tree[$1].name) == .orderedAscending }
        subfolderCache[id] = folders
        return folders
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
        if !selection.isEmpty { selection = [] }
        if !searchText.isEmpty { searchText = "" }
        expandedFolders.formUnion(tree.ancestors(of: id).compactMap(\.parent))
        reload()
    }

    private func reload() {
        let ids = isSearching ? tree.search(searchText, under: folder) : tree[folder].children
        var sorted = ids.map { BrowserRow(tree[$0], in: tree) }
        sorted.sort(using: sortOrder)
        rows = sorted.filter(\.isDirectory) + sorted.filter { !$0.isDirectory }
        let kept = selection.intersection(ids)
        if kept != selection { selection = kept }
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
        run(.extracting, request, bytes: tree.root.size)
    }

    /// Extracts the given entries, with folders' contents. Paths are written
    /// relative to the folder being shown, so a selected entry lands directly
    /// in `destination`.
    public func extract(_ ids: Set<NodeID>, into destination: URL, overwrite: OverwritePolicy = .ask) {
        guard !ids.isEmpty else { return }
        var request = ExtractionRequest(
            indices: tree.archiveIndices(under: ids), destination: destination, stripPrefix: tree.path(of: folder))
        request.overwrite = overwrite
        run(.extracting, request, bytes: ids.reduce(0) { $0 + tree[$1].size })
    }

    public func test() {
        run(.testing, ExtractionRequest(destination: nil), bytes: tree.root.size)
    }

    /// Extracts the first file among `ids` to a temporary folder and hands it
    /// to Quick Look.
    public func preview(_ ids: Set<NodeID>) {
        guard let id = ids.sorted().first(where: { !tree[$0].isDirectory }), let item = tree[id].item else { return }
        discardPreview()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NanaZip Preview \(UUID().uuidString)")
        previewDirectory = directory
        var request = ExtractionRequest(indices: [item.index], destination: directory)
        request.flatten = true
        request.overwrite = .replaceAll
        let name = tree[id].name
        run(.preparingPreview, request, bytes: tree[id].size) { [weak self] summary in
            guard summary.outcome == .completed else { return true }
            self?.previewURL = directory.appendingPathComponent(name)
            return false
        }
    }

    public var canPreviewSelection: Bool {
        selection.contains { !tree[$0].isDirectory }
    }

    public func discardPreview() {
        if let previewDirectory { try? FileManager.default.removeItem(at: previewDirectory) }
        previewDirectory = nil
    }

    /// Runs `request` off the main thread. `finish` returns whether to show
    /// a report.
    private func run(_ kind: Activity.Kind, _ request: ExtractionRequest, bytes: UInt64,
                     finish: @escaping @MainActor (OperationSummary) -> Bool = { _ in true }) {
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
                    self.report = OperationReport(
                        kind: kind, summary: summary, destination: request.destination, requestedBytes: bytes)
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
