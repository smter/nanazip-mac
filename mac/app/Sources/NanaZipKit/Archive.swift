import CNanaZipEngine
import Foundation

public enum ArchiveError: Error, LocalizedError, Equatable {
    case cancelled
    case notAnArchive(String)
    case wrongPassword(String)
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .cancelled: String(localized: "The operation was cancelled.")
        case .notAnArchive(let message), .wrongPassword(let message), .failed(let message): message
        }
    }
}

public struct OverwritePrompt: Sendable {
    public struct Side: Sendable {
        public let path: String
        public let size: UInt64
        public let modified: Date?
    }
    public let existing: Side
    public let incoming: Side
}

public enum OverwriteAnswer: Sendable {
    case replace, replaceAll, skip, skipAll, keepBoth, cancel
}

public enum OverwritePolicy: Sendable {
    case ask, replaceAll, skipAll, keepBoth
}

public struct OperationProgress: Sendable {
    public let completedBytes: UInt64
    public let totalBytes: UInt64
    public let currentPath: String?

    public var fraction: Double {
        totalBytes == 0 ? 0 : min(1, Double(completedBytes) / Double(totalBytes))
    }
}

public struct OperationFailure: Sendable, Identifiable {
    public let id = UUID()
    public let path: String?
    public let message: String

    public init(path: String?, message: String) {
        self.path = path
        self.message = message
    }
}

public struct OperationSummary: Sendable {
    public enum Outcome: Sendable, Equatable { case completed, cancelled, wrongPassword, failed }
    public let outcome: Outcome
    /// Requested files and folders that were processed without error.
    public let fileCount: UInt64
    public let folderCount: UInt64
    public let failures: [OperationFailure]

    public init(outcome: Outcome, fileCount: UInt64, folderCount: UInt64, failures: [OperationFailure]) {
        self.outcome = outcome
        self.fileCount = fileCount
        self.folderCount = folderCount
        self.failures = failures
    }
}

/// What the engine may ask for while it works. Every closure is called on the
/// engine's own queue and may block until it has an answer.
public struct ArchiveDelegate: @unchecked Sendable {
    public var password: () -> String? = { nil }
    public var progress: (OperationProgress) -> Bool = { _ in true }
    public var overwrite: (OverwritePrompt) -> OverwriteAnswer = { _ in .replaceAll }
    public init() {}
}

public struct ExtractionRequest: Sendable {
    /// Nil extracts the whole archive.
    public var indices: [UInt32]?
    /// Nil checks the data without writing anything.
    public var destination: URL?
    /// Leading folders to drop from every extracted path.
    public var stripPrefix: String?
    public var flatten = false
    public var overwrite: OverwritePolicy = .ask

    public init(indices: [UInt32]? = nil, destination: URL?, stripPrefix: String? = nil) {
        self.indices = indices
        self.destination = destination
        self.stripPrefix = stripPrefix
    }
}

/// An open archive. Calls are serialised on a private queue because the
/// engine keeps per-archive state.
public final class Archive: @unchecked Sendable {
    public let url: URL
    public let info: ArchiveInfo
    public let items: [ArchiveItem]

    private let handle: OpaquePointer
    private let queue = DispatchQueue(label: "org.nanazip.archive", qos: .userInitiated)

    /// Opens `url`, blocking the caller. `delegate.password` is consulted only
    /// when the archive's headers are encrypted.
    public init(url: URL, delegate: ArchiveDelegate = ArchiveDelegate()) throws {
        try Engine.ready.get()
        self.url = url

        var status = NZStatusOK
        var message: UnsafeMutablePointer<CChar>?
        let opened = Bridge.run(delegate) { callbacks in
            nz_open(url.path, callbacks, &status, &message)
        }
        guard let opened = opened.value else {
            let text = Engine.takeMessage(message) ?? String(localized: "The archive could not be opened.")
            switch status {
            case NZStatusCancelled: throw ArchiveError.cancelled
            case NZStatusNotAnArchive: throw ArchiveError.notAnArchive(text)
            case NZStatusWrongPassword: throw ArchiveError.wrongPassword(text)
            default: throw ArchiveError.failed(text)
            }
        }
        handle = opened

        var raw = NZArchiveInfo()
        nz_archive_info(handle, &raw)
        info = ArchiveInfo(
            format: String(cString: raw.format), method: String(cString: raw.method),
            physicalSize: raw.physicalSize, headersSize: raw.headersSize,
            blockCount: raw.blockCount, isSolid: raw.isSolid)

        var loaded: [ArchiveItem] = []
        loaded.reserveCapacity(Int(raw.itemCount))
        var item = NZItem()
        for index in 0..<raw.itemCount where nz_get_item(handle, index, &item) {
            loaded.append(ArchiveItem(
                index: index,
                path: String(cString: item.path),
                isDirectory: item.isDirectory,
                size: item.hasSize ? item.size : nil,
                packedSize: item.hasPackedSize ? item.packedSize : nil,
                modified: item.hasModified ? Date(timeIntervalSince1970: item.modified) : nil,
                crc: item.hasCRC ? item.crc : nil,
                method: String(cString: item.method),
                isEncrypted: item.isEncrypted,
                posixMode: item.posixMode,
                symlinkTarget: item.symlinkTarget.map { String(cString: $0) }))
        }
        items = loaded
    }

