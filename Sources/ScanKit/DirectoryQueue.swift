import os

/// A directory waiting to be read.
struct DirectoryWork: Sendable {
    var id: DirectoryID
    var path: String
}

/// A work queue shared by a fixed number of scanner workers.
///
/// The queue knows the scan is complete when nothing is pending and no
/// worker is processing a directory (a busy worker might still discover
/// more). Idle workers suspend instead of spinning.
final class DirectoryQueue: Sendable {
    private struct State: Sendable {
        var pending: [DirectoryWork] = []
        var inFlight = 0
        var waiters: [CheckedContinuation<DirectoryWork?, Never>] = []
        var closed = false
    }

    private let state: OSAllocatedUnfairLock<State>

    init(initial: DirectoryWork) {
        state = OSAllocatedUnfairLock(initialState: State(pending: [initial]))
    }

    /// Returns the next directory, or `nil` once the scan is complete or cancelled.
    /// Every non-nil result must be balanced by one call to `complete(adding:)`.
    func next() async -> DirectoryWork? {
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<DirectoryWork?, Never>) in
                enum Action { case resume(DirectoryWork?), wait, finish([CheckedContinuation<DirectoryWork?, Never>]) }
                let action: Action = state.withLock { state in
                    if state.closed { return .resume(nil) }
                    if let work = state.pending.popLast() {
                        state.inFlight += 1
                        return .resume(work)
                    }
                    if state.inFlight == 0 {
                        state.closed = true
                        let waiters = state.waiters
                        state.waiters.removeAll()
                        return .finish(waiters)
                    }
                    state.waiters.append(continuation)
                    return .wait
                }
                switch action {
                case .resume(let work):
                    continuation.resume(returning: work)
                case .wait:
                    break
                case .finish(let waiters):
                    continuation.resume(returning: nil)
                    for waiter in waiters { waiter.resume(returning: nil) }
                }
            }
        } onCancel: {
            close()
        }
    }

    /// Marks one directory as done and enqueues the subdirectories it contained.
    func complete(adding children: [DirectoryWork]) {
        typealias Handoff = (CheckedContinuation<DirectoryWork?, Never>, DirectoryWork?)
        let handoffs: [Handoff] = state.withLock { state in
            var handoffs: [Handoff] = []
            state.inFlight -= 1
            guard !state.closed else { return handoffs }
            for child in children {
                if !state.waiters.isEmpty {
                    let waiter = state.waiters.removeLast()
                    state.inFlight += 1
                    handoffs.append((waiter, child))
                } else {
                    state.pending.append(child)
                }
            }
            if state.pending.isEmpty && state.inFlight == 0 {
                state.closed = true
                for waiter in state.waiters { handoffs.append((waiter, nil)) }
                state.waiters.removeAll()
            }
            return handoffs
        }
        for (waiter, work) in handoffs { waiter.resume(returning: work) }
    }

    /// Stops handing out work and wakes every idle worker.
    func close() {
        let waiters: [CheckedContinuation<DirectoryWork?, Never>] = state.withLock { state in
            state.closed = true
            state.pending.removeAll()
            let waiters = state.waiters
            state.waiters.removeAll()
            return waiters
        }
        for waiter in waiters { waiter.resume(returning: nil) }
    }
}

/// Remembers (device, inode) pairs of multiply-linked files so each is counted once.
final class HardLinkRegistry: Sendable {
    private let seen = OSAllocatedUnfairLock(initialState: Set<UInt64>())

    /// Returns `true` the first time a file ID is seen. All files share one
    /// device because the scanner never crosses volumes.
    func claim(fileID: UInt64) -> Bool {
        seen.withLock { $0.insert(fileID).inserted }
    }
}
