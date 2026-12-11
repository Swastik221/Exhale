import ExhaleCore
import SwiftUI

struct Sidebar: View {
    @Bindable var model: AppModel

    var body: some View {
        List(selection: selection) {
            Section("Storage") {
                ForEach(Destination.storage) { row($0) }
            }
            Section("Cleanup") {
                ForEach(Destination.cleanup) { row($0) }
            }
            Section {
                row(.settings)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FreeSpaceFooter(model: model)
        }
    }

    /// `List` selection needs an optional binding; the model always has a destination.
    private var selection: Binding<Destination?> {
        Binding(
            get: { model.destination },
            set: { if let value = $0 { model.destination = value } }
        )
    }

    private func row(_ destination: Destination) -> some View {
        HStack {
            Label(destination.title, systemImage: destination.systemImage)
            Spacer(minLength: ExhaleSpacing.xs)
            if !destination.isImplemented {
                Text(destination == .settings ? "Partial" : "Planned")
                    .font(ExhaleFont.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .tag(destination)
        .accessibilityLabel(destination.isImplemented ? destination.title : "\(destination.title), not built yet")
    }
}

/// The figure users care about most: free space on the startup disk.
private struct FreeSpaceFooter: View {
    var model: AppModel

    var body: some View {
        HStack(spacing: ExhaleSpacing.s) {
            BrandMark(size: 22)
            VStack(alignment: .leading, spacing: 0) {
                if let capacity = model.capacity {
                    Text("\(capacity.availableBytes.formattedBytes) available")
                        .font(ExhaleFont.caption.weight(.semibold))
                    Text(capacity.volumeName)
                        .font(ExhaleFont.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(Brand.name).font(ExhaleFont.caption.weight(.semibold))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, ExhaleSpacing.m)
        .padding(.vertical, ExhaleSpacing.s)
        .accessibilityElement(children: .combine)
    }
}
