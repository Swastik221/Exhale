import ExhaleCore
import Foundation
import Observation
import ScanKit
import TreeStore

/// Runs one scan at a time and publishes throttled summaries to the UI.
///
/// The tree is built off the main actor by a single consumer task that owns
/// the `TreeBuilder`; only small `TreeSummary` values cross to the main actor.
@MainActor
@Observable
public final class ScanSession {
    public enum Phase: Equatable {
        case idle
        case scanning
        case finished
        case stopped
        case failed(String)
    }

    public private(set) var phase: Phase = .idle
    public private(set) var summary: TreeSummary?
    public private(set) var root: URL?
    /// The completed tree, kept for the Map and Inspector in later milestones.
    public private(set) var tree: ScanTree?

    private var consumer: Task<Void, Never>?
    private var generation = 0

    /// How often the UI receives a fresh summary while scanning.
    nonisolated static let publishInterval: Duration = .milliseconds(150)

    public init() {}

    public var isScanning: Bool { phase == .scanning }

    public func start(root: URL) {
        stop()
        generation += 1
        let generation = generation
        self.root = root
        summary = nil
        tree = nil
        phase = .scanning

        consumer = Task.detached(priority: .userInitiated) { [weak self] in
            var builder = TreeBuilder(rootPath: root.path)
            let clock = ContinuousClock()
            var lastPublish = clock.now
            do {
                for try await event in FileScanner().scan(ScanOptions(root: root)) {
                    builder.ingest(event)
                    if clock.now - lastPublish >= Self.publishInterval {
                        lastPublish = clock.now
                        let summary = builder.summary()
                        await self?.publish(summary, generation: generation)
                    }
                }
                let summary = builder.summary()
                let tree = builder.tree
                let completed = builder.statistics.map { !$0.wasCancelled } ?? false
                await self?.finish(summary: summary, tree: tree, completed: completed && !Task.isCancelled, generation: generation)
            } catch {
                await self?.fail(Self.describe(error), generation: generation)
            }
        }
    }

    public func stop() {
        guard let consumer else { return }
        consumer.cancel()
        self.consumer = nil
        if phase == .scanning { phase = .stopped }
    }

    private func publish(_ summary: TreeSummary, generation: Int) {
        guard generation == self.generation, phase == .scanning else { return }
        self.summary = summary
    }

    private func finish(summary: TreeSummary, tree: ScanTree, completed: Bool, generation: Int) {
        guard generation == self.generation else { return }
        self.summary = summary
        self.tree = tree
        consumer = nil
        phase = completed ? .finished : .stopped
    }

    private func fail(_ message: String, generation: Int) {
        guard generation == self.generation else { return }
        consumer = nil
        phase = .failed(message)
    }

    nonisolated static func describe(_ error: any Error) -> String {
        switch error as? ScanError {
        case .rootUnreadable(let path, let code):
            let reason = String(cString: strerror(code))
            return "Exhale couldn't open \(path): \(reason)."
        case .rootNotDirectory(let path):
            return "\(path) isn't a folder."
        case nil:
            return error.localizedDescription
        }
    }
}