    deinit {
        nz_close(handle)
    }

    /// Extracts or tests, blocking the caller until the engine finishes.
    public func extract(_ request: ExtractionRequest, delegate: ArchiveDelegate = ArchiveDelegate()) -> OperationSummary {
        queue.sync {
            var flags: UInt32 = 0
            if request.destination == nil { flags |= NZExtractTest.rawValue }
            if request.flatten { flags |= NZExtractFlatten.rawValue }
            switch request.overwrite {
            case .ask: break
            case .replaceAll: flags |= NZExtractOverwriteAll.rawValue
            case .skipAll: flags |= NZExtractSkipExisting.rawValue
            case .keepBoth: flags |= NZExtractRenameIncoming.rawValue
            }

            let run = Bridge.run(delegate) { callbacks in
                if let indices = request.indices {
                    indices.withUnsafeBufferPointer {
                        nz_extract(handle, $0.baseAddress, UInt32($0.count), request.destination?.path,
                                   request.stripPrefix, flags, callbacks)
                    }
                } else {
                    nz_extract(handle, nil, 0, request.destination?.path, request.stripPrefix, flags, callbacks)
                }
            }
            return OperationSummary(run.value, failures: run.failures)
        }
    }
}

extension OperationSummary {
    init(_ result: NZResult, failures: [OperationFailure]) {
        let outcome: Outcome = switch result.status {
        case NZStatusOK: .completed
        case NZStatusCancelled: .cancelled
        case NZStatusWrongPassword: .wrongPassword
        default: .failed
        }
        self.init(outcome: outcome, fileCount: result.fileCount, folderCount: result.folderCount, failures: failures)
    }
}

enum Engine {
    /// Loads the codec module once. In an app bundle it sits in
    /// Contents/Frameworks; next to the executable otherwise.
    static let ready: Result<Void, ArchiveError> = {
        let executableDirectory = Bundle.main.executableURL!.resolvingSymlinksInPath().deletingLastPathComponent()
        let candidates = [Bundle.main.privateFrameworksURL, executableDirectory].compactMap { $0 }
        let directory = (candidates.first {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent("NanaZip.Core.so").path)
        } ?? executableDirectory).path
        var message: UnsafeMutablePointer<CChar>?
        guard nz_initialize(directory, &message) == NZStatusOK else {
            return .failure(.failed(takeMessage(message) ?? String(localized: "The NanaZip engine could not start.")))
        }
        return .success(())
    }()

    static func takeMessage(_ message: UnsafeMutablePointer<CChar>?) -> String? {
        guard let message else { return nil }
        defer { free(message) }
        return String(cString: message)
    }
}

/// Carries Swift closures across the C callback boundary for one engine call.
final class Bridge {
    let delegate: ArchiveDelegate
    var failures: [OperationFailure] = []

    init(_ delegate: ArchiveDelegate) { self.delegate = delegate }

    static func run<T>(_ delegate: ArchiveDelegate, _ body: (UnsafePointer<NZCallbacks>) -> T) -> (value: T, failures: [OperationFailure]) {
        let bridge = Bridge(delegate)
        var callbacks = NZCallbacks(
            context: Unmanaged.passUnretained(bridge).toOpaque(),
            password: { context in
                Bridge.from(context).delegate.password().flatMap { strdup($0) }
            },
            progress: { context, completed, total, path in
                Bridge.from(context).delegate.progress(OperationProgress(
                    completedBytes: completed, totalBytes: total, currentPath: path.map { String(cString: $0) }))
            },
            overwrite: { context, existingPath, existing, incomingPath, incoming in
                func side(_ path: UnsafePointer<CChar>?, _ stamp: NZFileStamp) -> OverwritePrompt.Side {
                    OverwritePrompt.Side(
                        path: path.map { String(cString: $0) } ?? "", size: stamp.size,
                        modified: stamp.modified.isNaN ? nil : Date(timeIntervalSince1970: stamp.modified))
                }
                let prompt = OverwritePrompt(existing: side(existingPath, existing), incoming: side(incomingPath, incoming))
                return switch Bridge.from(context).delegate.overwrite(prompt) {
                case .replace: NZOverwriteYes
                case .replaceAll: NZOverwriteYesToAll
                case .skip: NZOverwriteNo
                case .skipAll: NZOverwriteNoToAll
                case .keepBoth: NZOverwriteAutoRename
                case .cancel: NZOverwriteCancel
                }
            },
            failure: { context, path, message in
                Bridge.from(context).failures.append(OperationFailure(
                    path: path.map { String(cString: $0) }, message: message.map { String(cString: $0) } ?? ""))
            })
        let value = withExtendedLifetime(bridge) { body(&callbacks) }
        return (value, bridge.failures)
    }

    private static func from(_ context: UnsafeMutableRawPointer?) -> Bridge {
        Unmanaged<Bridge>.fromOpaque(context!).takeUnretainedValue()
    }
}
