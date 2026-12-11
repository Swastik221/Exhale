import ExhaleCore
import SwiftUI

/// ON-1: one screen, three statements, one action. No permission is
/// requested here; Full Disk Access is explained only when the user meets a
/// folder macOS won't let Exhale read.
struct WelcomeView: View {
    var onStart: () -> Void

    private let statements: [(symbol: String, text: String)] = [
        ("chart.bar.doc.horizontal", "Exhale shows where your storage is going."),
        ("text.bubble", "It explains what files are and what happens if you remove them."),
        ("hand.raised", "It never removes your personal files without review."),
    ]

    var body: some View {
        VStack(spacing: ExhaleSpacing.l) {
            Spacer(minLength: ExhaleSpacing.l)

            BrandMark(size: 88)

            VStack(spacing: ExhaleSpacing.s) {
                Text("Welcome to \(Brand.name)")
                    .font(ExhaleFont.largeTitle)
                Text(Brand.tagline)
                    .font(ExhaleFont.title.weight(.regular))
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)

            VStack(alignment: .leading, spacing: ExhaleSpacing.m) {
                ForEach(statements, id: \.text) { statement in
                    Label {
                        Text(statement.text).font(ExhaleFont.body)
                    } icon: {
                        Image(systemName: statement.symbol)
                            .foregroundStyle(.tint)
                            .frame(width: 20)
                    }
                }
            }
            .frame(maxWidth: 420, alignment: .leading)
            .padding(.vertical, ExhaleSpacing.s)

            VStack(spacing: ExhaleSpacing.m) {
                Button(action: onStart) {
                    Text("Start scan")
                        .frame(minWidth: 160)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)

                Text(Brand.privacyLine)
                    .font(ExhaleFont.caption)
                    .foregroundStyle(.secondary)
                Text("Scans your Home folder. Nothing is removed.")
                    .font(ExhaleFont.caption)
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: ExhaleSpacing.l)
        }
        .padding(ExhaleSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
    }
}
