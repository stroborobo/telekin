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
    let settings: DeviceSettings
    let runtime: DeviceRuntime
    /// What applies now (`AppState.activeMappings(of:)`).
    let active: [Mapping]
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
                    // Lazy: only the rows on screen are built, so opening and switching pages cost the same
                    // for 12 rows or 100 (measured: 110 -> 40 ms to switch at 12 rows, 960 -> 50 ms at 100).
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(settings.layers) { layer in
                            LayerTitle(layer: layer, runtime: runtime)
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
                    // After the new row has been laid out. The rows sit in lazy cards, which the scroll view
                    // cannot look into: first bring the layer (a direct child of the lazy stack) on screen so
                    // its rows get built, then centre the row.
                    DispatchQueue.main.async {
                        if let layer = store.known(settings.deviceType)?.settings?.layers.first(where: { $0.rows.contains { $0.id == follow.rowID } }) {
                            proxy.scrollTo(layer.id, anchor: .top)
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            withAnimation { proxy.scrollTo(follow.rowID, anchor: .center) }
                        }
                    }
                }
            }
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onDeleteCommand { selection.map { store.send(.removeMapping($0)) } }
        .onKeyPress(.space) {
            guard let id = selection, let row = settings.mappings.first(where: { $0.id == id }) else { return .ignored }
            store.send(.setMappingEnabled(id, !row.enabled))
            return .handled
        }
    }

    private func card(_ layer: Layer, _ columns: RowColumns) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(layer.rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Divider() }
                MappingRowView(row: row, settings: settings, runtime: runtime, active: active, isSelected: selection == row.id, columns: columns,
                               keyRecordingRow: $keyRecordingRow, keyDrafts: $keyDrafts, store: store, follow: store.follow)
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
            .disabled(!runtime.connected)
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
        // The row never gets wider than the window: when the longest chain doesn't fit next to the least the
        // action needs, the chain takes what is left (a wider row was centred and clipped on both sides).
        let minimumAction = RowColumns().action - 20
        columns.chain = min(max(minimumChainWidth, free / 2.15), max(free - minimumAction, 0))
        columns.action = max(free - columns.chain, 0)
        return columns
    }

    private var minimumChainWidth: CGFloat {
        var longest: CGFloat = 0
        for row in settings.mappings {
            var width = row.input.map(chipWidth) ?? Self.textChipWidth("Choose Input")
            for modifier in row.modifiers { width += chipWidth(modifier.input) + 16 }
            if active.tapOnly(row) { width += 30 }
            longest = max(longest, width)
        }
        return longest + 70
    }

    private func chipWidth(_ input: Input) -> CGFloat {
        let label = runtime.label(of: input)
        return label.symbol == nil ? Self.textChipWidth(label.name) : 32
    }

    private static func textChipWidth(_ text: String) -> CGFloat { CGFloat(text.count) * 7.5 + 24 }
}
