import SwiftUI

/// A quiet, native surface for grouping content on the Overview.
struct Card<Content: View>: View {
    var padding: CGFloat = ExhaleSpacing.content
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: ExhaleRadius.sheet, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: ExhaleRadius.sheet, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            )
    }
}

/// A small capsule that states an item's status plainly, e.g. "Not built yet".
struct StatusPill: View {
    enum Style { case neutral, notBuilt, partial }

    var text: String
    var style: Style = .neutral

    var body: some View {
        Text(text)
            .font(ExhaleFont.caption.weight(.medium))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(foreground)
            .background(Capsule().fill(background))
            .overlay(Capsule().strokeBorder(border, style: StrokeStyle(lineWidth: 1, dash: style == .notBuilt ? [3, 2] : [])))
            .accessibilityLabel(text)
    }

    private var foreground: Color {
        style == .partial ? Color(nsColor: .systemOrange) : .secondary
    }

    private var background: Color {
        style == .partial ? Color(nsColor: .systemOrange).opacity(0.12) : Color.secondary.opacity(0.08)
    }

    private var border: Color {
        style == .partial ? Color(nsColor: .systemOrange).opacity(0.35) : Color.secondary.opacity(0.35)
    }
}

/// A section heading in sentence case with an optional trailing accessory.
struct SectionHeader<Accessory: View>: View {
    var title: String
    var subtitle: String?
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ExhaleSpacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(ExhaleFont.title)
                if let subtitle {
                    Text(subtitle).font(ExhaleFont.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: ExhaleSpacing.s)
            accessory
        }
        .accessibilityElement(children: .contain)
    }
}

extension SectionHeader where Accessory == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}
