import CScanShim
import Darwin
import Foundation

public struct ScanOptions: Sendable {
    /// The folder to scan. Symlinks in the root path itself are resolved once;
    /// nothing below the root is ever followed.
    public var root: URL
    /// Number of directories read in parallel.
    public var maxConcurrency: Int
    /// Size of each worker's getattrlistbulk buffer.
    public var bufferSize: Int

    public init(
        root: URL,
        maxConcurrency: Int = ProcessInfo.processInfo.activeProcessorCount,
        bufferSize: Int = 256 * 1024
    ) {
        self.root = root
        self.maxConcurrency = max(1, maxConcurrency)
        self.bufferSize = max(16 * 1024, bufferSize)
    }
}

/// Parallel, read-only directory scanner (SC-1, SC-2).
///
/// Streams one `.listing` event per directory as soon as it has been read,
/// parents before children. Cancelling the consuming task stops the workers
/// after their current batch.
public struct FileScanner: Sendable {
    public init() {}

    public func scan(_ options: ScanOptions) -> AsyncThrowingStream<ScanEvent, any Error> {
        AsyncThrowingStream(bufferingPolicy: .unbounded) { continuation in
            let task = Task.detached(priority: .userInitiated) {
                do {
                    try await Self.run(options, continuation: continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func run(
        _ options: ScanOptions,
        continuation: AsyncThrowingStream<ScanEvent, any Error>.Continuation
    ) async throws {
        let clock = ContinuousClock()
        let start = clock.now
        let rootPath = resolvedRootPath(options.root)

        // Open the root once to confirm it is a readable directory and learn its device.
        let rootFD: Int32
        switch DirectoryReader.openDirectory(rootPath) {
        case .success(let fd): rootFD = fd
        case .failure(let issue):
            if issue.errorCode == ENOTDIR { throw ScanError.rootNotDirectory(path: rootPath) }
            throw ScanError.rootUnreadable(path: rootPath, errorCode: issue.errorCode ?? EIO)
        }
        var rootInfo = stat()
        let statResult = fstat(rootFD, &rootInfo)
        let statError = errno
        let extended = probeExtendedAttributes(fd: rootFD)
        close(rootFD)
        guard statResult == 0 else {
            throw ScanError.rootUnreadable(path: rootPath, errorCode: statError)
        }

        let capabilities = ScanCapabilities(extendedAttributes: extended)
        continuation.yield(.started(root: 0, path: rootPath, capabilities: capabilities))

        let queue = DirectoryQueue(initial: DirectoryWork(id: 0, path: rootPath))
        let hardLinks = HardLinkRegistry()
        let rootDevice = rootInfo.st_dev
        let bufferSize = options.bufferSize

        var statistics = ScanStatistics()
        await withTaskGroup(of: ScanStatistics.self) { group in
            for worker in 0..<options.maxConcurrency {
                group.addTask {
                    let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: bufferSize, alignment: 16)
                    defer { buffer.deallocate() }
                    var reader = DirectoryReader(
                        rootDevice: rootDevice,
                        extendedAttributes: extended,
                        hardLinks: hardLinks,
                        buffer: buffer,
                        ids: DirectoryIDAllocator(worker: worker)
                    )
                    var local = ScanStatistics()
                    while let work = await queue.next() {
                        if Task.isCancelled {
                            queue.complete(adding: [])
                            break
                        }
                        switch reader.read(work) {
                        case .listing(let listing, let subdirectories, let stats):
                            local.add(stats)
                            // Yield before enqueueing children so consumers
                            // always see a parent before its subdirectories.
                            continuation.yield(.listing(listing))
                            queue.complete(adding: Task.isCancelled ? [] : subdirectories)
                        case .unreadable(let issue):
                            local.unreadableDirectories += 1
                            local.issues += 1
                            continuation.yield(.unreadable(work.id, issue))
                            queue.complete(adding: [])
                        }
                    }
                    return local
                }
            }
            for await workerStats in group {
                statistics.add(workerStats)
            }
        }

        statistics.wasCancelled = Task.isCancelled
        statistics.elapsed = clock.now - start
        continuation.yield(.finished(statistics))
    }

    /// Resolves symlinks in the user-chosen root path (e.g. /tmp → /private/tmp)
    /// so that `O_NOFOLLOW_ANY` can be applied to everything below it.
    static func resolvedRootPath(_ url: URL) -> String {
        let path = url.standardizedFileURL.path
        guard let resolved = realpath(path, nil) else { return path }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// Checks once whether the volume accepts the extended (clone) attributes.
    private static func probeExtendedAttributes(fd: Int32) -> Bool {
        let probe = UnsafeMutableRawBufferPointer.allocate(byteCount: 16 * 1024, alignment: 16)
        defer { probe.deallocate() }
        guard let base = probe.baseAddress else { return false }
        // Read into a throwaway buffer from a separate descriptor position:
        // duplicate so the main reader still starts at the beginning.
        let dupFD = openat(fd, ".", O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard dupFD >= 0 else { return false }
        defer { close(dupFD) }
        let result = exhale_read_entries(dupFD, base, probe.count, true)
        return !(result < 0 && errno == EINVAL)
    }
}
