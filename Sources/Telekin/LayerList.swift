import SwiftUI
import TelekinCore

/// The widths of the two flexible columns, the same in every card so rows line
/// up across layers (the mockup's 1fr : 1.15fr).
struct RowColumns {
    var chain: CGFloat = 380
    var action: CGFloat = 270

    static let switchWidth: CGFloat = 34
    static let arrowWidth: CGFloat = 22
    static let trailingWidth: CGFloat = 52
    static let spacing: CGFloat = 6
    static let padding: CGFloat = 10
}

private let pagePadding: CGFloat = 18

/// The mappings of a device type, one card per modifier set.
struct LayerList<Footer: View>: View {
    let known: KnownDeviceType
    @ObservedObject var store: Store
    @Binding var selection: UUID?
    @Binding var keyRecordingRow: UUID?
    @Binding var keyDrafts: [UUID: Set<KeyModifier>]
    @FocusState private var focused: Bool
    /// Below the last card, scrolling with the layers.
    @ViewBuilder let footer: Footer

    var body: some View {
        GeometryReader { geometry in
            let columns = columns(for: geometry.size.width)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(known.layers) { layer in
                            LayerTitle(layer: layer)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.init(top: 16, leading: 6, bottom: 6, trailing: 0))
                            card(layer, columns)
                        }
                        footer
                    }
                    .padding(.horizontal, pagePadding)
                    .padding(.bottom, 14)
                }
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
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onDeleteCommand { selection.map { store.send(.removeMapping($0)) } }
        .onKeyPress(.space) {
            guard let id = selection, let row = known.mappings.first(where: { $0.id == id }) else { return .ignored }
            store.send(.setMappingEnabled(id, !row.enabled))
            return .handled
        }
    }

    private func card(_ layer: Layer, _ columns: RowColumns) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(layer.rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Divider() }
                MappingRowView(row: row, known: known, isSelected: selection == row.id, columns: columns,
                               keyRecordingRow: $keyRecordingRow, keyDrafts: $keyDrafts, store: store)
                    .id(row.id)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selection = row.id
                        focused = true
                    }
                    .contextMenu { contextMenu(row) }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator, lineWidth: 0.5))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private func contextMenu(_ row: Mapping) -> some View {
        Button("Record on Controller…") { store.send(.startInputRecording(row.id)) }
            .disabled(!known.connected)
        Button("Record Keys…") { keyRecordingRow = row.id }
            .disabled(row.action?.effect != .keyCombo)
        Button(row.enabled ? "Disable" : "Enable") { store.send(.setMappingEnabled(row.id, !row.enabled)) }
        Divider()
        Button("Delete", role: .destructive) { store.send(.removeMapping(row.id)) }
    }

    /// The free width is shared 1 : 1.15 between chain and action, but never
    /// less than the longest chain (plus room for the hover controls) needs.
    private func columns(for width: CGFloat) -> RowColumns {
        let fixed = RowColumns.switchWidth + RowColumns.arrowWidth + RowColumns.trailingWidth
            + 4 * RowColumns.spacing + 2 * RowColumns.padding + 2 * pagePadding
        let free = max(0, width - fixed)
        var columns = RowColumns()
        columns.chain = max(minimumChainWidth, free / 2.15)
        columns.action = max(RowColumns().action - 20, free - columns.chain)
        return columns
    }

    private var minimumChainWidth: CGFloat {
        var longest: CGFloat = 0
        for row in known.mappings {
            var width = Self.chipWidth(row.input?.displayName ?? "Choose Input")
            for modifier in row.modifiers { width += Self.chipWidth(modifier.displayName) + 16 }
            if known.tapOnly(row) { width += 30 }
            longest = max(longest, width)
        }
        return longest + 70
    }

    private static func chipWidth(_ text: String) -> CGFloat { CGFloat(text.count) * 7.5 + 24 }
}
