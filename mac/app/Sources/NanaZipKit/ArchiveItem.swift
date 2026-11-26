import Foundation

/// One entry as the archive stores it.
public struct ArchiveItem: Sendable {
    public let index: UInt32
    public let path: String
    public let isDirectory: Bool
    public let size: UInt64?
    public let packedSize: UInt64?
    public let modified: Date?
    public let crc: UInt32?
    public let method: String
    public let isEncrypted: Bool
    public let posixMode: UInt32
    public let symlinkTarget: String?
}

public struct ArchiveInfo: Sendable {
    public let format: String
    public let method: String
    public let physicalSize: UInt64
    public let headersSize: UInt64
    public let blockCount: UInt64
    public let isSolid: Bool
}
