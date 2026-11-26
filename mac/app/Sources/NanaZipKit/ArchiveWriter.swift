import CNanaZipEngine
import Foundation

/// A compression method a format can use, with the engine's name for it.
public struct CompressionMethod: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
}

public enum CompressionLevel: Int, Sendable, CaseIterable, Identifiable {
    case store = 0, fastest = 1, fast = 3, normal = 5, maximum = 7, ultra = 9
    public var id: Int { rawValue }
}

/// An archive format NanaZip can write, and what it can be asked to do.
/// Everything the creation UI offers comes from this table.
public struct ArchiveFormat: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let fileExtension: String
    /// Empty for a format that only stores files. The first is the default.
    public let methods: [CompressionMethod]
    public let supportsPassword: Bool
    /// Whether file names can be hidden as well as contents.
    public let supportsEncryptedNames: Bool
    /// The engine property that selects the method.
    let methodProperty: String

    public static let sevenZip = ArchiveFormat(
        id: "7z", name: "7z", fileExtension: "7z",
        methods: [
            CompressionMethod(id: "lzma2", name: "LZMA2"),
            CompressionMethod(id: "zstd", name: "Zstandard"),
            CompressionMethod(id: "ppmd", name: "PPMd"),
            CompressionMethod(id: "bzip2", name: "BZip2"),
        ],
        supportsPassword: true, supportsEncryptedNames: true, methodProperty: "0")

    public static let zip = ArchiveFormat(
        id: "zip", name: "ZIP", fileExtension: "zip",
        methods: [
            CompressionMethod(id: "Deflate", name: "Deflate"),
            CompressionMethod(id: "ZSTD", name: "Zstandard"),
            CompressionMethod(id: "BZip2", name: "BZip2"),
            CompressionMethod(id: "LZMA", name: "LZMA"),
        ],
        supportsPassword: true, supportsEncryptedNames: false, methodProperty: "m")

    public static let tar = ArchiveFormat(
        id: "tar", name: "TAR", fileExtension: "tar", methods: [],
        supportsPassword: false, supportsEncryptedNames: false, methodProperty: "")

    public static let all = [sevenZip, zip, tar]
}

public struct CreationRequest: Sendable {
    public var destination: URL
    /// Files and folders to add. Each is stored under its own name.
    public var inputs: [URL]
    public var format: ArchiveFormat
    /// Nil uses the format's default.
    public var method: CompressionMethod?
    public var level: CompressionLevel = .normal
    public var password: String?
    public var encryptsNames = false

    public init(destination: URL, inputs: [URL], format: ArchiveFormat) {
        self.destination = destination
        self.inputs = inputs
        self.format = format
    }

    /// The engine properties this request amounts to.
    var properties: [(name: String, value: String)] {
        var result: [(String, String)] = []
        guard !format.methods.isEmpty else { return result }
        if level == .store {
            result.append(("x", "0"))
        } else {
            if let method = method ?? format.methods.first {
                result.append((format.methodProperty, method.id))
            }
            result.append(("x", String(level.rawValue)))
        }
        if format.supportsPassword, password != nil {
            // ZIP's default cipher is the broken ZipCrypto.
            if format == .zip { result.append(("em", "AES256")) }
            if format.supportsEncryptedNames, encryptsNames { result.append(("he", "on")) }
        }
        return result
    }
}

public enum ArchiveWriter {
    /// Writes a new archive, blocking the caller. Fails when the destination
    /// exists. Uses `delegate.progress` only.
    public static func create(_ request: CreationRequest, delegate: ArchiveDelegate = ArchiveDelegate()) -> OperationSummary {
        if case .failure(let error) = Engine.ready {
            return OperationSummary(
                outcome: .failed, fileCount: 0, folderCount: 0,
                failures: [OperationFailure(path: nil, message: error.localizedDescription)])
        }
        let password = request.format.supportsPassword ? request.password : nil
        var strings: [UnsafeMutablePointer<CChar>] = []
        defer { strings.forEach { free($0) } }
        func c(_ string: String) -> UnsafePointer<CChar> {
            let copy = strdup(string)!
            strings.append(copy)
            return UnsafePointer(copy)
        }
        let properties = request.properties.map { NZProperty(name: c($0.name), value: c($0.value)) }
        let inputs: [UnsafePointer<CChar>?] = request.inputs.map { c($0.path) }

        let run = Bridge.run(delegate) { callbacks in
            properties.withUnsafeBufferPointer { properties in
                var options = NZCreateOptions(
                    format: c(request.format.id), properties: properties.baseAddress,
                    propertyCount: UInt32(properties.count), password: password.map(c))
                return nz_create(request.destination.path, inputs, UInt32(inputs.count), &options, callbacks)
            }
        }
        return OperationSummary(run.value, failures: run.failures)
    }
}
