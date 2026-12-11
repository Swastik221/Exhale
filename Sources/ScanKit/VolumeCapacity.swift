import Foundation

/// Capacity figures for the volume containing a URL (OV-1), read from
/// Foundation's volume resource keys. These are real measurements, never estimates.
public struct VolumeCapacity: Sendable, Hashable {
    public var volumeName: String
    public var totalBytes: Int64
    /// Space available right now (`volumeAvailableCapacityKey`).
    public var availableBytes: Int64
    /// Space available including purgeable space macOS can free on demand
    /// (`volumeAvailableCapacityForImportantUsageKey`). Finder's Get Info shows this figure.
    public var availableIncludingPurgeableBytes: Int64

    public init(volumeName: String, totalBytes: Int64, availableBytes: Int64, availableIncludingPurgeableBytes: Int64) {
        self.volumeName = volumeName
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        self.availableIncludingPurgeableBytes = availableIncludingPurgeableBytes
    }

    public var usedBytes: Int64 { max(0, totalBytes - availableBytes) }

    /// Purgeable space: the difference between the two availability figures.
    public var purgeableBytes: Int64 { max(0, availableIncludingPurgeableBytes - availableBytes) }

    public enum ReadError: Error, Sendable {
        case unavailable
    }

    public static func read(for url: URL) throws -> VolumeCapacity {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ]
        let values = try url.resourceValues(forKeys: keys)
        guard let total = values.volumeTotalCapacity, let available = values.volumeAvailableCapacity else {
            throw ReadError.unavailable
        }
        let important = values.volumeAvailableCapacityForImportantUsage ?? Int64(available)
        return VolumeCapacity(
            volumeName: values.volumeName ?? "Startup disk",
            totalBytes: Int64(total),
            availableBytes: Int64(available),
            availableIncludingPurgeableBytes: max(Int64(available), important)
        )
    }
}
