import ExhaleCore
import ScanKit
import SwiftUI

/// Shown for destinations that aren't built yet. It says so plainly and
/// describes what the destination will do, with its feature IDs.
struct PlaceholderView: View {
    var destination: Destination

    var body: some View {
        VStack(spacing: ExhaleSpacing.m) {
            Image(systemName: destination.systemImage)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.tertiary)
            HStack(spacing: ExhaleSpacing.s) {
                Text(destination.title).font(ExhaleFont.title)
                StatusPill(text: "Not built yet", style: .notBuilt)
            }
            Text(destination.plannedSummary)
                .font(ExhaleFont.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            Text(destination.featureIDs.joined(separator: " · "))
                .font(ExhaleFont.caption.monospaced())
                .foregroundStyle(.tertiary)
        }
        .padding(ExhaleSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Settings: the parts that work today (Full Disk Access status, replaying
/// the welcome screen) plus a clear note about what's still to come.
struct SettingsDestinationView: View {
    var model: AppModel
    @State private var access: FullDiskAccess.Status?

    var body: some View {
        Form {
            Section("Full Disk Access") {
                LabeledContent("Status") {
                    Text(accessDescription).foregroundStyle(.secondary)
                }
                Button("Open Privacy & Security…") {
                    if let url = FullDiskAccess.settingsURL { NSWorkspace.shared.open(url) }
                }
                Text("Exhale works without it. Folders macOS protects are shown as locked, and totals say they're partial.")
                    .font(ExhaleFont.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Welcome") {
                Button("Show the welcome screen again") { model.resetWelcome() }
            }
            Section {
                HStack(spacing: ExhaleSpacing.s) {
                    StatusPill(text: "Not built yet", style: .notBuilt)
                    Text("Excluded folders, rule toggles and Trash policy (ST-1).")
                        .font(ExhaleFont.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .task { access = FullDiskAccess.status() }
    }

    private var accessDescription: String {
        switch access {
        case .granted: "Granted"
        case .notGranted: "Not granted"
        case .unknown: "Couldn't be determined"
        case nil: "Checking…"
        }
    }
}
