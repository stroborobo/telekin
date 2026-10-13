import SwiftUI
import TelekinCore

struct DeviceDetail: View {
    let known: KnownDeviceType
    @ObservedObject var store: Store
    @State private var selection: UUID?
    @State private var keyRecordingRow: UUID?
    @State private var confirmingRemoval = false

    init(known: KnownDeviceType, store: Store, selection: UUID? = nil, keyRecordingRow: UUID? = nil) {
        self.known = known
        self.store = store
        _selection = State(initialValue: selection)
        _keyRecordingRow = State(initialValue: keyRecordingRow)
    }

    var body: some View {
        VStack(spacing: 0) {
            if !store.state.permissionGranted { PermissionBanner().padding([.horizontal, .top]) }
            if known.mappings.isEmpty {
                ContentUnavailableView {
                    Label("No Mappings", systemImage: "gamecontroller")
                } description: {
                    Text("Press + and then the buttons on your controller.")
                } actions: {
                    Button("Add Mapping", action: add)
                }
            } else {
                LayerList(known: known, store: store, selection: $selection, keyRecordingRow: $keyRecordingRow)
            }
            Divider()
            StickSection(deadZonePercent: known.deadZonePercent, enabled: known.configured) {
                store.send(.setDeadZone(known.deviceType, $0))
            }
        }
        .navigationTitle(known.deviceType.name)
        .navigationSubtitle(known.connected ? "Connected" : "Not Connected")
        .toolbar {
            ToolbarItem {
                Button(action: add) { Label("Add Mapping", systemImage: "plus") }
                    .keyboardShortcut("n", modifiers: .command)
            }
            if known.configured {
                ToolbarItem {
                    Menu {
                        Button("Remove Device…") { confirmingRemoval = true }
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                }
            }
        }
        .confirmationDialog("Remove \(known.deviceType.name) and all its mappings?", isPresented: $confirmingRemoval) {
            Button("Remove \(known.mappings.count) Mappings", role: .destructive) {
                store.send(.removeDeviceType(known.deviceType))
            }
        }
    }

    private func add() { store.addMapping(to: known) }
}
