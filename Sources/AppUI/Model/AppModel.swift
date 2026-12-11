import ExhaleCore
import Foundation
import Observation
import ScanKit
import TreeStore

/// Top-level UI state for one window.
@MainActor
@Observable
public final class AppModel {
    public var destination: Destination = .overview
    public var isInspectorPresented = true
    public var selection: NodeSnapshot?
    public let scan = ScanSession()
    public private(set) var capacity: VolumeCapacity?
    public private(set) var capacityError: String?

    /// Whether the first-launch welcome has been completed.
    public private(set) var hasCompletedWelcome: Bool {
        didSet { defaults.set(hasCompletedWelcome, forKey: Self.welcomeKey) }
    }

    /// ON-1: the first scan covers the user's Home folder.
    public let homeFolder = FileManager.default.homeDirectoryForCurrentUser
    /// What gets scanned: Home, unless a development override names another
    /// folder (`-ExhaleScanRoot <path>` on the command line).
    public let scanRoot: URL

    private let defaults: UserDefaults
    static let welcomeKey = "hasCompletedWelcome"
    static let scanRootOverrideKey = "ExhaleScanRoot"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hasCompletedWelcome = defaults.bool(forKey: Self.welcomeKey)
        if let override = defaults.string(forKey: Self.scanRootOverrideKey), !override.isEmpty {
            scanRoot = URL(fileURLWithPath: (override as NSString).expandingTildeInPath, isDirectory: true)
        } else {
            scanRoot = homeFolder
        }
    }

    var scansHome: Bool { scanRoot.standardizedFileURL == homeFolder.standardizedFileURL }

    /// "your Home folder", or the overridden folder's name.
    var scopeName: String { scansHome ? "your Home folder" : "“\(scanRoot.lastPathComponent)”" }

    /// "Home", or the overridden folder's name, for compact labels.
    var scopeShortName: String { scansHome ? "Home" : scanRoot.lastPathComponent }

    /// "Start scan" on the welcome screen. No permission is requested first.
    public func completeWelcomeAndScan() {
        hasCompletedWelcome = true
        destination = .overview
        startScan()
    }

    public func startScan() {
        selection = nil
        scan.start(root: scanRoot)
        refreshCapacity()
    }

    public func stopScan() {
        scan.stop()
        refreshCapacity()
    }

    public func refreshCapacity() {
        do {
            capacity = try VolumeCapacity.read(for: scanRoot)
            capacityError = nil
        } catch {
            capacityError = "Exhale couldn't read this volume's capacity."
        }
    }

    public func select(_ node: NodeSnapshot) {
        selection = node
        isInspectorPresented = true
    }

    /// Clears the welcome flag so the first-launch flow can be reviewed again.
    public func resetWelcome() {
        scan.stop()
        hasCompletedWelcome = false
    }
}
