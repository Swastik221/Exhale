import ExhaleCore
import Foundation
import Testing

@Suite("Safety tiers")
struct SafetyTierTests {
    @Test("Each tier has its own pattern, so safety never relies on colour")
    func distinctPatterns() {
        #expect(SafetyTier.safe.pattern == .stripes)
        #expect(SafetyTier.review.pattern == .dots)
        #expect(SafetyTier.explainOnly.pattern == .solid)
        #expect(Set(SafetyTier.allCases.map(\.pattern)).count == SafetyTier.allCases.count)
    }

    @Test("Queue defaults follow the rules library")
    func queueDefaults() {
        #expect(SafetyTier.safe.selectedByDefault)
        #expect(!SafetyTier.review.selectedByDefault)
        #expect(!SafetyTier.explainOnly.canBeQueued)
    }

    @Test("Rule-file raw values")
    func rawValues() {
        #expect(SafetyTier(rawValue: "safe") == .safe)
        #expect(SafetyTier(rawValue: "review") == .review)
        #expect(SafetyTier(rawValue: "explain") == .explainOnly)
    }
}

@Suite("Category palette")
struct CategoryPaletteTests {
    @Test("Hues match the feature report")
    func hexValues() {
        let expected: [StorageCategory: UInt32] = [
            .apps: 0x4A5F8F, .developer: 0x127A72, .media: 0xB23A52, .documents: 0x8A6D12,
            .caches: 0x5B47B8, .system: 0x5F6470, .other: 0x7A5A40, .trash: 0x3D3F46,
        ]
        for category in StorageCategory.allCases {
            #expect(category.hex == expected[category])
        }
    }

    @Test("Every hue holds white labels at 4.5:1 or better")
    func whiteLabelContrast() {
        func luminance(_ hex: UInt32) -> Double {
            func channel(_ value: UInt32) -> Double {
                let c = Double(value) / 255
                return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel((hex >> 16) & 0xFF) + 0.7152 * channel((hex >> 8) & 0xFF) + 0.0722 * channel(hex & 0xFF)
        }
        for category in StorageCategory.allCases {
            let ratio = 1.05 / (luminance(category.hex) + 0.05)
            #expect(ratio >= 4.5, "\(category) contrast \(ratio)")
        }
    }
}

@Suite("Byte formatting")
struct ByteFormatTests {
    @Test("Uses Finder's base-10 units")
    func base10() {
        #expect(ByteFormat.string(UInt64(1_000_000)) == "1 MB")
        #expect(ByteFormat.string(UInt64(55_300_000_000)) == "55.3 GB")
    }

    @Test("Upper bounds say 'up to'")
    func upTo() {
        #expect(ByteFormat.string(2_000_000, measurement: .reclaimable(upTo: true)) == "up to 2 MB")
        #expect(ByteFormat.string(2_000_000, measurement: .reclaimable(upTo: false)) == "2 MB")
    }
}

