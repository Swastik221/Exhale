import Darwin
import Foundation

/// Detects Full Disk Access (ON-2) by attempting a read-only open of a
/// TCC-protected folder. Never prompts and never modifies anything.
public enum FullDiskAccess {
    public enum Status: Sendable, Equatable {
        case granted
        case notGranted
        /// The probe folder doesn't exist, so access can't be determined this way.
        case unknown
    }

    /// Folders protected by Full Disk Access on macOS 14 and later.
    static let probePaths = ["Library/Safari", "Library/Mail", "Library/Messages"]

    public static func status(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Status {
        for relative in probePaths {
            let path = home.appendingPathComponent(relative).path
            let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            if fd >= 0 {
                close(fd)
                return .granted
            }
            switch errno {
            case EPERM, EACCES: return .notGranted
            default: continue // ENOENT etc.: try the next probe
            }
        }
        return .unknown
    }

    /// Opens System Settings ▸ Privacy & Security ▸ Full Disk Access.
    public static let settingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
    )
}
