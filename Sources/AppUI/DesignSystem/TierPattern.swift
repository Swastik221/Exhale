import ExhaleCore
import SwiftUI

/// Fills a shape with a base colour and the tier's pattern (MP-4).
///
/// Safe: 45° stripes, white at 32%, 7 pt pitch. Review: dots, white at 42%,
/// 7 pt grid. Explain only: solid. The patterns differ in geometry, not hue,
/// so they stay distinguishable in greyscale. With Increase Contrast the
/// pattern opacity rises so it still reads against dark hues.
public struct TierPatternFill: View {
    public var pattern: TierPattern
    public var base: Color
    public var cornerRadius: CGFloat
    /// Artwork such as the brand mark keeps fixed opacities.
    public var adaptsToContrast = true

    @Environment(\.colorSchemeContrast) private var contrast

    public init(_ pattern: TierPattern, base: Color, cornerRadius: CGFloat = ExhaleRadius.treemapCell) {
        self.pattern = pattern
        self.base = base
        self.cornerRadius = cornerRadius
    }

    public init(tier: SafetyTier, base: Color, cornerRadius: CGFloat = ExhaleRadius.treemapCell) {
        self.init(tier.pattern, base: base, cornerRadius: cornerRadius)
    }

    static let pitch: CGFloat = 7

    public var body: some View {
        let increased = adaptsToContrast && contrast == .increased
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.fill(Path(rect), with: .color(base))
            switch pattern {
            case .stripes:
                // 7 pt measured perpendicular to the stripes.
                let step = Self.pitch * 2.squareRoot()
                var stripes = Path()
                var x = -size.height
                while x < size.width + size.height {
                    stripes.move(to: CGPoint(x: x, y: size.height))
                    stripes.addLine(to: CGPoint(x: x + size.height, y: 0))
                    x += step
                }
                context.stroke(stripes, with: .color(.white.opacity(increased ? 0.6 : 0.32)), lineWidth: 3)
            case .dots:
                var dots = Path()
                let radius: CGFloat = increased ? 1.9 : 1.5
                var y = Self.pitch / 2
                while y < size.height {
                    var x = Self.pitch / 2
                    while x < size.width {
                        dots.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                        x += Self.pitch
                    }
                    y += Self.pitch
                }
                context.fill(dots, with: .color(.white.opacity(increased ? 0.7 : 0.42)))
            case .solid:
                break
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Explains the three patterns in place, so users learn them in context.
public struct TierLegend: View {
    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: ExhaleSpacing.m) {
            ForEach(SafetyTier.allCases, id: \.self) { tier in
                HStack(alignment: .top, spacing: ExhaleSpacing.m) {
                    TierPatternFill(tier: tier, base: .category(.system))
                        .frame(width: 44, height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tier.title).font(ExhaleFont.headline)
                        Text(tier.handling)
                            .font(ExhaleFont.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
