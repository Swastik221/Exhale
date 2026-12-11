import ExhaleCore
import ScanKit
import SwiftUI

/// OV-1: used, available, and available including purgeable space, read
/// from the volume. Category colours are reserved for scanned data, so the
/// strip uses neutral tones.
struct CapacityStrip: View {
    var capacity: VolumeCapacity?
    var scannedLabel: String
    var scannedBytes: UInt64?
    var error: String?

    @State private var showsExplanation = false

    var body: some View {
        Card {
            if let capacity {
                VStack(alignment: .leading, spacing: ExhaleSpacing.m) {
                    HStack(alignment: .firstTextBaseline, spacing: ExhaleSpacing.s) {
                        Text(capacity.availableBytes.formattedBytes)
                            .font(ExhaleFont.display)
                        Text("available on \(capacity.volumeName)")
                            .font(ExhaleFont.body)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Why might this differ from Finder?") { showsExplanation.toggle() }
                            .buttonStyle(.link)
                            .font(ExhaleFont.caption)
                            .popover(isPresented: $showsExplanation, arrowEdge: .bottom) {
                                FinderDifferenceExplanation()
                            }
                    }
                    .accessibilityElement(children: .combine)

                    bar(capacity)
                        .frame(height: 14)
                        .accessibilityHidden(true)

                    legend(capacity)
                }
            } else {
                Text(error ?? "Reading this volume's capacity…")
                    .font(ExhaleFont.body)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func bar(_ capacity: VolumeCapacity) -> some View {
        GeometryReader { proxy in
            let total = max(1, Double(capacity.totalBytes))
            let usedWidth = proxy.size.width * Double(capacity.usedBytes) / total
            let purgeableWidth = proxy.size.width * Double(capacity.purgeableBytes) / total
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: ExhaleRadius.treemapCell, style: .continuous)
                    .fill(Color.secondary.opacity(0.12))
                HStack(spacing: 0) {
                    Rectangle().fill(Color.primary.opacity(0.55)).frame(width: max(0, usedWidth - purgeableWidth))
                    Rectangle().fill(Color.primary.opacity(0.25)).frame(width: purgeableWidth)
                }
                .clipShape(RoundedRectangle(cornerRadius: ExhaleRadius.treemapCell, style: .continuous))
            }
        }
    }

    private func legend(_ capacity: VolumeCapacity) -> some View {
        let usedExcludingPurgeable = max(0, capacity.usedBytes - capacity.purgeableBytes)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: ExhaleSpacing.l) { legendItems(capacity, used: usedExcludingPurgeable) }
            VStack(alignment: .leading, spacing: ExhaleSpacing.xs) { legendItems(capacity, used: usedExcludingPurgeable) }
        }
        .font(ExhaleFont.caption)
    }

    @ViewBuilder
    private func legendItems(_ capacity: VolumeCapacity, used: Int64) -> some View {
        LegendItem(color: Color.primary.opacity(0.55), label: "Used", value: used.formattedBytes)
        LegendItem(color: Color.primary.opacity(0.25), label: "Purgeable", value: capacity.purgeableBytes.formattedBytes)
        LegendItem(color: Color.secondary.opacity(0.12), label: "Available", value: capacity.availableBytes.formattedBytes)
        Text("\(capacity.availableIncludingPurgeableBytes.formattedBytes) available including purgeable · \(capacity.totalBytes.formattedBytes) total")
            .foregroundStyle(.secondary)
        if let scannedBytes {
            Text("\(scannedLabel): \(scannedBytes.formattedBytes) scanned")
                .foregroundStyle(.secondary)
        }
    }
}

private struct LegendItem: View {
    var color: Color
    var label: String
    var value: String

    var body: some View {
        HStack(spacing: ExhaleSpacing.xs) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.secondary.opacity(0.3), lineWidth: 0.5))
            Text("\(label) \(value)")
        }
        .accessibilityElement(children: .combine)
    }
}

/// Plain explanation of why figures can disagree with Finder.
private struct FinderDifferenceExplanation: View {
    var body: some View {
        VStack(alignment: .leading, spacing: ExhaleSpacing.s) {
            Text("Why figures can differ").font(ExhaleFont.headline)
            Text("Finder's Get Info counts purgeable space as available. Exhale shows it separately, because macOS frees it only when it needs room.")
            Text("Exhale counts the space files actually take on disk. Files that share blocks with APFS clones are marked \"up to\", because removing them may free less.")
            Text("Sizes use the same base-10 units as Finder: 1 GB is 1,000,000,000 bytes.")
        }
        .font(ExhaleFont.body)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 320)
        .padding(ExhaleSpacing.content)
    }
}
