import Darwin
import Foundation

/// A temporary folder tree for scanner tests, removed on `cleanUp()`.
/// Only ever touches paths inside its own temporary directory.
final class Fixture {
    let root: URL
    private var lockedDirectories: [URL] = []

    init(_ name: String = #function) throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("ExhaleTests-\(UUID().uuidString)", isDirectory: true)
        root = base.appendingPathComponent("root", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    /// The fixture's parent folder, used for symlink targets outside the scan root.
    var outside: URL { root.deletingLastPathComponent().appendingPathComponent("outside", isDirectory: true) }

    @discardableResult
    func file(_ relative: String, bytes: Int, in base: URL? = nil) throws -> URL {
        let url = (base ?? root).appendingPathComponent(relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Random bytes so APFS transparent compression can't shrink the allocation.
        var data = Data(count: bytes)
        data.withUnsafeMutableBytes { buffer in
            if let base = buffer.baseAddress { arc4random_buf(base, bytes) }
        }
        try data.write(to: url)
        return url
    }

    @discardableResult
    func directory(_ relative: String) throws -> URL {
        let url = root.appendingPathComponent(relative, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func symlink(_ relative: String, to destination: String) throws {
        let url = root.appendingPathComponent(relative)
        try FileManager.default.createSymbolicLink(atPath: url.path, withDestinationPath: destination)
    }

    func hardLink(_ relative: String, to existing: URL) throws {
        try FileManager.default.linkItem(at: existing, to: root.appendingPathComponent(relative))
    }

    /// Creates an APFS clone. Returns false if the volume doesn't support clones.
    func clone(_ relative: String, of source: URL) -> Bool {
        clonefile(source.path, root.appendingPathComponent(relative).path, 0) == 0
    }

    /// Makes a directory unreadable. Permissions are restored in `cleanUp()`.
    func lock(_ url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        lockedDirectories.append(url)
    }

    func cleanUp() {
        for url in lockedDirectories {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        try? FileManager.default.removeItem(at: root.deletingLastPathComponent())
    }

    /// Reference total: allocated bytes of everything below `root` from lstat(2),
    /// counting each (device, inode) once and never following symlinks.
    /// Unreadable directories contribute only their own entry.
    func referenceAllocatedBytes() -> UInt64 {
        var seen = Set<UInt64>()
        var total: UInt64 = 0
        func walk(_ path: String) {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: path) else { return }
            for name in names {
                let child = path + "/" + name
                var info = stat()
                guard lstat(child, &info) == 0 else { continue }
                let isDirectory = (info.st_mode & S_IFMT) == S_IFDIR
                if !isDirectory, info.st_nlink > 1, !seen.insert(UInt64(info.st_ino)).inserted { continue }
                total += UInt64(info.st_blocks) * 512
                if isDirectory { walk(child) }
            }
        }
        walk(realRootPath)
        return total
    }

    var realRootPath: String {
        guard let resolved = realpath(root.path, nil) else { return root.path }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
