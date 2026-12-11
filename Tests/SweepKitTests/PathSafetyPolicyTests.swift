import Testing
@testable import SweepKit

@Suite("Path safety denylist")
struct PathSafetyPolicyTests {
    let policy = PathSafetyPolicy(home: "/Users/test")

    @Test("System locations are refused", arguments: [
        "/System/Library/CoreServices", "/Library/Caches/x", "/usr/local/bin/tool", "/bin/ls",
        "/private/var/vm/swapfile0", "/Applications/Xcode.app", "/", "/Volumes/Backup/file",
    ])
    func systemRefused(path: String) {
        #expect(policy.verdict(for: path) != .allowed)
    }

    @Test("Case variations are refused too (APFS is case-insensitive)", arguments: [
        "/SYSTEM/Library", "/library/Caches/x", "/USERS/test", "/users/TEST/documents",
    ])
    func caseInsensitive(path: String) {
        #expect(policy.verdict(for: path) != .allowed)
    }

    @Test("User folder roots are refused, their contents are not", arguments: [
        "/Users/test", "/Users/test/", "/Users/test/Documents", "/Users/test/Library", "/Users/test/Downloads",
        "/Users/test/.Trash", "/Users",
    ])
    func userRootsRefused(path: String) {
        #expect(policy.verdict(for: path) != .allowed)
    }

    @Test("Items inside Home are allowed through the denylist", arguments: [
        "/Users/test/Library/Developer/Xcode/DerivedData/Proj-abc",
        "/Users/test/Downloads/installer.dmg",
        "/Users/test/.npm/_cacache",
    ])
    func insideHomeAllowed(path: String) {
        #expect(policy.verdict(for: path) == .allowed)
    }

    @Test("Relative paths and traversal are refused", arguments: [
        "Library/Caches", "/Users/test/Library/../../../System", "/Users/test/./Documents",
    ])
    func traversalRefused(path: String) {
        #expect(policy.verdict(for: path) != .allowed)
    }

    @Test("Other users' homes are refused")
    func otherUsers() {
        #expect(policy.verdict(for: "/Users/someone-else/Downloads/file") == .refused(.outsideHome))
        #expect(policy.verdict(for: "/Users/testing/file") == .refused(.outsideHome))
    }
}
