import SwiftUI
import TelekinCore

/// SwiftUI offers no way to stop dragging the divider shut or the View menu command, so the sidebar's split
/// view item is told directly that it cannot collapse.
private struct SidebarLock: NSViewRepresentable {
    final class Anchor: NSView {
        // The split view exists only after SwiftUI has built the window's view tree, hence the next run loop pass.
        override func viewDidMoveToWindow() { DispatchQueue.main.async { [weak self] in self?.lock() } }
        func lock() {
            guard let root = window?.contentView?.superview ?? window?.contentView else { return }
            func controller(in view: NSView) -> NSSplitViewController? {
                if let found = (view as? NSSplitView)?.delegate as? NSSplitViewController { return found }
                return view.subviews.lazy.compactMap(controller(in:)).first
            }
            controller(in: root)?.splitViewItems.first?.canCollapse = false
        }
    }

    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ view: Anchor, context: Context) { view.lock() }
}

enum SidebarItem: Hashable {
    case device(DeviceType)
    case general
}

/// The Settings window: device types in the sidebar, General pinned at its
/// bottom, the selected page on the right.
struct SettingsView: View {
    @ObservedObject var store: Store
    /// The one source of truth: sidebar highlight, toolbar, title and page all read it.
    @State private var selection: SidebarItem
    @State private var confirmingRemoval = false

    init(store: Store, initialSelection: SidebarItem? = nil) {
        self.store = store
        _selection = State(initialValue: initialSelection ?? Self.rule(store.state.devices))
    }

    private static func rule(_ devices: [KnownDeviceType]) -> SidebarItem {
        initialSelection(of: devices).map { .device($0) } ?? .general
    }

    var body: some View {
        VStack(spacing: 0) {
            if let error = store.storageError {
                Text(error)
                    .foregroundStyle(.white)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.red)
            }
            // Always visible (UI.yaml window.sidebar.collapsible: false): a fixed visibility, no toggle in the
            // toolbar, and a minimum width equal to the ideal one so the divider cannot be dragged shut.
            NavigationSplitView(columnVisibility: .constant(.all)) {
                Sidebar(store: store, selection: $selection)
                    .toolbar(removing: .sidebarToggle)
                    .background(SidebarLock())
                    .navigationSplitViewColumnWidth(min: 180, ideal: 200)
            } detail: {
                switch selection {
                case let .device(type):
                    if let known = store.known(type) { DeviceDetail(known: known, store: store) }
                case .general:
                    GeneralPage(store: store)
                }
            }
        }
        // A selected type that has gone (detected and unplugged, removed) is replaced by the initial rule.
        .onChange(of: store.state.devices.map(\.deviceType)) {
            if case let .device(type) = selection, store.known(type) == nil {
                selection = Self.rule(store.state.devices)
            }
        }
        .onReceive(store.settingsReopened) { selection = Self.rule(store.state.devices) }
        .sheet(isPresented: Binding(
            get: { store.state.recording != nil },
            // Esc dismisses the sheet; the Cancel button has already ended the recording.
            set: { if !$0 { store.cancelRecording(.escape) } }
        )) {
            if let recording = store.state.recording {
                InputRecordingSheet(
                    deviceName: recording.deviceType.name, chain: store.state.recordingChain,
                    startedAt: recording.startedAt, timeout: Config.standard.recordingTimeout,
                    dropsFreeStick: store.state.recordingDropsFreeStick,
                    canSetManually: store.addedForRecording == recording.mappingID,
                    cancel: { store.cancelRecording(.button) }, setManually: store.setManually)
            }
        }
        // The toolbar belongs to the window, not to a page: switching pages must not reshape the title bar.
        .toolbar {
            ToolbarItem {
                Button { currentDevice.map(store.addMapping) } label: { Label("Add Mapping", systemImage: "plus") }
                    .keyboardShortcut("n", modifiers: .command)
                    .disabled(currentDevice == nil)
            }
            ToolbarItem {
                Menu {
                    Button("Remove Device…") { confirmingRemoval = true }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
                .disabled(currentDevice?.configured != true)
            }
        }
        .confirmationDialog("Remove \(currentDevice?.deviceType.name ?? "device") and all its mappings?",
                            isPresented: $confirmingRemoval) {
            if let device = currentDevice {
                Button("Remove \(device.mappings.count) Mappings", role: .destructive) {
                    store.send(.removeDeviceType(device.deviceType))
                }
            }
        }
        // Sidebar plus one full mapping row, so rows never get clipped.
        .frame(minWidth: 940, minHeight: 400)
    }

    private var currentDevice: KnownDeviceType? {
        if case let .device(type) = selection { return store.known(type) }
        return nil
    }
}

struct Sidebar: View {
    @ObservedObject var store: Store
    @Binding var selection: SidebarItem

    var body: some View {
        List(selection: Binding<SidebarItem?>(get: { selection }, set: { if let item = $0 { selection = item } })) {
            let configured = store.state.devices.filter(\.configured)
            let detected = store.state.devices.filter(\.detected)
            if !configured.isEmpty {
                Section("Configured") {
                    ForEach(configured, id: \.deviceType) { known in
                        HStack {
                            Label(known.deviceType.name, systemImage: "gamecontroller")
                            Spacer()
                            if known.connected {
                                Circle().fill(.green).frame(width: 8, height: 8)
                                    .help("Connected")
                                    .accessibilityLabel("Connected")
                            }
                        }
                        .tag(SidebarItem.device(known.deviceType))
                    }
                }
            }
            if !detected.isEmpty {
                Section("Detected") {
                    ForEach(detected, id: \.deviceType) { known in
                        HStack {
                            Label(known.deviceType.name, systemImage: "gamecontroller").foregroundStyle(.secondary)
                            Spacer()
                            Button("Set Up") {
                                store.send(.addMapping(known.deviceType, id: UUID()))
                                selection = .device(known.deviceType)
                            }
                            .buttonStyle(.borderless)
                        }
                        .tag(SidebarItem.device(known.deviceType))
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                selection = .general
            } label: {
                Label("General", systemImage: "gearshape")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(selection == .general ? Color.accentColor.opacity(0.25) : .clear,
                                in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(8)
            .accessibilityAddTraits(selection == .general ? .isSelected : [])
        }
    }
}
