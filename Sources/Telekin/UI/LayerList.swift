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

/// The mappings of a device type, one card per modifier set. Under All Apps the general ones; in an app's view the
/// app's own on top and the general ones dimmed below them (`layers.scope`).
struct LayerList<Footer: View>: View {
    let settings: DeviceSettings
    let runtime: DeviceRuntime
    /// The app whose view this is (bundle identifier); nil under All Apps.
    let scope: String?
    let apps: [KnownApp]
    /// The row being dragged onto the scope bar.
    @Binding var dragged: Mapping?
    /// The part of the list a dragged row is over, highlighted (`row.drag.list_targets.highlight`).
    @Binding var listTarget: ListArea?
    /// A drop on a list area: the row's id, the target scope, and whether it copies (the scope bar's handler).
    let drop: (UUID?, Mapping?, String?, Bool) -> Void
    /// Moves (false) or copies (true) a row to an app or to All Apps (nil), asking first on a conflict.
    let place: (Mapping, String?, Bool) -> Void
    /// Previews only: the row drawn as hovered.
    var previewHover: UUID?
    @ObservedObject var store: Store
    @Binding var selection: UUID?
    @Binding var keyRecordingRow: UUID?
    @Binding var keyDrafts: [UUID: Set<KeyModifier>]
    @FocusState private var focused: Bool
    @State private var frames = ListFrames()
    /// The page's own blocks, scrolling with the layers: under All Apps below the last card, in an app's view below
    /// the app's layers and above the general ones.
    @ViewBuilder let footer: Footer

