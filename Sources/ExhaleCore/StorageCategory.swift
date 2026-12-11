/// Data categories used to colour storage in the Map and Overview.
///
/// Hues come from the feature report and stay identical in light and dark
/// mode, so a block keeps its colour; only window chrome changes.
/// They are for data only — never for decorative or marketing surfaces.
public enum StorageCategory: String, Sendable, Codable, CaseIterable, Hashable {
    case apps
    case developer
    case media
    case documents
    case caches
    case system
    case other
    case trash

    /// sRGB hex value, `0xRRGGBB`.
    public var hex: UInt32 {
        switch self {
        case .apps: 0x4A5F8F
        case .developer: 0x127A72
        case .media: 0xB23A52
        case .documents: 0x8A6D12
        case .caches: 0x5B47B8
        case .system: 0x5F6470
        case .other: 0x7A5A40
        case .trash: 0x3D3F46
        }
    }

    public var title: String {
        switch self {
        case .apps: "Apps"
        case .developer: "Developer"
        case .media: "Media"
        case .documents: "Documents"
        case .caches: "Caches"
        case .system: "System"
        case .other: "Other"
        case .trash: "Trash"
        }
    }
}
