import SwiftUI
import TelekinCore

/// The mappings of a device type, one section per modifier set.
struct LayerList: View {
    let known: KnownDeviceType
    @ObservedObject var store: Store
    @Binding var selection: UUID?
    @Binding var keyRecordingRow: UUID?

    var body: some View {
        List(selection: $selection) {
            ForEach(known.layers) { layer in
                Section {
                    ForEach(layer.rows) { row in
                        MappingRowView(row: row, known: known, isSelected: selection == row.id,
                                       keyRecordingRow: $keyRecordingRow, store: store)
                            .tag(row.id)
                    }
                } header: {
                    LayerTitle(layer: layer)
                }
            }
        }
        .listStyle(.inset)
    }
}
