import CScanShim
import Darwin

/// Reads one directory with getattrlistbulk(2). Strictly read-only.
///
/// Safety properties:
///   • Directories are opened with `O_NOFOLLOW_ANY`, so a symlink anywhere
///     in the path (including one swapped in mid-scan) is refused, never followed.
///   • Symlinks are recorded as leaf items with their own size.
///   • Mount points and directories on another device are not entered.
///   • Every failure becomes a `ScanIssue`; nothing is silently skipped.
struct DirectoryReader {
    enum Outcome {
        case listing(DirectoryListing, subdirectories: [DirectoryWork], statistics: ScanStatistics)
        case unreadable(ScanIssue)
    }

    let rootDevice: dev_t
    let extendedAttributes: Bool
    let hardLinks: HardLinkRegistry
    let buffer: UnsafeMutableRawBufferPointer
    var ids: DirectoryIDAllocator

    static func openDirectory(_ path: String) -> Result<Int32, ScanIssue> {
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        if fd >= 0 { return .success(fd) }
        let code = errno
        let kind: ScanIssue.Kind = (code == EACCES || code == EPERM) ? .permissionDenied : .readFailed
        return .failure(ScanIssue(path: path, kind: kind, errorCode: code))
    }

    mutating func read(_ work: DirectoryWork) -> Outcome {
        let fd: Int32
        switch Self.openDirectory(work.path) {
        case .success(let opened): fd = opened
        case .failure(let issue): return .unreadable(issue)
        }
        defer { close(fd) }

        var info = stat()
        guard fstat(fd, &info) == 0 else {
            return .unreadable(ScanIssue(path: work.path, kind: .readFailed, errorCode: errno))
        }
        guard info.st_dev == rootDevice else {
            return .unreadable(ScanIssue(path: work.path, kind: .otherVolume))
        }

        var items: [ScannedItem] = []
        var subdirectories: [DirectoryWork] = []
        var issues: [ScanIssue] = []
        var stats = ScanStatistics()
        stats.directories = 1

        guard let base = buffer.baseAddress else {
            return .unreadable(ScanIssue(path: work.path, kind: .readFailed))
        }
        let end = UnsafeRawPointer(base + buffer.count)

        while !Task.isCancelled {
            let count = exhale_read_entries(fd, base, buffer.count, extendedAttributes)
            if count < 0 {
                let code = errno
                if code == EINTR { continue }
                let kind: ScanIssue.Kind = (code == EACCES || code == EPERM) ? .permissionDenied : .readFailed
                issues.append(ScanIssue(path: work.path, kind: kind, errorCode: code))
                break
            }
            if count == 0 { break }

            var cursor: UnsafeRawPointer? = UnsafeRawPointer(base)
            for _ in 0..<count {
                guard let current = cursor else { break }
                var entry = ExhaleEntry()
                cursor = exhale_parse_entry(current, end, &entry)
                guard cursor != nil else {
                    issues.append(ScanIssue(path: work.path, kind: .readFailed, errorCode: EBADMSG))
                    break
                }
                if let item = makeItem(from: entry, in: work, subdirectories: &subdirectories, issues: &issues) {
                    switch item.kind {
                    case .file: stats.files += 1
                    case .directory: break // counted when the directory itself is read
                    case .symlink: stats.symlinks += 1
                    case .other: stats.otherItems += 1
                    }
                    items.append(item)
                }
            }
            if cursor == nil { break }
        }

        stats.issues = issues.count
        let listing = DirectoryListing(id: work.id, path: work.path, items: items, issues: issues)
        return .listing(listing, subdirectories: subdirectories, statistics: stats)
    }

    private mutating func makeItem(
        from entry: ExhaleEntry,
        in parent: DirectoryWork,
        subdirectories: inout [DirectoryWork],
        issues: inout [ScanIssue]
    ) -> ScannedItem? {
        guard entry.present & UInt32(EXHALE_HAS_NAME) != 0, let cName = entry.name else {
            issues.append(ScanIssue(path: parent.path, kind: .readFailed, errorCode: EBADMSG))
            return nil
        }
        let name = String(cString: cName)
        let path = Self.join(parent.path, name)

        var flags: ItemFlags = []
        if entry.present & UInt32(EXHALE_HAS_ERROR) != 0, entry.error != 0 {
            flags.insert(.metadataError)
            issues.append(ScanIssue(path: path, kind: .readFailed, errorCode: entry.error))
        }

        let kind: ItemKind
        switch Int(entry.kind) {
        case Int(EXHALE_KIND_FILE.rawValue): kind = .file
        case Int(EXHALE_KIND_DIRECTORY.rawValue): kind = .directory
        case Int(EXHALE_KIND_SYMLINK.rawValue): kind = .symlink
        default: kind = .other
        }

        var item = ScannedItem(
            name: name,
            kind: kind,
            allocatedBytes: entry.allocatedSize,
            logicalBytes: entry.logicalSize,
            modifiedSeconds: entry.present & UInt32(EXHALE_HAS_MODTIME) != 0 ? entry.modifiedSeconds : nil,
            flags: flags
        )

        switch kind {
        case .directory:
            let isMountPoint = entry.present & UInt32(EXHALE_HAS_MOUNTSTATUS) != 0
                && entry.mountStatus & UInt32(EXHALE_DIR_MNTSTATUS_MNTPOINT) != 0
            if isMountPoint {
                item.flags.insert(.otherVolume)
                issues.append(ScanIssue(path: path, kind: .otherVolume))
            } else if !item.flags.contains(.metadataError) {
                let id = ids.next()
                item.directoryID = id
                subdirectories.append(DirectoryWork(id: id, path: path))
            }
        case .file:
            if entry.present & UInt32(EXHALE_HAS_LINKCOUNT) != 0, entry.linkCount > 1 {
                item.flags.insert(.hardLink)
                if entry.present & UInt32(EXHALE_HAS_FILEID) != 0, !hardLinks.claim(fileID: entry.fileID) {
                    item.flags.insert(.hardLinkDuplicate)
                }
            }
            if entry.present & UInt32(EXHALE_HAS_EXTFLAGS) != 0,
               entry.extendedFlags & UInt64(EXHALE_EF_MAY_SHARE_BLOCKS) != 0 {
                item.flags.insert(.possibleClone)
            }
            if entry.present & UInt32(EXHALE_HAS_PRIVATESIZE) != 0 {
                item.privateBytes = entry.privateSize
            }
        case .symlink, .other:
            break // Never followed. Recorded with its own size only.
        }
        return item
    }

    static func join(_ parent: String, _ name: String) -> String {
        parent.hasSuffix("/") ? parent + name : parent + "/" + name
    }
}

/// Hands out unique directory IDs without locking: each worker owns a
/// disjoint range, encoded in the high 16 bits.
struct DirectoryIDAllocator {
    private var counter: UInt64 = 0
    private let prefix: UInt64

    init(worker: Int) {
        prefix = UInt64(worker + 1) << 48
    }

    mutating func next() -> DirectoryID {
        counter += 1
        return prefix | counter
    }
}