    var body: some View {
        sized { columns in
            ScrollViewReader { proxy in
                ScrollView {
                    // Lazy: only the rows on screen are built, so opening and switching pages cost the same
                    // for 12 rows or 100 (measured: 110 -> 40 ms to switch at 12 rows, 960 -> 50 ms at 100).
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if let scope {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                if settings.mappings(forApp: scope).isEmpty { AppHint(name: appName(scope), includesGeneral: includesGeneral) }
                                ForEach(shownLayers) { layer in
                                    title(layer)
                                    card(layer, columns, general: nil)
                                }
                            }
                            .dropArea(.app, scope: scope, includesGeneral: includesGeneral, dragged: dragged, highlighted: $listTarget, drop: drop)
                            // The app's own blocks end here, above the "All Apps" heading (extra_modifiers.place).
                            footer
                            LazyVStack(alignment: .leading, spacing: 0) {
                                // Always there, with its switch: while the app leaves the general ones out it is the only way back.
                                generalHeader(scope)
                                // Ids of their own: the app's layers above have the same modifier sets.
                                if includesGeneral {
                                    ForEach(settings.layers, id: \.generalID) { layer in
                                        title(layer)
                                        card(layer, columns, general: scope)
                                    }
                                }
                            }
                            .dropArea(.allApps, scope: scope, includesGeneral: includesGeneral, dragged: dragged, highlighted: $listTarget, drop: drop)
                        } else {
                            ForEach(shownLayers) { layer in
                                title(layer)
                                card(layer, columns, general: nil)
                            }
                            footer
                        }
                    }
                    .padding(.horizontal, pagePadding)
                    .padding(.bottom, 14)
                    // One identity per scope: both scopes have layers with the same ids (same modifier sets), and
                    // the lazy stack kept the app's rows under All Apps after a scope change (only_its_own_scope).
                    .id(scope)
                }
                .background(RowAnchor(frames: frames))
                .onChange(of: store.follow) { _, follow in
                    // A row of another scope (a copy into another app) is not shown: never select it unseen.
                    guard let follow, shownRow(follow.rowID) != nil else { return }
                    selection = follow.rowID
                    // After the new row has been laid out: a row that is fully visible stays where it is and nothing
                    // scrolls. One that is cut off, or not built yet (it sits in a lazy card, which the scroll view
                    // cannot look into), is scrolled to: first bring the layer (a direct child of the lazy stack) on
                    // screen so its rows get built, then centre the row.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        let seen = frames.extents(of: follow.rowID)
                        guard rowNeedsScroll(row: seen.row, viewport: seen.viewport) else { return }
                        if let layer = store.known(settings.deviceType)?.settings?.layers(forApp: scope).first(where: { $0.rows.contains { $0.id == follow.rowID } }) {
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
        .onDeleteCommand { selection.flatMap(shownRow).map { store.send(.removeMapping($0.id)) } }
        .onKeyPress(.space) {
            guard let id = selection, let row = shownRow(id) else { return .ignored }
            store.send(.setMappingEnabled(id, !row.enabled))
            return .handled
        }
    }

    /// Measures the width for the columns.
    private func sized<Content: View>(@ViewBuilder _ content: @escaping (RowColumns) -> Content) -> some View {
        GeometryReader { content(columns(for: $0.size.width)) }
    }

    /// The layers of the shown scope's own rows.
    private var shownLayers: [Layer] { settings.layers(forApp: scope) }

    /// A row of the shown scope's own (editable) rows.
    private func shownRow(_ id: UUID) -> Mapping? { settings.mappings(forApp: scope).first { $0.id == id } }

    private var includesGeneral: Bool { store.state.includesGeneral(scope, on: settings.deviceType) }

    /// The heading "All Apps" in an app's view; the switch in the rows' enabled column belongs to the app, not to
    /// All Apps (`layers.scope.app.general.include`): the heading text is its label.
    private func generalHeader(_ app: String) -> some View {
        HStack(spacing: RowColumns.spacing) {
            Toggle("All Apps", isOn: Binding(get: { includesGeneral }, set: { store.send(.setIncludeGeneral(settings.deviceType, bundleID: app, include: $0)) }))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .frame(width: RowColumns.switchWidth, alignment: .leading)
            Text("All Apps").font(.system(size: 13, weight: .semibold))
        }
        .padding(.init(top: 26, leading: RowColumns.padding, bottom: 0, trailing: 0))
        .accessibilityElement(children: .combine)
    }

    private func appName(_ id: String) -> String { apps.first { $0.bundleID == id }?.shownName() ?? id }

    private func title(_ layer: Layer) -> some View {
        LayerTitle(layer: layer, runtime: runtime)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.init(top: 16, leading: 6, bottom: 6, trailing: 0))
    }

    /// `general`: the app whose view shows these general rows, dimmed and not edited.
    private func card(_ layer: Layer, _ columns: RowColumns, general app: String?) -> some View {
        LazyVStack(spacing: 0) {
            if layer.rows.isEmpty, let modifier = layer.modifiers.first {
                // An extra modifier without mappings of its own (layers.extra_modifier_layer).
                Text("No mappings. Telekin does nothing while \(runtime.label(of: modifier.input).name) is held.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .opacity(app == nil ? 1 : 0.5)
            }
            ForEach(Array(layer.rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Divider() }
                if let app {
                    MappingRowView(row: row, settings: settings, runtime: runtime, isSelected: false, columns: columns,
                                   keyRecordingRow: $keyRecordingRow, keyDrafts: $keyDrafts, store: store, follow: nil,
                                   general: generalInApp(row, app), previewHover: previewHover == row.id)
                        .contentShape(Rectangle())
                        .onDrag { drag(row) }
                } else {
                    MappingRowView(row: row, settings: settings, runtime: runtime, isSelected: selection == row.id, columns: columns,
                                   keyRecordingRow: $keyRecordingRow, keyDrafts: $keyDrafts, store: store, follow: store.follow,
                                   previewHover: previewHover == row.id)
                        .id(row.id)
                        .background(RowAnchor(frames: frames, row: row.id) { select(row.id) })
                        .contentShape(Rectangle())
                        .onTapGesture { select(row.id) }
                        .contextMenu { contextMenu(row) }
                        .onDrag { drag(row) }
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator, lineWidth: 0.5))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func select(_ id: UUID) {
        selection = id
        focused = true
    }

    /// The Core describes the menu (`DeviceRuntime.rowMenu`); this only turns it into controls.
    @ViewBuilder
    private func contextMenu(_ row: Mapping) -> some View {
        ForEach(Array(runtime.rowMenu(for: row, apps: apps).entries.enumerated()), id: \.offset) { _, entry in
            switch entry {
            case let .item(item): menuButton(item, row)
            case let .submenu(title, items):
                Menu(title) { ForEach(Array(items.enumerated()), id: \.offset) { _, item in menuButton(item, row) } }
            case .divider: Divider()
            }
        }
    }

    private func menuButton(_ item: RowMenuItem, _ row: Mapping) -> some View {
        Button(item.title, role: item.action == .delete ? .destructive : nil) { perform(item.action, on: row) }
            .disabled(!item.enabled)
    }

    private func perform(_ action: RowMenuAction, on row: Mapping) {
        if let event = action.event(for: row.id, newID: UUID()) { return store.send(event) }
        switch action {
        case .recordKeyboard: keyRecordingRow = row.id
        case let .move(target): place(row, target, false)
        case let .copy(target): place(row, target, true)
        case .recordController, .setEnabled, .duplicate, .delete: break
        }
    }

    private func generalInApp(_ row: Mapping, _ app: String) -> GeneralInApp {
        let replacing = settings.chainMeaning(of: row, scope: app).replacedBy.first
        return GeneralInApp(app: app, appName: appName(app),
                            replacedBy: replacing.map { "\(runtime.chainDescription($0)) → \(actionDescription($0))" },
                            override: { place(row, app, true) })
    }

    private func actionDescription(_ row: Mapping) -> String {
        guard let action = row.action else { return "No Action" }
        return action.effect == .keyCombo ? action.keys.map { $0.caps.joined() } ?? "No Keys" : effectLabel(action.effect)
    }

    /// The system's own drag image and pointer; only the id travels, and only inside Telekin.
    private func drag(_ row: Mapping) -> NSItemProvider {
        dragged = row
        let provider = NSItemProvider()
        provider.registerDataRepresentation(for: .mappingRow, visibility: .ownProcess) { done in
            done(Data(row.id.uuidString.utf8), nil)
            return nil
        }
        return provider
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
            if settings.tapOnly(row, generalCounts: store.state.includesGeneral(row.forApp, on: settings.deviceType)) { width += 30 }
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

extension View {
    /// One part of the list takes a dragged row (`row.drag.list_targets`) with the scope bar's rules; the whole area is
    /// outlined while the pointer is over it, never a row inside it.
    fileprivate func dropArea(_ area: ListArea, scope: String, includesGeneral: Bool, dragged: Mapping?,
                              highlighted: Binding<ListArea?>, drop: @escaping (UUID?, Mapping?, String?, Bool) -> Void) -> some View {
        let target = ScopeTarget(area.target(inScope: scope))
        let isOver = highlighted.wrappedValue == area
        return self
            // One element, on top: the cards are opaque and full width, so a fill behind them would be hidden and an
            // outline behind them would show only between them. The fill is translucent, the rows stay readable.
            .overlay {
                if isOver {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.accentColor.opacity(0.15))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: 1.5))
                        .allowsHitTesting(false)
                }
            }
            .onDrop(of: [.mappingRow], delegate: ScopeDrop(
                target: target, dragged: dragged,
                accepts: { area.accepts($0, inScope: scope, includesGeneral: includesGeneral) },
                highlighted: Binding(get: { highlighted.wrappedValue == area },
                                     set: { if $0 { highlighted.wrappedValue = area } else if highlighted.wrappedValue == area { highlighted.wrappedValue = nil } }),
                drop: drop))
    }
}
