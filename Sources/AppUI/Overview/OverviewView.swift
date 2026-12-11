import ExhaleCore
import SwiftUI
import TreeStore

/// The findings-first Overview (OV-1, OV-2, OV-3). Sentence first, picture second.
///
/// Every figure here is measured: volume capacity from Foundation's volume
/// keys, sizes from the live scan. Parts that need the rules engine or
/// System Data measurement are not built yet and say so.
struct OverviewView: View {
    @Bindable var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ExhaleSpacing.l) {
                OverviewHeadline(model: model)

                if let summary = model.scan.summary, summary.isPartial {
                    LockedFoldersBanner(model: model, summary: summary)
                }

                CapacityStrip(
                    capacity: model.capacity,
                    scannedLabel: model.scopeShortName,
                    scannedBytes: model.scan.summary?.totalAllocatedBytes,
                    error: model.capacityError
                )

                LargestItemsSection(model: model)

                HStack(alignment: .top, spacing: ExhaleSpacing.content) {
                    SystemDataCard()
                    TierLegendCard()
                }
            }
            .padding(ExhaleSpacing.content)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }
}

/// The one line that answers "where did my space go?".
struct OverviewHeadline: View {
    var model: AppModel

    var body: some View {
        HStack(alignment: .top, spacing: ExhaleSpacing.content) {
            VStack(alignment: .leading, spacing: ExhaleSpacing.xs) {
                Text(headline)
                    .font(ExhaleFont.title)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.numericText())
                Text(detail)
                    .font(ExhaleFont.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: ExhaleSpacing.m)
            Button("Open map") { model.destination = .map }
                .help("The Map isn't built yet")
        }
    }

    private var largest: [NodeSnapshot] {
        (model.scan.summary?.largest ?? []).filter { $0.allocatedBytes > 0 }
    }

    private var headline: String {
        switch model.scan.phase {
        case .idle:
            return "See where the space in \(model.scopeName) went."
        case .failed(let message):
            return message
        case .scanning:
            guard let first = largest.first else { return "Scanning \(model.scopeName)…" }
            if largest.count > 1 {
                let second = largest[1]
                return "So far: \(first.allocatedBytes.formattedBytes) in \(first.name), \(second.allocatedBytes.formattedBytes) in \(second.name)."
            }
            return "So far: \(first.allocatedBytes.formattedBytes) in \(first.name)."
        case .finished:
            guard let first = largest.first else { return "Nothing in \(model.scopeName) takes up space." }
            return "Most of \(model.scopeName) is in \(first.name): \(first.allocatedBytes.formattedBytes)."
        case .stopped:
            return "Scan stopped. These figures are partial."
        }
    }

    private var detail: String {
        guard let summary = model.scan.summary else {
            return model.scan.phase == .idle ? "Scanning reads file sizes only. Nothing is removed." : " "
        }
        let counters = summary.counters
        let items = (counters.files + counters.directories + counters.symlinks).formatted()
        var parts = ["\(items) items", "\(summary.totalAllocatedBytes.formattedBytes) on disk"]
        if let stats = summary.statistics, model.scan.phase == .finished {
            parts.append("scanned in \(stats.elapsed.formatted(.units(allowed: [.seconds, .milliseconds], width: .abbreviated, maximumUnitCount: 1)))")
        }
        if counters.lockedDirectories > 0 {
            parts.append("\(counters.lockedDirectories.formatted()) locked folders not included")
        }
        return parts.joined(separator: " · ")
    }
}
