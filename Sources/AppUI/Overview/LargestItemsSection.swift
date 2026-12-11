import AppKit
import ExhaleCore
import SwiftUI
import TreeStore

/// The three finding cards (OV-2).
///
/// Finding sentences come from the rules engine, which isn't built yet. Until
/// then the cards show the three largest items in Home with measured sizes
/// only. They carry no tier pattern and no explanation, because Exhale never
/// guesses what something is.
struct LargestItemsSection: View {
    var model: AppModel

    private var items: [NodeSnapshot] {
        Array((model.scan.summary?.largest ?? []).filter { $0.allocatedBytes > 0 }.prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ExhaleSpacing.m) {
            SectionHeader(
                title: "Largest items in \(model.scopeName)",
                subtitle: "Plain-language findings arrive with the rules library. Until then, Exhale shows measured sizes and doesn't guess."
            ) {
                StatusPill(text: "Findings not built yet", style: .notBuilt)
            }

            if items.isEmpty {
                Card {
                    Text(emptyText)
                        .font(ExhaleFont.body)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 80)
                }
            } else {
                HStack(alignment: .top, spacing: ExhaleSpacing.content) {
                    ForEach(items) { item in
                        LargestItemCard(
                            item: item,
                            isSelected: model.selection?.path == item.path,
                            isLive: model.scan.isScanning,
                            onSelect: { model.select(item) }
                        )
                    }
                    ForEach(items.count..<3, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
                }
            }
        }
    }

    private var emptyText: String {
        switch model.scan.phase {
        case .idle: "Scan \(model.scopeName) to see its largest items."
        case .scanning: "Reading folders…"
        case .failed: "No results, because the scan couldn't start."
        case .finished, .stopped: "Nothing in \(model.scopeName) takes up space."
        }
    }
}

private struct LargestItemCard: View {
    var item: NodeSnapshot
    var isSelected: Bool
    var isLive: Bool
    var onSelect: () -> Void

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: ExhaleSpacing.s) {
                HStack(spacing: ExhaleSpacing.s) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: item.path))
                        .resizable()
                        .frame(width: 20, height: 20)
                        .accessibilityHidden(true)
                    Text(item.name)
                        .font(ExhaleFont.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Text(sizeText)
                    .font(ExhaleFont.largeTitle)
                    .contentTransition(.numericText())
                Text(caption)
                    .font(ExhaleFont.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: ExhaleSpacing.s) {
                    Button("Details", action: onSelect)
                    Button("Reveal in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
                    }
                }
                .controlSize(.small)
                .padding(.top, ExhaleSpacing.xs)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: ExhaleRadius.sheet, style: .continuous)
                .strokeBorder(Color.accentColor, lineWidth: isSelected ? 2 : 0)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.name), \(sizeText)")
    }

    private var sizeText: String {
        ByteFormat.string(item.allocatedBytes, measurement: .reclaimable(upTo: item.reclaimableIsUpperBound))
    }

    private var caption: String {
        var parts: [String] = [item.isDirectory ? "Folder" : "File"]
        if isLive { parts.append("still counting") }
        if item.reclaimableIsUpperBound { parts.append("some blocks may be shared with clones") }
        if item.flags.contains(.partial) || item.flags.contains(.locked) { parts.append("partly unreadable") }
        return parts.joined(separator: " · ")
    }
}
