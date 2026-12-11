import Foundation

/// Identifies a directory within one scan. The root is always `0`.
public typealias DirectoryID = UInt64

public enum ItemKind: UInt8, Sendable, Hashable {
    case file
    case directory
    case symlink
    case other
}

public struct ItemFlags: OptionSet, Sendable, Hashable {
    public let rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }

    /// The file has more than one hard link.
    public static let hardLink = ItemFlags(rawValue: 1 << 0)
    /// Another path to the same file was already counted; this one adds no bytes to totals.
    public static let hardLinkDuplicate = ItemFlags(rawValue: 1 << 1)
    /// The file may share blocks with an APFS clone; reclaimable size is "up to".
    public static let possibleClone = ItemFlags(rawValue: 1 << 2)
    /// The directory could not be read (usually missing Full Disk Access).
    public static let locked = ItemFlags(rawValue: 1 << 3)
    /// A mount point for another volume. Exhale does not cross into it.
    public static let otherVolume = ItemFlags(rawValue: 1 << 4)
    /// The file system returned an error for this entry's metadata.
    public static let metadataError = ItemFlags(rawValue: 1 << 5)
    /// The directory was only partly read (an error occurred mid-listing).
    public static let partial = ItemFlags(rawValue: 1 << 6)
}

/// One entry read from a directory. Sizes are never estimated: if the file
/// system did not return a size, it is recorded as zero and the item is flagged.
public struct ScannedItem: Sendable, Hashable {
    public var name: String
    public var kind: ItemKind
    /// Bytes allocated on disk (ATTR_FILE_ALLOCSIZE / ATTR_DIR_ALLOCSIZE).
    public var allocatedBytes: UInt64
    /// Logical length (ATTR_FILE_TOTALSIZE / ATTR_DIR_DATALENGTH).
    public var logicalBytes: UInt64
    /// Bytes not shared with any clone, when the file system reports it.
    public var privateBytes: UInt64?
    /// Modification time, seconds since 1970.
    public var modifiedSeconds: Int64?
    public var flags: ItemFlags
    /// Set for directories that will be listed later in the same scan.
    public var directoryID: DirectoryID?

    public init(
        name: String,
        kind: ItemKind,
        allocatedBytes: UInt64,
        logicalBytes: UInt64,
        privateBytes: UInt64? = nil,
        modifiedSeconds: Int64? = nil,
        flags: ItemFlags = [],
        directoryID: DirectoryID? = nil
    ) {
        self.name = name
        self.kind = kind
        self.allocatedBytes = allocatedBytes
        self.logicalBytes = logicalBytes
        self.privateBytes = privateBytes
        self.modifiedSeconds = modifiedSeconds
        self.flags = flags
        self.directoryID = directoryID
    }

    /// Bytes this item contributes to totals. Duplicate hard links contribute nothing.
    public var countedAllocatedBytes: UInt64 {
        flags.contains(.hardLinkDuplicate) ? 0 : allocatedBytes
    }

    public var countedLogicalBytes: UInt64 {
        flags.contains(.hardLinkDuplicate) ? 0 : logicalBytes
    }
}

/// The complete contents of one directory.
public struct DirectoryListing: Sendable {
    public var id: DirectoryID
    public var path: String
    public var items: [ScannedItem]
    /// Problems reading this directory or its entries. Never silently dropped.
    public var issues: [ScanIssue]

    public init(id: DirectoryID, path: String, items: [ScannedItem], issues: [ScanIssue] = []) {
        self.id = id
        self.path = path
        self.items = items
        self.issues = issues
    }
}

public struct ScanIssue: Error, Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        /// macOS denied access; usually fixed by granting Full Disk Access.
        case permissionDenied
        /// The directory sits on another volume and was not entered.
        case otherVolume
        /// Any other read failure.
        case readFailed
    }

    public var path: String
    public var kind: Kind
    /// The underlying POSIX error number, when there is one.
    public var errorCode: Int32?

    public init(path: String, kind: Kind, errorCode: Int32? = nil) {
        self.path = path
        self.kind = kind
        self.errorCode = errorCode
    }

    public var message: String {
        switch kind {
        case .permissionDenied:
            "macOS didn't let Exhale read this folder."
        case .otherVolume:
            "This folder is on another volume, so it isn't included."
        case .readFailed:
            if let errorCode, let text = String(validatingCString: strerror(errorCode)) {
                "Exhale couldn't read this folder: \(text)."
            } else {
                "Exhale couldn't read this folder."
            }
        }
    }
}

public enum ScanEvent: Sendable {
    /// The scan has opened its root directory.
    case started(root: DirectoryID, path: String, capabilities: ScanCapabilities)
    /// A directory finished reading. Parents are always delivered before their children.
    case listing(DirectoryListing)
    /// A directory that was discovered but could not be opened.
    case unreadable(DirectoryID, ScanIssue)
    /// The scan ended, either completely or because it was cancelled.
    case finished(ScanStatistics)
}

/// What the file system under the scan root supports.
public struct ScanCapabilities: Sendable, Hashable {
    /// Whether clone and private-size attributes (FSOPT_ATTR_CMN_EXTENDED) were accepted.
    public var extendedAttributes: Bool
}

public struct ScanStatistics: Sendable, Hashable {
    public var files: Int = 0
    public var directories: Int = 0
    public var symlinks: Int = 0
    public var otherItems: Int = 0
    public var unreadableDirectories: Int = 0
    public var issues: Int = 0
    public var elapsed: Duration = .zero
    public var wasCancelled = false

    public init() {}

    public var totalItems: Int { files + directories + symlinks + otherItems }

    mutating func add(_ other: ScanStatistics) {
        files += other.files
        directories += other.directories
        symlinks += other.symlinks
        otherItems += other.otherItems
        unreadableDirectories += other.unreadableDirectories
        issues += other.issues
    }
}

public enum ScanError: Error, Sendable, Equatable {
    /// The root could not be opened at all.
    case rootUnreadable(path: String, errorCode: Int32)
    /// The root is not a directory.
    case rootNotDirectory(path: String)
}
