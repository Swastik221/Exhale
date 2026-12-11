import ExhaleCore
import Foundation

/// A cleanup rule. Rules are data, not code (SW-5): they ship as a signed
/// JSON file in the app bundle. This type mirrors the rule format in the
/// feature report.
///
/// Milestone 1 status: the model and decoding only. Signature verification,
/// the bundled 20-rule library, and matching against a scan tree are not
/// implemented yet, so nothing in the app classifies items today.
public struct Rule: Sendable, Codable, Hashable, Identifiable {
    public var id: String
    public var title: String
    public var tier: SafetyTier
    public var match: Match
    public var guards: Guards?
    public var action: Action
    public var explain: Explanation
    public var minOS: String?

    public struct Match: Sendable, Codable, Hashable {
        public enum Scope: String, Sendable, Codable, Hashable {
            /// The folder's contents are the candidates, not the folder itself.
            case children
            /// The item at `path` itself.
            case item
        }

        /// A path that may begin with `~` for the user's home folder.
        public var path: String
        public var scope: Scope

        /// Expands a leading `~` against `home`. Nothing else is interpreted.
        public func expandedPath(home: String) -> String {
            if path == "~" { return home }
            if path.hasPrefix("~/") { return home + path.dropFirst(1) }
            return path
        }
    }

    public struct Guards: Sendable, Codable, Hashable {
        /// Bundle identifiers that must not be running when the rule acts (SW-4).
        public var appNotRunning: [String]?
        /// Skip if anything inside changed more recently than this (SW-4).
        public var modifiedOlderThanSeconds: Int?
    }

    public struct Action: Sendable, Codable, Hashable {
        public enum Kind: String, Sendable, Codable, Hashable {
            /// Delete directly (safe tier only).
            case delete
            /// Move to the Trash (review tier).
            case trash
            /// Run the owning tool's own cleanup command.
            case command
            /// Never act; explain and point to the right tool.
            case none
        }

        public var kind: Kind
    }

    public struct Explanation: Sendable, Codable, Hashable {
        /// "What it is."
        public var what: String
        /// "If you remove it."
        public var ifRemoved: String
    }

    public enum ValidationError: Error, Sendable, Equatable {
        case missingExplanation(id: String)
        case actionNotAllowedForTier(id: String, tier: SafetyTier, action: Action.Kind)
    }

    /// Enforces the product principles that a rule's data must satisfy:
    /// every rule has a written reason, and its action must fit its tier.
    public func validate() throws {
        if explain.what.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || explain.ifRemoved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw ValidationError.missingExplanation(id: id)
        }
        let allowed: Set<Action.Kind> = switch tier {
        case .safe: [.delete, .command]
        case .review: [.trash]
        case .explainOnly: [.none]
        }
        if !allowed.contains(action.kind) {
            throw ValidationError.actionNotAllowedForTier(id: id, tier: tier, action: action.kind)
        }
    }
}
