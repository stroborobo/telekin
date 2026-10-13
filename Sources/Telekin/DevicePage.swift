import SwiftUI
import TelekinCore

struct DeviceDetail: View {
    let known: KnownDeviceType
    @ObservedObject var store: Store
    @State private var selection: UUID?
    @State private var keyRecordingRow: UUID?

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
                LayerList(known: known, store: store, selection: $selection, keyRecordingRow: $keyRecordingRow) {
                    stick
                }
            }
        }
        .navigationTitle(known.deviceType.name)
        .navigationSubtitle(known.connected ? "Connected" : "Not Connected")
    }

    private var stick: some View {
        StickSection(deadZonePercent: known.deadZonePercent, enabled: known.configured) {
            store.send(.setDeadZone(known.deviceType, $0))
        }
    }

    private func add() { store.addMapping(to: known) }
}
