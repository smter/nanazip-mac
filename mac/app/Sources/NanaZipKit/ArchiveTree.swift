import Foundation

/// The folder hierarchy implied by the item paths of an archive.
///
/// Archives store a flat list of paths and may leave out entries for
/// intermediate folders, so a node exists for every path component whether or
/// not the archive has an item for it.
public struct ArchiveTree: Sendable {
    public typealias NodeID = Int

    public struct Node: Sendable, Identifiable {
        public let id: NodeID
        public let name: String
        public let parent: NodeID?
        public internal(set) var children: [NodeID] = []
        /// The archive's own entry for this path. Nil for a folder the archive
        /// only implies through the paths of its contents.
        public internal(set) var item: ArchiveItem?
        public internal(set) var isDirectory: Bool
        /// For a folder, the total of everything inside it.
        public internal(set) var size: UInt64 = 0
        public internal(set) var packedSize: UInt64 = 0
        public internal(set) var hasPackedSize = false
        public internal(set) var fileCount = 0
        public internal(set) var folderCount = 0
    }

    public static let rootID: NodeID = 0
    public private(set) var nodes: [Node]

    public var root: Node { nodes[Self.rootID] }
    public subscript(id: NodeID) -> Node { nodes[id] }

    public init(items: [ArchiveItem]) {
        nodes = [Node(id: 0, name: "", parent: nil, isDirectory: true)]
        var childByName: [[String: NodeID]] = [[:]]

        for item in items {
            var current = Self.rootID
            let components = item.path.split(separator: "/", omittingEmptySubsequences: true)
            for (offset, component) in components.enumerated() {
                let name = String(component)
                if let existing = childByName[current][name] {
                    current = existing
                } else {
                    let isLast = offset == components.count - 1
                    let id = nodes.count
                    nodes.append(Node(id: id, name: name, parent: current, isDirectory: !isLast || item.isDirectory))
                    childByName.append([:])
                    nodes[current].children.append(id)
                    childByName[current][name] = id
                    current = id
                }
            }
            guard current != Self.rootID else { continue }
            nodes[current].item = item
            nodes[current].isDirectory = item.isDirectory
            if !item.isDirectory {
                nodes[current].size = item.size ?? 0
                nodes[current].packedSize = item.packedSize ?? 0
                nodes[current].hasPackedSize = item.packedSize != nil
            }
        }

        // Children always have larger ids than their parent, so one reverse
        // pass folds every subtree into its folder.
        for id in stride(from: nodes.count - 1, to: 0, by: -1) {
            let node = nodes[id]
            guard let parent = node.parent else { continue }
            nodes[parent].size += node.size
            nodes[parent].packedSize += node.packedSize
            nodes[parent].hasPackedSize = nodes[parent].hasPackedSize || node.hasPackedSize
            nodes[parent].fileCount += node.isDirectory ? node.fileCount : 1
            nodes[parent].folderCount += node.isDirectory ? node.folderCount + 1 : 0
        }
    }

    /// Path from the archive root, without a leading or trailing slash.
    public func path(of id: NodeID) -> String {
        ancestors(of: id).map(\.name).joined(separator: "/")
    }

    /// The chain of nodes from the first level down to `id`. Empty for the root.
    public func ancestors(of id: NodeID) -> [Node] {
        var chain: [Node] = []
        var current: NodeID? = id
        while let c = current, c != Self.rootID {
            chain.append(nodes[c])
            current = nodes[c].parent
        }
        return chain.reversed()
    }

    public func node(atPath path: String) -> NodeID? {
        var current = Self.rootID
        for component in path.split(separator: "/", omittingEmptySubsequences: true) {
            guard let next = nodes[current].children.first(where: { nodes[$0].name == component }) else { return nil }
            current = next
        }
        return current
    }

    /// Archive indices of the given nodes and everything beneath them.
    public func archiveIndices(under ids: some Sequence<NodeID>) -> [UInt32] {
        var result: [UInt32] = []
        var stack = Array(ids)
        while let id = stack.popLast() {
            let node = nodes[id]
            if let item = node.item { result.append(item.index) }
            stack.append(contentsOf: node.children)
        }
        return result
    }

    /// Every node below `id` whose name contains `query`, ignoring case and
    /// diacritics.
    public func search(_ query: String, under id: NodeID) -> [NodeID] {
        var result: [NodeID] = []
        var stack = nodes[id].children
        while let current = stack.popLast() {
            let node = nodes[current]
            if node.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
                result.append(current)
            }
            stack.append(contentsOf: node.children)
        }
        return result
    }
}
