import SwiftUI
import TelekinCore

struct DeviceDetail: View {
    let known: KnownDeviceType
    @ObservedObject var store: Store
    @State private var selection: UUID?
    @State private var keyRecordingRow: UUID?
    @State private var confirmingRemoval = false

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
            if known.configured { stick }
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

    private func add() {
        store.send(.addMapping(known.deviceType, id: UUID()))
    }

    /// Replaced by the Stick section in a later step.
    private var stick: some View {
        HStack {
            Text("Stick dead zone")
            Slider(value: Binding(
                get: { Double(known.deadZonePercent) },
                set: { store.send(.setDeadZone(known.deviceType, Int($0.rounded()))) }
            ), in: 0...100)
            .frame(maxWidth: 240)
            .accessibilityValue("\(known.deadZonePercent) percent")
            Text("\(known.deadZonePercent) %").monospacedDigit().frame(width: 44, alignment: .trailing)
        }
        .padding()
        .help("How far the stick must move before it counts as pressed. Raise it if the stick drifts.")
    }
}
