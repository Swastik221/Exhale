import Darwin
import Foundation
import Testing
@testable import ScanKit

/// Collects every event of one scan.
private func scanAll(_ url: URL, concurrency: Int = 4) async throws -> [ScanEvent] {
    var events: [ScanEvent] = []
    for try await event in FileScanner().scan(ScanOptions(root: url, maxConcurrency: concurrency)) {
        events.append(event)
    }
    return events
}

private extension Array where Element == ScanEvent {
    var listings: [DirectoryListing] {
        compactMap { if case .listing(let listing) = $0 { listing } else { nil } }
    }
    var unreadable: [ScanIssue] {
        compactMap { if case .unreadable(_, let issue) = $0 { issue } else { nil } }
    }
    var statistics: ScanStatistics? {
        compactMap { if case .finished(let stats) = $0 { stats } else { nil } }.last
    }
    var capabilities: ScanCapabilities? {
        compactMap { if case .started(_, _, let caps) = $0 { caps } else { nil } }.first
    }
    var allItems: [ScannedItem] { listings.flatMap(\.items) }
    func item(named name: String) -> ScannedItem? { allItems.first { $0.name == name } }
    var countedAllocated: UInt64 { allItems.reduce(0) { $0 + $1.countedAllocatedBytes } }
}

@Suite("FileScanner")
struct FileScannerTests {
    @Test("Totals equal an independent lstat walk")
    func totalsMatchReference() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.file("a.bin", bytes: 10_000)
        try fixture.file("nested/deeper/b.bin", bytes: 123_457)
        try fixture.file("nested/c.bin", bytes: 1)
        try fixture.file("empty.txt", bytes: 0)
        for i in 0..<50 { try fixture.file("many/f\(i).dat", bytes: 4_000 + i) }

