import ExhaleCore
import Foundation
import ScanKit

public typealias NodeIndex = Int32

public struct NodeFlags: OptionSet, Sendable, Hashable {
    public let rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }

    public static let directory = NodeFlags(rawValue: 1 << 0)
    public static let symlink = NodeFlags(rawValue: 1 << 1)
    public static let hardLink = NodeFlags(rawValue: 1 << 2)
    public static let hardLinkDuplicate = NodeFlags(rawValue: 1 << 3)
    public static let possibleClone = NodeFlags(rawValue: 1 << 4)
    /// The directory could not be read; its size is not included.
    public static let locked = NodeFlags(rawValue: 1 << 5)
    public static let otherVolume = NodeFlags(rawValue: 1 << 6)
    /// The directory's listing finished (it may still have had issues).
    public static let listed = NodeFlags(rawValue: 1 << 7)
    /// The listing had errors, so its total may be incomplete.
    public static let partial = NodeFlags(rawValue: 1 << 8)
    public static let metadataError = NodeFlags(rawValue: 1 << 9)
}

/// A compact scan tree stored as parallel arrays (struct-of-arrays), as
/// specified in the feature report's data model.
///
/// Directory sizes are aggregates of everything below them. Allocated,
/// logical and possibly-shared (clone) bytes are tracked separately and
/// never mixed.
public struct ScanTree: Sendable {
    public static let root: NodeIndex = 0
    static let none: NodeIndex = -1

    public private(set) var rootPath: String
    public internal(set) var parent: [NodeIndex] = []
    public internal(set) var firstChild: [NodeIndex] = []
    public internal(set) var nextSibling: [NodeIndex] = []
    /// Allocated bytes; aggregated for directories. Duplicate hard links count as 0.
    public internal(set) var allocated: [UInt64] = []
    /// Logical bytes; aggregated for directories.
    public internal(set) var logical: [UInt64] = []
    /// Allocated bytes in files that may share blocks with APFS clones; aggregated.
    public internal(set) var possiblyShared: [UInt64] = []
    /// Modification time in seconds since 1970, or `Int64.min` when unknown.
    public internal(set) var modified: [Int64] = []
    public internal(set) var flags: [NodeFlags] = []
    /// Interned names. One entry per node; the root's name is the root path.
    public internal(set) var names: [String] = []

    init(rootPath: String) {
        self.rootPath = rootPath
        _ = append(name: rootPath, parent: Self.none, allocated: 0, logical: 0, modified: .min, flags: [.directory])
    }

    public var count: Int { parent.count }

    // MARK: - Queries

    public func name(of node: NodeIndex) -> String { names[Int(node)] }

    public func isDirectory(_ node: NodeIndex) -> Bool { flags[Int(node)].contains(.directory) }

    public func children(of node: NodeIndex) -> [NodeIndex] {
        var result: [NodeIndex] = []
        var child = firstChild[Int(node)]
        while child != Self.none {
            result.append(child)
            child = nextSibling[Int(child)]
        }
        return result
    }

    /// Children sorted by allocated size, largest first.
    public func largestChildren(of node: NodeIndex, limit: Int) -> [NodeIndex] {
        let sorted = children(of: node).sorted { allocated[Int($0)] > allocated[Int($1)] }
        return Array(sorted.prefix(limit))
    }

    public func parent(of node: NodeIndex) -> NodeIndex? {
        let value = parent[Int(node)]
        return value == Self.none ? nil : value
    }

    /// Absolute path, rebuilt from parent links.
    public func path(of node: NodeIndex) -> String {
        var components: [String] = []
        var current = node
        while let up = parent(of: current) {
            components.append(names[Int(current)])
            current = up
        }
        guard !components.isEmpty else { return rootPath }
        let suffix = components.reversed().joined(separator: "/")
        return rootPath.hasSuffix("/") ? rootPath + suffix : rootPath + "/" + suffix
    }

    public func snapshot(of node: NodeIndex) -> NodeSnapshot {
        let i = Int(node)
        return NodeSnapshot(
            index: node,
            name: names[i],
            path: path(of: node),
            allocatedBytes: allocated[i],
            logicalBytes: logical[i],
            possiblySharedBytes: possiblyShared[i],
            modified: modified[i] == .min ? nil : Date(timeIntervalSince1970: TimeInterval(modified[i])),
            flags: flags[i]
        )
    }

    // MARK: - Mutation (TreeBuilder only)

    mutating func append(
        name: String,
        parent parentIndex: NodeIndex,
        allocated: UInt64,
        logical: UInt64,
        modified: Int64,
        flags: NodeFlags
    ) -> NodeIndex {
        let index = NodeIndex(parent.count)
        parent.append(parentIndex)
        firstChild.append(Self.none)
        nextSibling.append(Self.none)
        self.allocated.append(allocated)
        self.logical.append(logical)
        possiblyShared.append(0)
        self.modified.append(modified)
        self.flags.append(flags)
        names.append(name)
        if parentIndex != Self.none {
            nextSibling[Int(index)] = firstChild[Int(parentIndex)]
            firstChild[Int(parentIndex)] = index
        }
        return index
    }

    /// Adds sizes to a node and all of its ancestors.
    mutating func addToAncestry(of node: NodeIndex, allocated a: UInt64, logical l: UInt64, possiblyShared s: UInt64) {
        guard a != 0 || l != 0 || s != 0 else { return }
        var current = node
        while current != Self.none {
            let i = Int(current)
            allocated[i] &+= a
            logical[i] &+= l
            possiblyShared[i] &+= s
            current = parent[i]
        }
    }

    mutating func insertFlags(_ newFlags: NodeFlags, at node: NodeIndex) {
        flags[Int(node)].formUnion(newFlags)
    }
}

/// A value copy of one node's details, for the Inspector and finding cards.
public struct NodeSnapshot: Sendable, Hashable, Identifiable {
    public var index: NodeIndex
    public var name: String
    public var path: String
    public var allocatedBytes: UInt64
    public var logicalBytes: UInt64
    public var possiblySharedBytes: UInt64
    public var modified: Date?
    public var flags: NodeFlags

    public var id: String { path }

    public var isDirectory: Bool { flags.contains(.directory) }

    /// Whether removing this item could free less than its allocated size
    /// because some of its blocks may be shared with clones.
    public var reclaimableIsUpperBound: Bool { possiblySharedBytes > 0 }

    public init(
        index: NodeIndex,
        name: String,
        path: String,
        allocatedBytes: UInt64,
        logicalBytes: UInt64,
        possiblySharedBytes: UInt64,
        modified: Date?,
        flags: NodeFlags
    ) {
        self.index = index
        self.name = name
        self.path = path
        self.allocatedBytes = allocatedBytes
        self.logicalBytes = logicalBytes
        self.possiblySharedBytes = possiblySharedBytes
        self.modified = modified
        self.flags = flags
    }
}
