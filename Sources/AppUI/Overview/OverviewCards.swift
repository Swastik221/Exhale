import ExhaleCore
import ScanKit
import SwiftUI
import TreeStore

/// OV-3 placeholder. System Data measurement (snapshots, swap, sleep image,
/// logs) needs tmutil and system paths that aren't wired up yet.
struct SystemDataCard: View {
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: ExhaleSpacing.s) {
                HStack {
                    Text("System Data").font(ExhaleFont.headline)
                    Spacer()
                    StatusPill(text: "Not built yet", style: .notBuilt)
                }
                Text("macOS groups local snapshots, swap, the sleep image, logs and more under “System Data”. Exhale will measure the parts it can and show the rest as Unattributed, with a short note on why.")
                    .font(ExhaleFont.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct TierLegendCard: View {
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: ExhaleSpacing.m) {
                Text("How Exhale marks items").font(ExhaleFont.headline)
                TierLegend()
                Text("Items get a pattern only when a reviewed rule matches them. No rules ship yet, so nothing is marked.")
                    .font(ExhaleFont.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// ON-2: totals are partial when macOS blocked some folders. Explains why
/// and offers Full Disk Access, but never requires it.
struct LockedFoldersBanner: View {
    var model: AppModel
    var summary: TreeSummary
    @State private var showsSheet = false

    var body: some View {
        Card(padding: ExhaleSpacing.m) {
            HStack(spacing: ExhaleSpacing.m) {
                Image(systemName: "lock")
                    .font(.system(size: 18))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(summary.counters.lockedDirectories.formatted()) \(summary.counters.lockedDirectories == 1 ? "folder" : "folders") couldn't be read, so these totals are partial.")
                        .font(ExhaleFont.body)
                    Text("macOS protects some folders, like Mail and Safari data. Exhale stays useful without access.")
                        .font(ExhaleFont.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Why?") { showsSheet = true }
            }
        }
        .sheet(isPresented: $showsSheet) {
            FullDiskAccessSheet(model: model, lockedPaths: summary.lockedPaths, isPresented: $showsSheet)
        }
    }
}

struct FullDiskAccessSheet: View {
    var model: AppModel
    var lockedPaths: [String]
    @Binding var isPresented: Bool
    @State private var status: FullDiskAccess.Status?

    var body: some View {
        VStack(alignment: .leading, spacing: ExhaleSpacing.content) {
            Text("Some folders are locked").font(ExhaleFont.title)
            Text("macOS lets apps read some folders only with Full Disk Access. Exhale uses it to read file sizes. It never reads file contents, and nothing leaves your Mac.")
                .font(ExhaleFont.body)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: ExhaleSpacing.xs) {
                Text("Locked folders").font(ExhaleFont.headline)
                ForEach(lockedPaths.prefix(6), id: \.self) { path in
                    Text((path as NSString).abbreviatingWithTildeInPath)
                        .font(ExhaleFont.caption.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                }
                if lockedPaths.count > 6 {
                    Text("and \((lockedPaths.count - 6).formatted()) more")
                        .font(ExhaleFont.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            Text("Open Privacy & Security, find Full Disk Access, and turn on Exhale. You can say no: Exhale stays useful and marks totals as partial.")
                .font(ExhaleFont.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: ExhaleSpacing.s) {
                Image(systemName: status == .granted ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(status == .granted ? Color.green : Color.secondary)
                Text(statusText).font(ExhaleFont.caption)
            }

            HStack {
                Button("Not now") { isPresented = false }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                if status == .granted {
                    Button("Rescan \(model.scopeShortName)") {
                        isPresented = false
                        model.startScan()
                    }
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button("Open Privacy & Security") {
                        if let url = FullDiskAccess.settingsURL { NSWorkspace.shared.open(url) }
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(ExhaleSpacing.l)
        .frame(width: 460)
        // ON-2: detect the grant without a relaunch by re-checking every 2 s while open.
        .task {
            while !Task.isCancelled {
                status = FullDiskAccess.status()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private var statusText: String {
        switch status {
        case .granted: "Full Disk Access is on. Rescan to include these folders."
        case .notGranted: "Full Disk Access is off. Checking again every 2 seconds."
        case .unknown: "Exhale couldn't check Full Disk Access on this Mac."
        case nil: "Checking…"
        }
    }
}