        let events = try await scanAll(fixture.root)
        #expect(events.countedAllocated == fixture.referenceAllocatedBytes())
        #expect(events.statistics?.files == 54)
        #expect(events.statistics?.directories == 4) // root, nested, nested/deeper, many
        #expect(events.unreadable.isEmpty)
    }

    @Test("Allocated and logical sizes are kept separate")
    func allocatedVersusLogical() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.file("one-byte", bytes: 1)

        let item = try #require(try await scanAll(fixture.root).item(named: "one-byte"))
        #expect(item.logicalBytes == 1)
        #expect(item.allocatedBytes >= 4096) // at least one APFS block
        #expect(item.allocatedBytes != item.logicalBytes)
    }

    @Test("Symlinks are recorded but never followed")
    func symlinksNotFollowed() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.file("big.bin", bytes: 2_000_000, in: fixture.outside)
        try fixture.symlink("link-to-outside", to: fixture.outside.path)
        try fixture.symlink("link-to-file", to: fixture.outside.appendingPathComponent("big.bin").path)
        try fixture.symlink("loop", to: ".")
        try fixture.file("real.bin", bytes: 5_000)

        let events = try await scanAll(fixture.root)
        #expect(events.allItems.contains { $0.name == "big.bin" } == false)
        let link = try #require(events.item(named: "link-to-outside"))
        #expect(link.kind == .symlink)
        #expect(link.directoryID == nil)
        #expect(events.item(named: "loop")?.kind == .symlink)
        #expect(events.countedAllocated < 2_000_000)
        #expect(events.countedAllocated == fixture.referenceAllocatedBytes())
        #expect(events.statistics?.symlinks == 3)
    }

    @Test("A symlinked scan root is resolved once, then nothing below is followed")
    func symlinkedRoot() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.file("x.bin", bytes: 8_000)
        let alias = fixture.outside.appendingPathComponent("alias")
        try FileManager.default.createDirectory(at: fixture.outside, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: fixture.root)

        let events = try await scanAll(alias)
        #expect(events.item(named: "x.bin") != nil)
    }

    @Test("Hard links are counted once")
    func hardLinksCountedOnce() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let original = try fixture.file("original.bin", bytes: 50_000)
        try fixture.hardLink("second-name.bin", to: original)
        try fixture.directory("elsewhere")
        try fixture.hardLink("elsewhere/third-name.bin", to: original)

        let events = try await scanAll(fixture.root)
        let names = ["original.bin", "second-name.bin", "third-name.bin"]
        let links = names.compactMap { events.item(named: $0) }
        #expect(links.count == 3)
        #expect(links.allSatisfy { $0.flags.contains(.hardLink) })
        #expect(links.filter { !$0.flags.contains(.hardLinkDuplicate) }.count == 1)
        #expect(events.countedAllocated == fixture.referenceAllocatedBytes())
    }

    @Test("Unreadable folders are reported, not silently skipped")
    func lockedFolderReported() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.file("visible.bin", bytes: 4_000)
        try fixture.file("private/secret.bin", bytes: 40_000)
        try fixture.lock(fixture.root.appendingPathComponent("private"))
        // Running as root would bypass permissions and make this test meaningless.
        try #require(geteuid() != 0)

        let events = try await scanAll(fixture.root)
        let issue = try #require(events.unreadable.first)
        #expect(issue.kind == .permissionDenied)
        #expect(issue.path.hasSuffix("/private"))
        #expect(events.statistics?.unreadableDirectories == 1)
        #expect(events.item(named: "secret.bin") == nil)
        #expect(events.item(named: "visible.bin") != nil)
    }

    @Test("Unusual names: Unicode, spaces and newlines")
    func unusualNames() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let names = ["Café résumé.txt", "line\nbreak.txt", "emoji 🍃.bin", "日本語"]
        for name in names { try fixture.file(name, bytes: 100) }

        let scanned = Set(try await scanAll(fixture.root).allItems.map(\.name))
        for name in names {
            // APFS preserves normalization, so the names round-trip exactly.
            #expect(scanned.contains(name))
        }
    }

    @Test("APFS clones are flagged so reclaimable size is shown as 'up to'")
    func clonesFlagged() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let source = try fixture.file("source.bin", bytes: 300_000)
        try #require(fixture.clone("clone.bin", of: source), "Volume does not support clonefile(2)")

        let events = try await scanAll(fixture.root)
        #expect(events.capabilities?.extendedAttributes == true)
        let original = try #require(events.item(named: "source.bin"))
        let clone = try #require(events.item(named: "clone.bin"))
        #expect(original.flags.contains(.possibleClone))
        #expect(clone.flags.contains(.possibleClone))
        // Neither file owns its blocks privately: removing one frees (almost) nothing.
        #expect((clone.privateBytes ?? .max) < clone.allocatedBytes)
    }

    @Test("Parents are always delivered before their children")
    func parentsBeforeChildren() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        for a in 0..<6 { for b in 0..<6 { try fixture.file("d\(a)/e\(b)/f.bin", bytes: 10) } }

        var known: Set<DirectoryID> = [0]
        for listing in try await scanAll(fixture.root, concurrency: 8).listings {
            #expect(known.contains(listing.id))
            for item in listing.items { if let id = item.directoryID { known.insert(id) } }
        }
    }

    @Test("A missing root throws instead of reporting an empty scan")
    func missingRootThrows() async throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("no-such-\(UUID().uuidString)")
        await #expect(throws: ScanError.self) { _ = try await scanAll(missing) }
    }

    @Test("A file as root throws rootNotDirectory")
    func fileRootThrows() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let file = try fixture.file("plain.txt", bytes: 10)
        await #expect(throws: ScanError.rootNotDirectory(path: FileScanner.resolvedRootPath(file))) {
            _ = try await scanAll(file)
        }
    }

    @Test("Cancelling the consumer ends the scan promptly")
    func cancellation() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        for a in 0..<40 { for b in 0..<25 { try fixture.directory("d\(a)/e\(b)") } }

        let clock = ContinuousClock()
        let root = fixture.root
        let task = Task {
            var seen = 0
            for try await event in FileScanner().scan(ScanOptions(root: root, maxConcurrency: 2)) {
                if case .listing = event { seen += 1 }
            }
            return seen
        }
        try await Task.sleep(for: .milliseconds(2))
        let cancelledAt = clock.now
        task.cancel()
        _ = try? await task.value
        #expect(clock.now - cancelledAt < .milliseconds(250))
    }

    @Test("Mount points inside the scan root are not entered", .enabled(if: Fixture.canAttachDiskImages))
    func doesNotCrossVolumes() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.file("local.bin", bytes: 4_000)
        let mountPoint = try fixture.directory("mnt")
        let image = fixture.outside.appendingPathComponent("vol.dmg")
        try FileManager.default.createDirectory(at: fixture.outside, withIntermediateDirectories: true)
        try Fixture.run("/usr/bin/hdiutil", ["create", "-size", "4m", "-fs", "APFS", "-volname", "ExhaleTest", image.path, "-quiet"])
        try Fixture.run("/usr/bin/hdiutil", ["attach", image.path, "-mountpoint", mountPoint.path, "-nobrowse", "-quiet"])
        defer { try? Fixture.run("/usr/bin/hdiutil", ["detach", mountPoint.path, "-force", "-quiet"]) }
        try fixture.file("mnt/on-other-volume.bin", bytes: 100_000)

        let events = try await scanAll(fixture.root)
        #expect(events.item(named: "on-other-volume.bin") == nil)
        let mount = try #require(events.item(named: "mnt"))
        #expect(mount.flags.contains(.otherVolume))
        #expect(mount.directoryID == nil)
    }
}

@Suite("DirectoryQueue")
struct DirectoryQueueTests {
    @Test("Finishes when no work is pending or in flight")
    func finishes() async {
        let queue = DirectoryQueue(initial: DirectoryWork(id: 0, path: "/r"))
        let first = await queue.next()
        #expect(first?.id == 0)
        queue.complete(adding: [DirectoryWork(id: 1, path: "/r/a")])
        let second = await queue.next()
        #expect(second?.id == 1)
        queue.complete(adding: [])
        #expect(await queue.next() == nil)
    }

    @Test("Closing wakes idle workers")
    func closeWakesWaiters() async {
        let queue = DirectoryQueue(initial: DirectoryWork(id: 0, path: "/r"))
        _ = await queue.next() // in flight, so the next caller must wait
        async let waiting = queue.next()
        try? await Task.sleep(for: .milliseconds(20))
        queue.close()
        #expect(await waiting == nil)
    }
}

extension Fixture {
    static let canAttachDiskImages = FileManager.default.isExecutableFile(atPath: "/usr/bin/hdiutil")

    struct CommandFailed: Error { let status: Int32 }

    static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CommandFailed(status: process.terminationStatus) }
    }
}
