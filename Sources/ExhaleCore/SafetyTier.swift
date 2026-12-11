/// The three safety tiers from the feature report's rules library.
///
/// Every tier has a fixed visual pattern so that safety is never
/// communicated through colour alone:
///   • safe        — 45° stripes
///   • review      — dots
///   • explainOnly — solid fill
public enum SafetyTier: String, Sendable, Codable, CaseIterable, Hashable {
    /// Regenerates on its own. Deleted directly, or by the owning tool's command.
    case safe
    /// The user's own files. Moved to the Trash, never deleted directly.
    case review
    /// Managed by macOS or another app. Never touched; Exhale points to the right tool.
    case explainOnly = "explain"

    public var pattern: TierPattern {
        switch self {
        case .safe: .stripes
        case .review: .dots
        case .explainOnly: .solid
        }
    }

    /// Sentence-case label shown in the UI.
    public var title: String {
        switch self {
        case .safe: "Safe to sweep"
        case .review: "Review first"
        case .explainOnly: "Explain only"
        }
    }

    /// One line describing what Exhale does with items in this tier.
    public var handling: String {
        switch self {
        case .safe: "Regenerates on its own. Deleted directly."
        case .review: "Your files. Moved to the Trash, so you can put them back."
        case .explainOnly: "Never touched. Exhale points you to the right tool."
        }
    }

    /// Whether rule-matched items in this tier start selected in the review queue (SW-1).
    public var selectedByDefault: Bool { self == .safe }

    /// Whether items in this tier can ever enter the review queue.
    public var canBeQueued: Bool { self != .explainOnly }
}

/// The pattern drawn over a treemap cell or swatch for a tier.
public enum TierPattern: Sendable, Hashable {
    case stripes
    case dots
    case solid
}
