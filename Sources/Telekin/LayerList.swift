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

    /// One chain column width for every row of the device, from the longest
    /// chain (modifiers, input, tap badge) plus room for the hover controls.
    private var chainWidth: CGFloat {
        var longest: CGFloat = 0
        for row in known.mappings {
            var width = Self.chipWidth(row.input?.name ?? "Choose Input")
            for modifier in row.modifiers { width += Self.chipWidth(modifier.name) + 16 }
            if known.tapOnly(row) { width += 30 }
            longest = max(longest, width)
        }
        return longest + 90
    }

    private static func chipWidth(_ text: String) -> CGFloat { CGFloat(text.count) * 7.5 + 24 }

    private var list: some View {
        List(selection: $selection) {
            ForEach(known.layers) { layer in
                Section {
                    ForEach(layer.rows) { row in
                        MappingRowView(row: row, known: known, isSelected: selection == row.id, chainWidth: chainWidth,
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
