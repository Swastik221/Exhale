import ExhaleCore
import Foundation
import Testing
@testable import RulesKit

@Suite("Rule format")
struct RuleTests {
    /// The example rule from the feature report, verbatim.
    static let r01 = """
    {
      "id": "R01",
      "title": "Xcode DerivedData",
      "tier": "safe",
      "match": { "path": "~/Library/Developer/Xcode/DerivedData", "scope": "children" },
      "guards": { "appNotRunning": ["com.apple.dt.Xcode"], "modifiedOlderThanSeconds": 60 },
      "action": { "kind": "delete" },
      "explain": {
        "what": "Build products and indexes created by Xcode.",
        "ifRemoved": "Xcode rebuilds them; the next build is slower."
      },
      "minOS": "14.0"
    }
    """

    @Test("Decodes the report's example rule")
    func decodesExample() throws {
        let rule = try JSONDecoder().decode(Rule.self, from: Data(Self.r01.utf8))
        #expect(rule.id == "R01")
        #expect(rule.tier == .safe)
        #expect(rule.match.scope == .children)
        #expect(rule.guards?.appNotRunning == ["com.apple.dt.Xcode"])
        #expect(rule.guards?.modifiedOlderThanSeconds == 60)
        #expect(rule.action.kind == .delete)
        try rule.validate()
    }

    @Test("Expands only a leading tilde")
    func tildeExpansion() throws {
        let rule = try JSONDecoder().decode(Rule.self, from: Data(Self.r01.utf8))
        #expect(rule.match.expandedPath(home: "/Users/a") == "/Users/a/Library/Developer/Xcode/DerivedData")
        let literal = Rule.Match(path: "/tmp/~x", scope: .item)
        #expect(literal.expandedPath(home: "/Users/a") == "/tmp/~x")
    }

    @Test("Rejects a rule without a written reason")
    func requiresExplanation() throws {
        var rule = try JSONDecoder().decode(Rule.self, from: Data(Self.r01.utf8))
        rule.explain.ifRemoved = "  "
        #expect(throws: Rule.ValidationError.missingExplanation(id: "R01")) { try rule.validate() }
    }

    @Test("A review-tier rule can never delete directly")
    func reviewCannotDelete() throws {
        var rule = try JSONDecoder().decode(Rule.self, from: Data(Self.r01.utf8))
        rule.tier = .review
        #expect(throws: Rule.ValidationError.self) { try rule.validate() }
        rule.action.kind = .trash
        try rule.validate()
    }

    @Test("An explain-only rule can never act")
    func explainOnlyNeverActs() throws {
        var rule = try JSONDecoder().decode(Rule.self, from: Data(Self.r01.utf8))
        rule.tier = .explainOnly
        for kind in [Rule.Action.Kind.delete, .trash, .command] {
            rule.action.kind = kind
            #expect(throws: Rule.ValidationError.self) { try rule.validate() }
        }
        rule.action.kind = .none
        try rule.validate()
    }

    @Test("Unknown tiers fail to decode rather than defaulting")
    func unknownTier() {
        let json = Self.r01.replacingOccurrences(of: "\"tier\": \"safe\"", with: "\"tier\": \"probably-fine\"")
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Rule.self, from: Data(json.utf8)) }
    }
}
