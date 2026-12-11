/// Sidebar destinations. Unfinished destinations say so plainly instead of
/// pretending to work.
public enum Destination: String, CaseIterable, Identifiable, Hashable, Sendable {
    case overview
    case map
    case developer
    case sweep
    case history
    case settings

    public var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .map: "Map"
        case .developer: "Developer"
        case .sweep: "Sweep"
        case .history: "History"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .overview: "rectangle.grid.1x2"
        case .map: "square.grid.3x3.square"
        case .developer: "hammer"
        case .sweep: "wind"
        case .history: "clock.arrow.circlepath"
        case .settings: "gearshape"
        }
    }

    /// Whether this destination works in the current build.
    var isImplemented: Bool { self == .overview }

    /// What the destination will do, for its placeholder screen.
    var plannedSummary: String {
        switch self {
        case .overview: ""
        case .map:
            "A nested, drillable treemap of the scan, with breadcrumbs, keyboard navigation, and the striped, dotted and solid tier patterns."
        case .developer:
            "Detects Xcode, Docker, Homebrew, npm, pnpm and pip, and shows each tool's footprint with the rule that explains it."
        case .sweep:
            "A review queue and review sheet that say exactly what will be deleted directly, what moves to the Trash, and the exact total."
        case .history:
            "One row per sweep, with the space freed measured from the disk and a per-item list. Stored only on this Mac."
        case .settings:
            "Excluded folders, rule toggles by category, Full Disk Access status and Trash policy."
        }
    }

    /// Feature IDs from the feature report, so the placeholder links to the spec.
    var featureIDs: [String] {
        switch self {
        case .overview: ["OV-1", "OV-2", "OV-3"]
        case .map: ["MP-1", "MP-2", "MP-3", "MP-4", "IN-1", "SF-1", "SF-2"]
        case .developer: ["Design report: Developer view"]
        case .sweep: ["SW-1", "SW-2", "SW-3", "SW-4", "SW-5", "RS-1", "RS-2"]
        case .history: ["HI-1"]
        case .settings: ["ST-1"]
        }
    }

    static let storage: [Destination] = [.overview, .map, .developer]
    static let cleanup: [Destination] = [.sweep, .history]
}
