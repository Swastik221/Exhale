import AppKit
import ExhaleCore
import SwiftUI
import TreeStore

/// IN-1 shell. Shows measured facts about the selected item. The "What it
/// is" and "If you remove it" text comes only from a matching rule; with no
/// rules yet, the inspector says plainly that it can't tell.
struct InspectorView: View {
    var model: AppModel

    var body: some View {
        if let item = model.selection {
            ScrollView {
                InspectorContent(item: item)
                    .padding(ExhaleSpacing.content)
            }
        } else {
            VStack(spacing: ExhaleSpacing.s) {
                Image(systemName: "sidebar.trailing")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(.tertiary)
                Text("No selection").font(ExhaleFont.headline)
                Text("Select an item to see its size and where it is.")
                    .font(ExhaleFont.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(ExhaleSpacing.content)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct InspectorContent: View {
    var item: NodeSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: ExhaleSpacing.content) {
            HStack(spacing: ExhaleSpacing.s) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: item.path))
                    .resizable()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                Text(item.name)
                    .font(ExhaleFont.headline)
                    .lineLimit(2)
                    .textSelection(.enabled)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(ByteFormat.string(item.allocatedBytes, measurement: .reclaimable(upTo: item.reclaimableIsUpperBound)))
                    .font(ExhaleFont.largeTitle)
                Text("on disk, measured when scanned")
                    .font(ExhaleFont.caption)
                    .foregroundStyle(.secondary)
            }

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: ExhaleSpacing.s, verticalSpacing: ExhaleSpacing.s) {
                row("Kind", item.isDirectory ? "Folder" : "File")
                row("Logical size", item.logicalBytes.formattedBytes)
                if item.possiblySharedBytes > 0 {
                    row("May be shared", "\(item.possiblySharedBytes.formattedBytes) in APFS clones")
                }
                if let modified = item.modified {
                    row("Modified", modified.formatted(date: .abbreviated, time: .shortened))
                }
                if item.flags.contains(.hardLinkDuplicate) {
                    row("Hard link", "Counted once, under another name")
                } else if item.flags.contains(.hardLink) {
                    row("Hard link", "Has more than one name")
                }
                if item.flags.contains(.locked) || item.flags.contains(.partial) {
                    row("Access", "Some contents couldn't be read")
                }
                row("Where", (item.path as NSString).abbreviatingWithTildeInPath, selectable: true)
            }
            .font(ExhaleFont.caption)

            Divider()

            VStack(alignment: .leading, spacing: ExhaleSpacing.s) {
                HStack {
                    Text("Safety tier").font(ExhaleFont.headline)
                    Spacer()
                    StatusPill(text: "Not classified", style: .notBuilt)
                }
                Text("Exhale can't tell what this is yet. It gives a tier and an explanation only when a reviewed rule matches, and the rules library isn't built yet.")
                    .font(ExhaleFont.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: ExhaleSpacing.s) {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
                } label: {
                    Label("Reveal in Finder", systemImage: "folder")
                }
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(item.path, forType: .string)
                } label: {
                    Label("Copy Path", systemImage: "doc.on.doc")
                }
            }
            .buttonStyle(.link)
            .font(ExhaleFont.body)
        }
    }

    @ViewBuilder
    private func row(_ label: String, _ value: String, selectable: Bool = false) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            if selectable {
                Text(value).textSelection(.enabled).lineLimit(4)
            } else {
                Text(value)
            }
        }
    }
}
