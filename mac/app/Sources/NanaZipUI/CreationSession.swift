import Foundation
import NanaZipKit
import Observation

/// The state of one New Archive window: what goes in, how it is packed, and
/// the progress of packing it.
@MainActor @Observable
public final class CreationSession {
    public private(set) var inputs: [URL] = []
    public var selection = Set<URL>()
    public var format = ArchiveFormat.sevenZip {
        didSet { if format != oldValue { method = format.methods.first } }
    }
    public var method: CompressionMethod? = ArchiveFormat.sevenZip.methods.first
    public var level = CompressionLevel.normal
    public var password = ""
    public var passwordAgain = ""
    public var encryptsNames = false

    public private(set) var activity: Activity?
    public var report: OperationReport?

    public init(inputs: [URL] = []) {
        add(inputs)
    }

    public func add(_ urls: [URL]) {
        for url in urls.map(\.standardizedFileURL) where !inputs.contains(url) {
            inputs.append(url)
        }
    }

    public func removeSelection() {
        inputs.removeAll(where: selection.contains)
        selection = []
    }

    public var isBusy: Bool { activity != nil }
    public var usesPassword: Bool { format.supportsPassword && !password.isEmpty }
    public var passwordsMatch: Bool { password == passwordAgain }
    public var canCreate: Bool {
        !inputs.isEmpty && !isBusy && (!format.supportsPassword || passwordsMatch)
    }

    /// A file name for the archive: the single input's name, or the name of
    /// the folder the inputs share.
    public var suggestedName: String {
        let base: String
        if inputs.count == 1 {
            let only = inputs[0]
            base = only.hasDirectoryPath ? only.lastPathComponent : only.deletingPathExtension().lastPathComponent
        } else {
            base = inputs.first?.deletingLastPathComponent().lastPathComponent ?? "Archive"
        }
        return (base.isEmpty ? "Archive" : base) + "." + format.fileExtension
    }

    public var suggestedDirectory: URL? {
        inputs.first?.deletingLastPathComponent()
    }

    /// Packs the inputs into `destination`, replacing a file already there
    /// only once the new archive is complete.
    public func create(at destination: URL) {
        guard canCreate else { return }
        let partial = destination.deletingLastPathComponent()
            .appendingPathComponent(".\(UUID().uuidString).\(format.fileExtension)")
        var request = CreationRequest(destination: partial, inputs: inputs, format: format)
        request.method = method
        request.level = level
        request.password = usesPassword ? password : nil
        request.encryptsNames = encryptsNames

        let activity = Activity(kind: .compressing)
        self.activity = activity
        report = nil
        var delegate = ArchiveDelegate()
        delegate.progress = { progress in
            DispatchQueue.main.async { activity.progress = progress }
            return !activity.isCancelled
        }
        DispatchQueue.global(qos: .userInitiated).async {
            var summary = ArchiveWriter.create(request, delegate: delegate)
            if summary.outcome == .completed {
                do {
                    if FileManager.default.fileExists(atPath: destination.path) {
                        _ = try FileManager.default.replaceItemAt(destination, withItemAt: partial)
                    } else {
                        try FileManager.default.moveItem(at: partial, to: destination)
                    }
                } catch {
                    summary = OperationSummary(
                        outcome: .failed, fileCount: 0, folderCount: 0,
                        failures: [OperationFailure(path: destination.path, message: error.localizedDescription)])
                }
            }
            try? FileManager.default.removeItem(at: partial)
            let finished = summary
            DispatchQueue.main.async {
                self.activity = nil
                if finished.outcome != .cancelled {
                    self.report = OperationReport(
                        kind: .compressing, summary: finished, destination: destination, requestedBytes: 0)
                }
            }
        }
    }
}
