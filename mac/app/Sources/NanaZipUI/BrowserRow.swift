import Foundation
import NanaZipKit

/// One line of the file table.
public struct BrowserRow: Identifiable, Equatable {
    public let id: ArchiveTree.NodeID
    public let name: String
    public let isDirectory: Bool
    public let size: UInt64
    public let packedSize: UInt64
    public let hasPackedSize: Bool
    public let modified: Date?
    public let kind: String
    public let isEncrypted: Bool
    /// The folder holding this row, shown for search results.
    public let location: String
    /// Sorts rows without a date before every dated row.
    public let modifiedSortKey: Date

    @MainActor
    init(_ node: ArchiveTree.Node, in tree: ArchiveTree) {
        id = node.id
        name = node.name
        isDirectory = node.isDirectory
        size = node.size
        packedSize = node.packedSize
        hasPackedSize = node.hasPackedSize
        modified = node.item?.modified
        kind = node.isDirectory ? FileKind.folderDescription : FileKind.description(forFileNamed: node.name)
        isEncrypted = node.item?.isEncrypted ?? false
        location = node.parent.map { tree.path(of: $0) } ?? ""
        modifiedSortKey = node.item?.modified ?? .distantPast
    }
}
