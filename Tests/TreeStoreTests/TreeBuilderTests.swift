import Testing
@testable import ScanKit
@testable import TreeStore

private func file(_ name: String, _ bytes: UInt64, flags: ItemFlags = []) -> ScannedItem {
    ScannedItem(name: name, kind: .file, allocatedBytes: bytes, logicalBytes: bytes / 2, flags: flags)
}

private func folder(_ name: String, id: DirectoryID, own: UInt64 = 0) -> ScannedItem {
    ScannedItem(name: name, kind: .directory, allocatedBytes: own, logicalBytes: 0, directoryID: id)
}

@Suite("TreeBuilder")
struct TreeBuilderTests {
    private func sampleBuilder() -> TreeBuilder {
        var builder = TreeBuilder(rootPath: "/Users/test")
        builder.ingest(.started(root: 0, path: "/Users/test", capabilities: .init(extendedAttributes: true)))
        builder.ingest(.listing(DirectoryListing(id: 0, path: "/Users/test", items: [
            file("notes.txt", 4_096),
            folder("Library", id: 1),
            folder("Downloads", id: 2),
        ])))
        builder.ingest(.listing(DirectoryListing(id: 1, path: "/Users/test/Library", items: [
            file("big.cache", 1_000_000),
            folder("Caches", id: 3),
        ])))
        builder.ingest(.listing(DirectoryListing(id: 2, path: "/Users/test/Downloads", items: [
            file("installer.dmg", 500_000),
            file("same-inode.dmg", 500_000, flags: [.hardLink, .hardLinkDuplicate]),
        ])))
        builder.ingest(.listing(DirectoryListing(id: 3, path: "/Users/test/Library/Caches", items: [
            file("cloned.db", 200_000, flags: [.possibleClone]),
        ])))
        return builder
    }

    @Test("Directory totals aggregate everything below them")
    func aggregation() throws {
        let builder = sampleBuilder()
        let tree = builder.tree
        #expect(tree.allocated[0] == 4_096 + 1_000_000 + 500_000 + 200_000)
        #expect(tree.logical[0] == (4_096 + 1_000_000 + 500_000 + 200_000) / 2)
        let library = try #require(tree.children(of: 0).first { tree.name(of: $0) == "Library" })
        #expect(tree.allocated[Int(library)] == 1_200_000)
    }

    @Test("Duplicate hard links add nothing to totals")
    func hardLinkDuplicates() {
        let tree = sampleBuilder().tree
        let downloads = tree.children(of: 0).first { tree.name(of: $0) == "Downloads" }
        #expect(downloads.map { tree.allocated[Int($0)] } == 500_000)
    }

    @Test("Possibly-shared clone bytes are tracked separately")
    func cloneBytes() {
        let summary = sampleBuilder().summary()
        #expect(summary.possiblySharedBytes == 200_000)
        let library = summary.largest.first { $0.name == "Library" }
        #expect(library?.reclaimableIsUpperBound == true)
        #expect(summary.largest.first { $0.name == "Downloads" }?.reclaimableIsUpperBound == false)
    }

    @Test("Largest children are sorted, and paths rebuild from parent links")
    func summaryOrdering() {
        let summary = sampleBuilder().summary(topLimit: 2)
        #expect(summary.largest.map(\.name) == ["Library", "Downloads"])
        #expect(summary.largest.first?.path == "/Users/test/Library")
        #expect(summary.counters.files == 5)
        #expect(summary.counters.directories == 4)
    }

    @Test("Unreadable folders are flagged and listed")
    func lockedFolders() {
        var builder = TreeBuilder(rootPath: "/r")
        builder.ingest(.listing(DirectoryListing(id: 0, path: "/r", items: [folder("Mail", id: 9)])))
        builder.ingest(.unreadable(9, ScanIssue(path: "/r/Mail", kind: .permissionDenied, errorCode: 1)))
        let summary = builder.summary()
        #expect(summary.isPartial)
        #expect(summary.lockedPaths == ["/r/Mail"])
        let mail = builder.tree.children(of: 0)[0]
        #expect(builder.tree.flags[Int(mail)].contains(.locked))
    }

    @Test("A listing for an unknown directory is counted as an issue, not guessed")
    func unknownDirectory() {
        var builder = TreeBuilder(rootPath: "/r")
        builder.ingest(.listing(DirectoryListing(id: 42, path: "/r/x", items: [file("a", 10)])))
        #expect(builder.counters.issues == 1)
        #expect(builder.tree.count == 1)
        #expect(builder.tree.allocated[0] == 0)
    }

    @Test("The finished event records statistics")
    func finished() {
        var builder = TreeBuilder(rootPath: "/r")
        #expect(!builder.isFinished)
        var stats = ScanStatistics()
        stats.files = 3
        builder.ingest(.finished(stats))
        #expect(builder.isFinished)
        #expect(builder.summary().statistics?.files == 3)
    }
}
