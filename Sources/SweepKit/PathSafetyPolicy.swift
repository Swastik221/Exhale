import Foundation

/// The hard-coded path denylist from the feature report's safety tests.
///
/// It is checked before any removal, independently of the rules. A rule can
/// never override it.
///
/// Milestone 1 status: SweepKit contains this policy only. There is no
/// removal code anywhere in Exhale yet; SweepKit is the only module that
/// will ever be allowed to add it.
public struct PathSafetyPolicy: Sendable {
    public enum Verdict: Sendable, Equatable {
        case allowed
        case refused(Reason)
    }

    public enum Reason: Sendable, Equatable {
        case notAbsolute
        case containsTraversal
        /// The path is, or is inside, a protected system location.
        case protectedSystemPath(String)
        /// The path is a user folder root itself (Home, Documents, Desktop…).
        case userFolderRoot(String)
        /// The path is outside the user's home folder.
        case outsideHome
    }

    /// System locations nothing may be removed from.
    public static let protectedPrefixes = [
        "/System", "/Library", "/usr", "/bin", "/sbin", "/private", "/etc", "/var",
        "/Applications", "/Volumes", "/cores", "/opt",
    ]

    /// Folders in Home that may hold removable items but are never removable themselves.
    public static let userFolderNames = [
        "Desktop", "Documents", "Downloads", "Library", "Movies", "Music", "Pictures",
        "Public", "Applications", "Developer", ".Trash",
    ]

    public let home: String

    public init(home: String = NSHomeDirectory()) {
        self.home = Self.normalized(home)
    }

    public func verdict(for rawPath: String) -> Verdict {
        guard rawPath.hasPrefix("/") else { return .refused(.notAbsolute) }
        let components = rawPath.split(separator: "/", omittingEmptySubsequences: true)
        if components.contains(where: { $0 == ".." || $0 == "." }) { return .refused(.containsTraversal) }
        // APFS volumes are case-insensitive by default, so compare case-insensitively:
        // "/SYSTEM/x" must be refused exactly like "/System/x".
        let path = Self.normalized(rawPath).lowercased()
        let home = self.home.lowercased()

        if path == "/" { return .refused(.protectedSystemPath("/")) }
        if path == home { return .refused(.userFolderRoot(self.home)) }
        for name in Self.userFolderNames {
            if path == home + "/" + name.lowercased() {
                return .refused(.userFolderRoot(self.home + "/" + name))
            }
        }
        // Inside Home is checked before the system list because Home itself
        // may live under a protected prefix on unusual setups.
        if Self.isSameOrDescendant(path, of: home) { return .allowed }
        for prefix in Self.protectedPrefixes where Self.isSameOrDescendant(path, of: prefix.lowercased()) {
            return .refused(.protectedSystemPath(prefix))
        }
        if path == "/users" { return .refused(.userFolderRoot("/Users")) }
        return .refused(.outsideHome)
    }

    static func normalized(_ path: String) -> String {
        var result = path
        while result.count > 1 && result.hasSuffix("/") { result.removeLast() }
        return result
    }

    static func isSameOrDescendant(_ path: String, of ancestor: String) -> Bool {
        path == ancestor || path.hasPrefix(ancestor.hasSuffix("/") ? ancestor : ancestor + "/")
    }
}
