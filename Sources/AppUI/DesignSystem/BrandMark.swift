import ExhaleCore
import SwiftUI

/// The Exhale mark: a rounded square split into three treemap cells — a large
/// striped cell, a medium dotted cell and a small solid cell — in ultramarine
/// on near-white. It shows the whole safety model at a glance.
public struct BrandMark: View {
    public var size: CGFloat

    public init(size: CGFloat = 64) {
        self.size = size
    }

    public var body: some View {
        let padding = size * 0.14
        let gap = max(1, size * 0.045)
        let inner = size - padding * 2
        let largeWidth = inner * 0.58
        let columnWidth = inner - largeWidth - gap
        let mediumHeight = inner * 0.62
        let smallHeight = inner - mediumHeight - gap
        let cellRadius = max(1, size * 0.05)

        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .fill(Color(hex: 0xF6F7FB))
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .strokeBorder(Color.black.opacity(0.08), lineWidth: max(0.5, size * 0.008))
            HStack(alignment: .top, spacing: gap) {
                cell(.stripes, radius: cellRadius)
                    .frame(width: largeWidth, height: inner)
                VStack(spacing: gap) {
                    cell(.dots, radius: cellRadius)
                        .frame(width: columnWidth, height: mediumHeight)
                    cell(.solid, radius: cellRadius)
                        .frame(width: columnWidth, height: smallHeight)
                }
            }
            .padding(padding)
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(Brand.name)
        .accessibilityAddTraits(.isImage)
    }
}

extension BrandMark {
    private func cell(_ pattern: TierPattern, radius: CGFloat) -> some View {
        var fill = TierPatternFill(pattern, base: .exhaleUltramarine, cornerRadius: radius)
        fill.adaptsToContrast = false // the mark is artwork; keep it constant
        return fill
    }

    /// Renders the mark for use as the Dock icon. Without Xcode there is no
    /// asset catalog, so the icon is drawn at launch.
    @MainActor
    public static func applicationIcon() -> NSImage? {
        let renderer = ImageRenderer(content: BrandMark(size: 512).padding(48).frame(width: 608, height: 608))
        renderer.scale = 2
        return renderer.nsImage
    }
}
