import Foundation

/// How a byte figure was obtained. Design principle 2: "Show the proof next to the claim."
public enum Measurement: Sendable, Hashable {
    /// Allocated on disk, read from the file system during a scan.
    case allocated
    /// Logical (apparent) length of the data.
    case logical
    /// Space that removal could free. When blocks may be shared with APFS
    /// clones, the real gain can be smaller, so it is shown as "up to".
    case reclaimable(upTo: Bool)
    /// Volume available space after minus before a sweep.
    case measuredFromVolume
}

/// Formats byte counts the way Finder does: base-10 units via
/// `ByteCountFormatter` with the `.file` style.
public enum ByteFormat {
    public static func string(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .file)
    }

    public static func string(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// Adds the "up to" qualifier when the figure is an upper bound.
    public static func string(_ bytes: UInt64, measurement: Measurement) -> String {
        let base = string(bytes)
        if case .reclaimable(upTo: true) = measurement {
            return "up to \(base)"
        }
        return base
    }
}

extension BinaryInteger {
    /// Finder-style formatted byte count.
    public var formattedBytes: String { ByteFormat.string(UInt64(clamping: self)) }
}
