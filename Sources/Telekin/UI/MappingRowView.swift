import SwiftUI
import TelekinCore

/// One mapping: enabled switch, chain, arrow, action, status. Every change
/// happens here, in the row (menus, not popovers).
struct MappingRowView: View {
    let row: Mapping
    let settings: DeviceSettings
    let runtime: DeviceRuntime
    /// What applies now (`AppState.activeMappings(of:)`).
    let active: [Mapping]
    let isSelected: Bool
    var columns = RowColumns()
    /// The row whose action keys are being recorded (at most one).
    @Binding var keyRecordingRow: UUID?
    /// Modifiers chosen before a key (key_draft): an editing state of the row, never stored.
    @Binding var keyDrafts: [UUID: Set<KeyModifier>]
    /// Not observed: a row that observed the store re-evaluated on every controller press. It only sends
    /// events; `follow` comes in as a value.
    let store: Store
    let follow: Store.Follow?
    @State private var hovering = false
    @State private var highlighted = false
    @FocusState private var actionFocused: Bool

    private var showControls: Bool { hovering || isSelected }

    /// Hover controls keep their space and only fade in, so nothing shifts.
    private func hoverOnly<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        content().opacity(showControls ? 1 : 0).allowsHitTesting(showControls).accessibilityHidden(!showControls)
    }

    var body: some View {
        HStack(spacing: RowColumns.spacing) {
            Toggle("Enabled", isOn: Binding(get: { row.enabled }, set: { store.send(.setMappingEnabled(row.id, $0)) }))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .frame(width: RowColumns.switchWidth, alignment: .leading)
            chain.frame(width: columns.chain, alignment: .leading)
                .opacity(row.enabled ? 1 : 0.45)
            Image(systemName: "arrow.right").foregroundStyle(.tertiary).frame(width: RowColumns.arrowWidth)
            action.frame(width: columns.action, alignment: .leading)
                .opacity(row.enabled ? 1 : 0.45)
            trailing.frame(width: RowColumns.trailingWidth, alignment: .trailing)
        }
        .padding(.horizontal, RowColumns.padding)
        .padding(.vertical, 6)
        .frame(minHeight: 36)
        .background(rowBackground)
        .onHover { hovering = $0 }
        .onChange(of: follow) { _, follow in
            guard let follow, follow.rowID == row.id else { return }
            highlighted = true
            Task {
                try? await Task.sleep(for: .seconds(1))
                withAnimation(.easeOut(duration: 0.8)) { highlighted = false }
            }
            if follow.focusAction, row.action == nil { actionFocused = true }
        }
    }

    private var rowBackground: Color {
        if highlighted { return Color.accentColor.opacity(0.35) }
        if isSelected { return Color.accentColor.opacity(0.13) }
        return hovering ? Color.primary.opacity(0.05) : .clear
    }

    // MARK: chain

    private var chain: some View {
        HStack(spacing: 4) {
            ForEach(sortedModifiers, id: \.self) { modifier in
                Menu {
                    InputMenuItems(runtime: runtime, current: modifier.input, excluded: row.chain, allowFree: false, record: nil) { choice in
                        // The menu offers no free stick here.
                        setChain(modifiers: row.modifiers.subtracting([modifier]).union(choice.asModifier.map { [$0] } ?? []),
                                 input: row.input)
                    }
                    Divider()
                    Button("Remove") { setChain(modifiers: row.modifiers.subtracting([modifier]), input: row.input) }
                } label: {
                    Chip(input: modifier.input, on: runtime, dimmed: true)
                }
                .chipMenu()
                Text("+").foregroundStyle(.tertiary)
            }
            Menu {
                InputMenuItems(runtime: runtime, current: row.input, excluded: row.modifierInputs, allowFree: true,
                               record: { store.send(.startInputRecording(row.id)) }) { choice in
                    setChain(modifiers: row.modifiers.filter { $0.input != choice }, input: choice)
                }
            } label: {
                if let input = row.input {
                    Chip(input: input, on: runtime)
                } else {
                    Chip(text: "Choose Input", dashed: true)
                }
            }
            .chipMenu()
            if active.tapOnly(row), let input = row.input {
                Text("tap")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help("\(runtime.label(of: input).name) is a modifier in \(chainsUsing(input)). "
                          + "Only a short press triggers this; holding and dragging don't work.")
            }
            controls
        }
    }

    /// Hover controls: add a modifier, record the chain on the controller.
    private var controls: some View {
        hoverOnly {
            HStack(spacing: 4) {
            Menu {
                InputMenuItems(runtime: runtime, current: nil, excluded: row.chain, allowFree: false, record: nil) { choice in
                    setChain(modifiers: row.modifiers.union(choice.asModifier.map { [$0] } ?? []), input: row.input)
                }
            } label: {
                Chip(text: "", dashed: true, symbol: "plus")
            }
            .chipMenu()
            .help("Add a modifier: an input held before the input")
            Button {
                store.send(.startInputRecording(row.id))
            } label: {
                Image(systemName: "record.circle")
            }
            .buttonStyle(.borderless)
            .disabled(!runtime.connected)
            .help(runtime.connected ? "Record the chain: press it on the controller" : "Connect the controller to record a chain")
            .accessibilityLabel("Record on controller")
            }
        }
    }

    private var sortedModifiers: [Modifier] {
        TelekinCore.inputs(of: runtime.deviceType).compactMap(\.asModifier).filter(row.modifiers.contains)
    }

    private func setChain(modifiers: Set<Modifier>, input: Input?) {
        store.send(.setChain(row.id, modifiers: modifiers, input: input))
    }

    private func chainsUsing(_ input: Input) -> String {
        active.chainsUsingAsModifier(input).map(runtime.chainDescription).joined(separator: ", ")
    }

    // MARK: action

    private var action: some View {
        HStack(spacing: 6) {
            if let effect = row.action?.effect {
                Menu {
                    EffectMenuItems(current: effect, choose: assign)
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: effectSymbol(effect))
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                    }
                    .foregroundStyle(.secondary)
                }
                .chipMenu()
                if effect == .keyCombo { keys } else { Text(effectLabel(effect)) }
            } else {
                Menu {
                    EffectMenuItems(current: nil, choose: assign)
                } label: {
                    Chip(text: "Choose Action", dashed: true)
                }
                .chipMenu()
                // macOS buttons only take focus with full keyboard access, so ask for it.
                .focusable()
                .focused($actionFocused)
            }
        }
    }

    /// The keycaps, each its own menu; the "Choose Keys" placeholder or the draft
    /// with a dashed "Choose Key" keycap while there is no key; or the recorder field.
    @ViewBuilder
    private var keys: some View {
        if keyRecordingRow == row.id {
            KeyRecorderField(
                onRecord: { combo in
                    keyRecordingRow = nil
                    assignKeys(combo)
                },
                onCancel: { keyRecordingRow = nil })
            .fixedSize()
        } else {
            let combo = row.action?.keys
            let draft = keyDrafts[row.id] ?? []
            HStack(spacing: 3) {
                if let combo {
                    ForEach(KeyModifier.allCases.filter(combo.modifiers.contains), id: \.self) { modifier in
                        Menu {
                            ModifierMenuItems(current: modifier, taken: combo.modifiers, choose: { chosen in
                                var next = combo.modifiers
                                next.remove(modifier)
                                next.insert(chosen)
                                assignKeys(KeyCombo(modifiers: next, key: combo.key))
                            }, remove: { assignKeys(combo.toggling(modifier)) })
                        } label: { Keycap(text: modifier.symbol) }
                        .chipMenu()
                    }
                    Menu {
                        KeyMenuItems(combo: combo, record: { keyRecordingRow = row.id }) { assignKeys(combo.choosing($0)) }
                    } label: { Keycap(text: combo.keyCap) }
                    .chipMenu()
                } else if draft.isEmpty {
                    Menu {
                        KeyMenuItems(combo: nil, record: { keyRecordingRow = row.id }) {
                            assignKeys(KeyCombo(modifiers: [], key: $0))
                        }
                    } label: { Chip(text: "Choose Keys", dashed: true) }
                    .chipMenu()
                } else {
                    ForEach(KeyModifier.allCases.filter(draft.contains), id: \.self) { modifier in
                        Menu {
                            ModifierMenuItems(current: modifier, taken: draft, choose: { chosen in
                                var next = draft
                                next.remove(modifier)
                                next.insert(chosen)
                                keyDrafts[row.id] = next
                            }, remove: { keyDrafts[row.id] = draft.subtracting([modifier]) })
                        } label: { Keycap(text: modifier.symbol) }
                        .chipMenu()
                    }
                    Menu {
                        KeyMenuItems(combo: nil, record: { keyRecordingRow = row.id }) {
                            assignKeys(KeyCombo(modifiers: draft, key: $0))
                        }
                    } label: { Keycap(text: "Choose Key", dashed: true) }
                    .chipMenu()
                }
                hoverOnly {
                    HStack(spacing: 3) {
                        Menu {
                            ModifierMenuItems(current: nil, taken: combo?.modifiers ?? draft, choose: { chosen in
                                if let combo {
                                    assignKeys(combo.toggling(chosen))
                                } else {
                                    keyDrafts[row.id] = draft.union([chosen])
                                }
                            }, remove: nil)
                        } label: { Keycap(text: "+", dashed: true) }
                        .chipMenu()
                        .help("Add a modifier")
                        if combo != nil {
                            Button {
                                keyRecordingRow = row.id
                            } label: {
                                Image(systemName: "record.circle")
                            }
                            .buttonStyle(.borderless)
                            .help("Record keys: press the combination")
                            .accessibilityLabel("Record keys")
                        }
                    }
                }
            }
        }
    }

    /// Sets the combination; the draft is complete then.
    private func assignKeys(_ combo: KeyCombo) {
        keyDrafts[row.id] = nil
        store.send(.assignAction(row.id, Action(effect: .keyCombo, keys: combo)))
    }

    private func assign(_ effect: Effect) {
        let keys = effect == .keyCombo ? row.action?.keys : nil
        store.send(.assignAction(row.id, Action(effect: effect, keys: keys)))
        // Key Combination without keys: go straight to recording them.
        if effect == .keyCombo, keys == nil { keyRecordingRow = row.id }
    }

    // MARK: trailing

    @ViewBuilder
    private var trailing: some View {
        HStack(spacing: 4) {
            hoverOnly {
                Button {
                    store.send(.removeMapping(row.id))
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Delete this mapping")
                .accessibilityLabel("Delete mapping")
            }
            switch settings.status(of: row) {
            case .invalid:
                Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
                    .help("\(row.input.map { runtime.label(of: $0).name } ?? "Input") and \(row.action.map { effectLabel($0.effect) } ?? "action") don't fit together.")
                    .accessibilityLabel("Invalid")
            case .duplicate:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                    .help("Fires together with \(settings.duplicates(of: row).map(runtime.chainDescription).joined(separator: ", ")). "
                          + "All matching rows fire.")
                    .accessibilityLabel("Duplicate")
            case .incomplete, .ok:
                EmptyView()
            }
        }
    }
}

extension View {
    /// A menu that looks like its label (a chip, keycaps or a symbol): a plain
    /// button style keeps custom label views, which the borderless menu style flattens.
    func chipMenu(indicator: Bool = false) -> some View {
        menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(indicator ? .visible : .hidden)
            .fixedSize()
    }
}
