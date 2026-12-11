import ExhaleCore
import SwiftUI

/// The window's content: the welcome screen on first launch, then the
/// three-column shell (sidebar, content, inspector).
public struct RootView: View {
    @Bindable var model: AppModel

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        Group {
            if model.hasCompletedWelcome {
                MainShell(model: model)
            } else {
                WelcomeView { model.completeWelcomeAndScan() }
            }
        }
        .frame(minWidth: ExhaleLayout.minimumWindow.width, minHeight: ExhaleLayout.minimumWindow.height)
        .tint(BrandAccent.tint)
        .onAppear { model.refreshCapacity() }
    }
}

struct MainShell: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 180, ideal: ExhaleLayout.sidebarWidth, max: 260)
        } detail: {
            DestinationView(model: model)
                .inspector(isPresented: $model.isInspectorPresented) {
                    InspectorView(model: model)
                        .inspectorColumnWidth(min: 240, ideal: ExhaleLayout.inspectorWidth, max: 360)
                }
        }
        .navigationTitle(model.destination.title)
        .navigationSubtitle(subtitle)
        .toolbar { MainToolbar(model: model) }
    }

    private var subtitle: String {
        switch model.scan.phase {
        case .idle: "\(model.scopeShortName) not scanned"
        case .scanning: "Scanning \(model.scopeShortName)…"
        case .finished: "\(model.scopeShortName) scanned"
        case .stopped: "Scan stopped · figures are partial"
        case .failed: "Scan failed"
        }
    }
}

struct DestinationView: View {
    @Bindable var model: AppModel

    var body: some View {
        switch model.destination {
        case .overview:
            OverviewView(model: model)
        case .settings:
            SettingsDestinationView(model: model)
        case .map, .developer, .sweep, .history:
            PlaceholderView(destination: model.destination)
        }
    }
}

struct MainToolbar: ToolbarContent {
    @Bindable var model: AppModel

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            if model.scan.isScanning {
                Button {
                    model.stopScan()
                } label: {
                    Label("Stop scan", systemImage: "stop.circle")
                }
                .help("Stop scanning (⌘.)")
            } else {
                Button {
                    model.startScan()
                } label: {
                    Label(model.scan.phase == .idle ? "Scan \(model.scopeShortName)" : "Rescan \(model.scopeShortName)", systemImage: "arrow.clockwise")
                }
                .help("Scan \(model.scopeName) (⌘R)")
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Button {
                model.isInspectorPresented.toggle()
            } label: {
                Label("Inspector", systemImage: "sidebar.trailing")
            }
            .help("Show or hide the inspector (⌥⌘I)")
        }
    }
}

/// Menu-bar commands. Shortcuts live here, once, so they work from anywhere.
public struct ExhaleCommands: Commands {
    var model: AppModel

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button(model.isInspectorPresented ? "Hide Inspector" : "Show Inspector") {
                model.isInspectorPresented.toggle()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(!model.hasCompletedWelcome)
        }
        CommandMenu("Scan") {
            Button("Scan \(model.scopeShortName)") { model.completeWelcomeAndScanIfNeeded() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.scan.isScanning)
            Button("Stop Scan") { model.stopScan() }
                .keyboardShortcut(".", modifiers: .command)
                .disabled(!model.scan.isScanning)
        }
    }
}

extension AppModel {
    func completeWelcomeAndScanIfNeeded() {
        if hasCompletedWelcome { startScan() } else { completeWelcomeAndScan() }
    }
}
