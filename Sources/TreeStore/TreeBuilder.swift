import ExhaleCore
import Foundation
import ScanKit

/// Builds a `ScanTree` incrementally from ScanKit's event stream.
///
/// Totals are aggregated as each directory arrives, so the tree is always
/// consistent with what has been read so far and can be summarised mid-scan.
public struct TreeBuilder: Sendable {
    public private(set) var tree: ScanTree
    public private(set) var counters = Counters()
    public private(set) var capabilities: ScanCapabilities?
    public private(set) var statistics: ScanStatistics?
    /// Folders that could not be read, in arrival order (capped for display).
    public private(set) var lockedPaths: [String] = []
    public static let lockedPathLimit = 200

    private var directories: [DirectoryID: NodeIndex] = [0: ScanTree.root]

    public struct Counters: Sendable, Hashable {
        public var files = 0
        public var directories = 0
        public var symlinks = 0
        public var lockedDirectories = 0
        public var issues = 0
    }

    public init(rootPath: String) {
        tree = ScanTree(rootPath: rootPath)
    }

    public var isFinished: Bool { statistics != nil }

    public mutating func ingest(_ event: ScanEvent) {
        switch event {
        case .started(_, let path, let capabilities):
            if tree.count == 1, tree.rootPath != path {
                tree = ScanTree(rootPath: path)
            }
            self.capabilities = capabilities
        case .listing(let listing):
            ingest(listing)
        case .unreadable(let id, let issue):
            counters.issues += 1
            if issue.kind == .permissionDenied || issue.kind == .readFailed {
                counters.lockedDirectories += 1
                if lockedPaths.count < Self.lockedPathLimit { lockedPaths.append(issue.path) }
            }
            if let node = directories.removeValue(forKey: id) {
                tree.insertFlags(issue.kind == .otherVolume ? .otherVolume : .locked, at: node)
            }
        case .finished(let statistics):
            self.statistics = statistics
        }
    }

    private mutating func ingest(_ listing: DirectoryListing) {
        guard let directory = directories.removeValue(forKey: listing.id) else {
            // A listing for an unknown directory would mean an ordering bug in
            // the scanner. Count it rather than guess where it belongs.
            counters.issues += 1
            return
        }
        counters.directories += 1
        counters.issues += listing.issues.count
        var flags: NodeFlags = [.listed]
        if listing.issues.contains(where: { $0.path == listing.path }) { flags.insert(.partial) }
        tree.insertFlags(flags, at: directory)

        var allocatedSum: UInt64 = 0
        var logicalSum: UInt64 = 0

        for item in listing.items {
            let nodeFlags = Self.nodeFlags(for: item)
            let counted = item.countedAllocatedBytes
            let shared = item.flags.contains(.possibleClone) && !item.flags.contains(.hardLinkDuplicate) ? counted : 0
            let node = tree.append(
                name: item.name,
                parent: directory,
                allocated: counted,
                logical: item.countedLogicalBytes,
                modified: item.modifiedSeconds ?? .min,
                flags: nodeFlags
            )
            // Clone bytes are propagated per node (clones are rare) so the
            // file itself also carries its possibly-shared figure.
            if shared > 0 { tree.addToAncestry(of: node, allocated: 0, logical: 0, possiblyShared: shared) }
            allocatedSum &+= counted
            logicalSum &+= item.countedLogicalBytes

            switch item.kind {
            case .file: counters.files += 1
            case .symlink: counters.symlinks += 1
            case .directory, .other: break
            }
            if let id = item.directoryID { directories[id] = node }
        }
        tree.addToAncestry(of: directory, allocated: allocatedSum, logical: logicalSum, possiblyShared: 0)
    }

    static func nodeFlags(for item: ScannedItem) -> NodeFlags {
        var flags: NodeFlags = []
        switch item.kind {
        case .directory: flags.insert(.directory)
        case .symlink: flags.insert(.symlink)
        case .file, .other: break
        }
        if item.flags.contains(.hardLink) { flags.insert(.hardLink) }
        if item.flags.contains(.hardLinkDuplicate) { flags.insert(.hardLinkDuplicate) }
        if item.flags.contains(.possibleClone) { flags.insert(.possibleClone) }
        if item.flags.contains(.otherVolume) { flags.insert(.otherVolume) }
        if item.flags.contains(.metadataError) { flags.insert(.metadataError) }
        return flags
    }

    // MARK: - Summaries

    public func summary(topLimit: Int = 8) -> TreeSummary {
        let top = tree.largestChildren(of: ScanTree.root, limit: topLimit).map { tree.snapshot(of: $0) }
        return TreeSummary(
            rootPath: tree.rootPath,
            totalAllocatedBytes: tree.allocated[0],
            totalLogicalBytes: tree.logical[0],
            possiblySharedBytes: tree.possiblyShared[0],
            counters: counters,
            lockedPaths: lockedPaths,
            largest: top,
            capabilities: capabilities,
            statistics: statistics
        )
    }
}

/// A small, Sendable digest of the tree for the UI to render mid-scan.
public struct TreeSummary: Sendable, Hashable {
    public var rootPath: String
    public var totalAllocatedBytes: UInt64
    public var totalLogicalBytes: UInt64
    public var possiblySharedBytes: UInt64
    public var counters: TreeBuilder.Counters
    public var lockedPaths: [String]
    /// The root's largest children, largest first.
    public var largest: [NodeSnapshot]
    public var capabilities: ScanCapabilities?
    public var statistics: ScanStatistics?

    public var isPartial: Bool { counters.lockedDirectories > 0 }
}
