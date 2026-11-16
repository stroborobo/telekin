import SwiftUI
import TelekinCore

extension DeviceRuntime {
    /// The settings page shows nothing of the held inputs; without them an unchanged list compares equal, so a
    /// controller press (measured: ~20 ms, every built row evaluated its body) leaves the rows alone.
    var withoutLiveInput: DeviceRuntime {
        var copy = self
        copy.held = []
        copy.taps = [:]
        return copy
    }
}

struct DeviceDetail: View {
    let known: KnownDeviceType
    @ObservedObject var store: Store
    @State private var selection: UUID?
    @State private var keyRecordingRow: UUID?
    @State private var keyDrafts: [UUID: Set<KeyModifier>]

    init(known: KnownDeviceType, store: Store, selection: UUID? = nil, keyRecordingRow: UUID? = nil,
         keyDrafts: [UUID: Set<KeyModifier>] = [:]) {
        self.known = known
        self.store = store
        _selection = State(initialValue: selection)
        _keyRecordingRow = State(initialValue: keyRecordingRow)
        _keyDrafts = State(initialValue: keyDrafts)
    }

    var body: some View {
        VStack(spacing: 0) {
            if !store.state.permissionGranted {
                PermissionBanner(grant: { store.send(.grantAccessRequested) }).padding([.horizontal, .top])
            }
            if known.mappings.isEmpty {
                ContentUnavailableView {
                    Label("No Mappings", systemImage: "gamecontroller")
                } description: {
                    Text("Press + and then the buttons on your controller.")
                } actions: {
                    Button("Add Mapping", action: add)
                }
            } else {
                LayerList(settings: known.shownSettings, runtime: known.runtime.withoutLiveInput,
                          active: store.state.activeMappings(of: known.deviceType), store: store, selection: $selection, keyRecordingRow: $keyRecordingRow,
                          keyDrafts: $keyDrafts) {
                    stick
                }
            }
        }
        // The page is reused for every controller (rebuilding it costs ~75 ms per switch). Selection and drafts
        // are ids of one controller's rows: left over, Delete would remove a row of the other controller unseen.
        .onChange(of: known.deviceType) {
            selection = nil
            keyRecordingRow = nil
            keyDrafts = [:]
        }
        .navigationTitle(known.deviceType.name)
        .navigationSubtitle(subtitle)
    }

    private var stick: some View {
        ControllerSettings(settings: known.shownSettings, editable: known.configured,
                           setStickMode: { store.send(.setStickMode(known.deviceType, $0)) },
                           setDeadZone: { store.send(.setDeadZone(known.deviceType, $0)) })
    }

    /// Connected with the green dot of the sidebar, or Not Connected.
    private var subtitle: Text {
        known.connected
            ? Text(Image(systemName: "circle.fill")).foregroundColor(.green) + Text(" Connected")
            : Text("Not Connected")
    }

    private func add() { store.send(.plusPressed(known.deviceType, id: UUID())) }
}
