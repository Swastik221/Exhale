// exhale-bench — measures ScanKit + TreeStore throughput on a real folder.
//
// Usage: exhale-bench <folder> [--concurrency N] [--runs N]
//
// Read-only. Prints item counts, totals and timing so results can be
// compared with `du` and recorded honestly. It does not decide whether a
// performance target is met; that needs the documented benchmark protocol
// (1 million files, warm cache, M1 MacBook Air).
import ExhaleCore
import Foundation
import ScanKit
import TreeStore

@main
struct ExhaleBench {
    static func main() async {
        var arguments = Array(CommandLine.arguments.dropFirst())
        var concurrency = ProcessInfo.processInfo.activeProcessorCount
        var runs = 1
        if let i = arguments.firstIndex(of: "--concurrency"), i + 1 < arguments.count, let n = Int(arguments[i + 1]) {
            concurrency = n
            arguments.removeSubrange(i...(i + 1))
        }
        if let i = arguments.firstIndex(of: "--runs"), i + 1 < arguments.count, let n = Int(arguments[i + 1]) {
            runs = max(1, n)
            arguments.removeSubrange(i...(i + 1))
        }
        guard let path = arguments.first else {
            print("usage: exhale-bench <folder> [--concurrency N] [--runs N]")
            exit(64)
        }

        let root = URL(fileURLWithPath: path)
        print("Scanning \(root.path) with \(concurrency) workers, \(runs) run(s)")
        for run in 1...runs {
            var builder = TreeBuilder(rootPath: root.path)
            let clock = ContinuousClock()
            let start = clock.now
            var firstListing: Duration?
            do {
                for try await event in FileScanner().scan(ScanOptions(root: root, maxConcurrency: concurrency)) {
                    if firstListing == nil, case .listing = event { firstListing = clock.now - start }
                    builder.ingest(event)
                }
            } catch {
                print("Scan failed: \(error)")
                exit(1)
            }
            let elapsed = clock.now - start
            let summary = builder.summary()
            let items = summary.counters.files + summary.counters.directories + summary.counters.symlinks
            let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
            print("""
            Run \(run): \(String(format: "%.2f", seconds)) s · \(items) items \
            (\(summary.counters.files) files, \(summary.counters.directories) folders, \(summary.counters.symlinks) symlinks) · \
            \(Int(Double(items) / max(seconds, 0.001))) items/s
              allocated \(summary.totalAllocatedBytes) B (\(summary.totalAllocatedBytes.formattedBytes)) · \
            logical \(summary.totalLogicalBytes) B · possibly shared \(summary.possiblySharedBytes) B
              unreadable folders \(summary.counters.lockedDirectories) · issues \(summary.counters.issues) · \
            tree nodes \(builder.tree.count) · first listing after \(firstListing.map { "\($0)" } ?? "n/a") · \
            clone attributes \(summary.capabilities?.extendedAttributes == true ? "supported" : "not supported")
            """)
        }
    }
}
