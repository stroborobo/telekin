import SwiftUI
import TelekinCore

/// The mappings of a device type, one section per modifier set.
struct LayerList: View {
    let known: KnownDeviceType
    @ObservedObject var store: Store
    @Binding var selection: UUID?
    @Binding var keyRecordingRow: UUID?

    var body: some View {
        ScrollViewReader { proxy in
            list
                .onChange(of: store.follow) { _, follow in
                    guard let follow else { return }
                    selection = follow.rowID
                    // After the new row has been laid out.
                    DispatchQueue.main.async {
                        withAnimation { proxy.scrollTo(follow.rowID, anchor: .center) }
                    }
                }
        }
    }

    private var list: some View {
        List(selection: $selection) {
            ForEach(known.layers) { layer in
                Section {
                    ForEach(layer.rows) { row in
                        MappingRowView(row: row, known: known, isSelected: selection == row.id,
                                       keyRecordingRow: $keyRecordingRow, store: store)
                            .tag(row.id)
                            .id(row.id)
                    }
                } header: {
                    LayerTitle(layer: layer)
                }
            }
        }
        .listStyle(.inset)
        .onDeleteCommand { selection.map { store.send(.removeMapping($0)) } }
        .onKeyPress(.space) {
            guard let id = selection, let row = known.mappings.first(where: { $0.id == id }) else { return .ignored }
            store.send(.setMappingEnabled(id, !row.enabled))
            return .handled
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let id = ids.first, let row = known.mappings.first(where: { $0.id == id }) {
                Button("Record on Controller…") { store.send(.startInputRecording(id)) }
                    .disabled(!known.connected)
                Button("Record Keys…") { keyRecordingRow = id }
                    .disabled(row.action?.effect != .keyCombo)
                Button(row.enabled ? "Disable" : "Enable") { store.send(.setMappingEnabled(id, !row.enabled)) }
                Divider()
                Button("Delete", role: .destructive) { store.send(.removeMapping(id)) }
            }
        }
    }
}
