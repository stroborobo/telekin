import SwiftUI
import TelekinCore

enum SidebarItem: Hashable {
    case device(DeviceType)
    case general
}

/// The Settings window: device types in the sidebar, General pinned at its
/// bottom, the selected page on the right.
struct SettingsView: View {
    @ObservedObject var store: Store
    @State private var selection: SidebarItem?
    @State private var confirmingRemoval = false

    init(store: Store, initialSelection: SidebarItem? = nil) {
        self.store = store
        _selection = State(initialValue: initialSelection)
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
            NavigationSplitView {
                Sidebar(store: store, selection: $selection, current: current)
                    .navigationSplitViewColumnWidth(min: 180, ideal: 200)
            } detail: {
                switch current {
                case let .device(type):
                    if let known = store.known(type) { DeviceDetail(known: known, store: store) }
                case .general:
                    GeneralPage(store: store)
                }
            }
        }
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
        if case let .device(type) = current { return store.known(type) }
        return nil
    }

    /// The selection, or the first configured type, the first detected one,
    /// General: also when the selected type has gone (detected and unplugged).
    private var current: SidebarItem {
        if case let .device(type) = selection, store.known(type) != nil { return .device(type) }
        if selection == .general { return .general }
        let devices = store.state.devices
        return (devices.first(where: \.configured) ?? devices.first(where: \.detected))
            .map { .device($0.deviceType) } ?? .general
    }
}

struct Sidebar: View {
    @ObservedObject var store: Store
    @Binding var selection: SidebarItem?
    let current: SidebarItem

    var body: some View {
        List(selection: $selection) {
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
                    .background(current == .general ? Color.accentColor.opacity(0.25) : .clear,
                                in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(8)
            .accessibilityAddTraits(current == .general ? .isSelected : [])
        }
    }
}
