import SwiftUI
import TelekinCore

/// A general mapping shown in an app's view: dimmed and not edited there (`layers.scope.app.general`).
struct GeneralInApp {
    let app: String
    let appName: String
    /// The app's row that replaces it there ("ZR + A → ⌘↩"); nil while none does.
    let replacedBy: String?
    let override: () -> Void
}

/// One mapping: enabled switch, chain, arrow, action, status. Every change
/// happens here, in the row (menus, not popovers).
struct MappingRowView: View {
    let row: Mapping
    let settings: DeviceSettings
    let runtime: DeviceRuntime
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
    /// Set for a general row in an app's view: it offers only Override (or shows Replaced) and being dragged.
    var general: GeneralInApp?
    /// Previews only: draws the row as hovered.
    var previewHover = false
    @State private var highlighted = false
    @FocusState private var actionFocused: Bool

    /// Off rows fade; a general row in an app's view is dimmed, further when replaced there.
    private var dimming: Double {
        let base = general == nil ? 1 : general?.replacedBy == nil ? 0.5 : 0.25
        return row.enabled ? base : base * 0.45
    }

    /// Hover controls keep their space and only fade in, so nothing shifts.
    private func hoverOnly<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        HoverReveal(editable: general == nil, selected: isSelected, content: content())
    }

    @ViewBuilder private var enabledSwitch: some View {
        if HoverVariants.switchControl {
            Toggle("Enabled", isOn: Binding(get: { row.enabled }, set: { store.send(.setMappingEnabled(row.id, $0)) }))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        } else {
            // Measuring variant: a plain shape of the mini switch's size.
            Capsule().fill(row.enabled ? Color.accentColor : Color.secondary.opacity(0.4)).frame(width: 26, height: 15)
        }
    }

    var body: some View {
        #if DEBUG
        let _ = { RowProbe.bodies += 1 }()
        #endif
        HStack(spacing: RowColumns.spacing) {
            enabledSwitch
                .allowsHitTesting(general == nil)
                .opacity(general == nil ? 1 : dimming / (row.enabled ? 1 : 0.45))
                .frame(width: RowColumns.switchWidth, alignment: .leading)
            // Not edited here: shown with their values, dimmed, and taking no clicks (not disabled, which would dim
            // the controls but not the texts beside them).
            chain.frame(width: columns.chain, alignment: .leading)
                .allowsHitTesting(general == nil)
                .opacity(dimming)
            Image(systemName: "arrow.right").foregroundStyle(.tertiary).frame(width: RowColumns.arrowWidth)
            action.frame(width: columns.action, alignment: .leading)
                .allowsHitTesting(general == nil)
                .opacity(dimming)
            trailing.frame(width: RowColumns.trailingWidth, alignment: .trailing)
        }
        .padding(.horizontal, RowColumns.padding)
        .padding(.vertical, 6)
        .frame(minHeight: 36)
        .modifier(HoverTracking(row: row.id, preview: previewHover, tint: rowTint))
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

    /// The background that wins over the hover tint; nil while neither applies.
    private var rowTint: Color? {
        if highlighted { return Color.accentColor.opacity(0.35) }
        if isSelected { return Color.accentColor.opacity(0.13) }
        return nil
    }

    // MARK: chain

    private var chain: some View {
        HStack(spacing: 4) {
            ForEach(sortedModifiers, id: \.self) { modifier in
                Menu {
                    InputMenuItems(runtime: runtime, current: modifier.input, excluded: row.chain, allowStick: false, record: nil) { choice in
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
                InputMenuItems(runtime: runtime, current: row.input, excluded: row.modifierInputs, allowStick: true,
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
            if settings.tapOnly(row, shownFor: general?.app), let input = row.input {
                Text("tap")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .rowHelp(tapHelp(input))
            }
            controls
        }
    }

    /// Hover controls: add a modifier, record the chain on the controller.
    private var controls: some View {
        hoverOnly {
            HStack(spacing: 4) {
            Menu {
                InputMenuItems(runtime: runtime, current: nil, excluded: row.chain, allowStick: false, record: nil) { choice in
                    setChain(modifiers: row.modifiers.union(choice.asModifier.map { [$0] } ?? []), input: row.input)
                }
            } label: {
                Chip(text: "", dashed: true, symbol: "plus")
            }
            .chipMenu()
            .rowHelp("Add a modifier: an input held before the input")
            Button {
                store.send(.startInputRecording(row.id))
            } label: {
                Image(systemName: "record.circle")
            }
            .buttonStyle(.borderless)
            .disabled(!runtime.connected)
            .rowHelp(runtime.connected ? "Record the chain: press it on the controller" : "Connect the controller to record a chain")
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

    /// Why the row fires on a tap only: the chains that hold its input as a modifier, or that it is an extra modifier.
    private func tapHelp(_ input: Input) -> String {
        let name = runtime.label(of: input).name
        let chains = chainsUsing(input)
        return (chains.isEmpty ? "\(name) is an additional modifier. " : "\(name) is a modifier in \(chains). ")
            + "Only a short press triggers this; holding and dragging don't work."
    }

    private func chainsUsing(_ input: Input) -> String {
        settings.chainsUsingAsModifier(input, seenBy: row, shownFor: general?.app).map(runtime.chainDescription).joined(separator: ", ")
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
                        .rowHelp("Add a modifier")
                        if combo != nil {
                            Button {
                                keyRecordingRow = row.id
                            } label: {
                                Image(systemName: "record.circle")
                            }
                            .buttonStyle(.borderless)
                            .rowHelp("Record keys: press the combination")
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
        if let general { generalTrailing(general) } else { ownTrailing }
    }

    /// Override while hovered, or the muted "Replaced", always shown, in the same place.
    @ViewBuilder
    private func generalTrailing(_ general: GeneralInApp) -> some View {
        if let replacedBy = general.replacedBy {
            Text("Replaced")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .fixedSize()
                .rowHelp("Replaced in \(general.appName) by \(replacedBy).")
        } else {
            HoverReveal(editable: true, selected: false, content: Button("Override", action: general.override)
                .buttonStyle(.link)
                .font(.system(size: 12))
                .fixedSize())
                .rowHelp("Copy to \(general.appName) and change it there. Other apps keep this mapping.")
        }
    }

    private var ownTrailing: some View {
        HStack(spacing: 4) {
            hoverOnly {
                Button {
                    store.send(.removeMapping(row.id))
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .rowHelp("Delete this mapping")
                .accessibilityLabel("Delete mapping")
            }
            switch settings.status(of: row) {
            case .invalid:
                Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
                    .rowHelp("\(row.input.map { runtime.label(of: $0).name } ?? "Input") and \(row.action.map { effectLabel($0.effect) } ?? "action") don't fit together.")
                    .accessibilityLabel("Invalid")
            case .duplicate:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                    .rowHelp("Fires together with \(settings.chainMeaning(of: row, scope: row.forApp).duplicates.map(runtime.chainDescription).joined(separator: ", ")). "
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

private struct RowHoveringKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// The pointer is over the row. Only `HoverReveal` reads it.
    fileprivate var rowHovering: Bool {
        get { self[RowHoveringKey.self] }
        set { self[RowHoveringKey.self] = newValue }
    }
}

/// Holds the row's hover state apart from the row: a hover change evaluates this modifier, the background and the
/// `HoverReveal`s, not `MappingRowView.body` (measured on 1.5.0: one row body per change, ~30-40 % CPU while the
/// pointer moved over the rows, because each body rebuilds the row's menus). `tint` (highlight, selection) wins
/// over the hover tint.
private struct HoverTracking: ViewModifier {
    let row: UUID
    let preview: Bool
    let tint: Color?
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .environment(\.rowHovering, hovering || preview)
            .background(tint ?? (hovering || preview ? Color.primary.opacity(0.05) : .clear))
            .onHover { on in
                hovering = on
                #if DEBUG
                RowProbe.pointerHovers += 1
                RowProbe.hoverLog.append((row, on))
                #endif
            }
            #if DEBUG
            // The pointer probe finds the rows by their frames (window coordinates, top left origin).
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { RowProbe.frames[row] = $0 }
            #endif
            #if DEBUG
            .onReceive(NotificationCenter.default.publisher(for: RowProbe.hover)) { note in
                if note.object as? UUID == row { hovering = note.userInfo?["on"] as? Bool ?? false }
            }
            #endif
    }
}

/// A control that keeps its space and fades in while the pointer is over the row (or, for a selected editable row,
/// always). The only view that reads the row's hover state.
private struct HoverReveal<Content: View>: View {
    @Environment(\.rowHovering) private var hovering
    let editable: Bool
    let selected: Bool
    let content: Content

    var body: some View {
        let shown = editable && (hovering || selected)
        content.opacity(shown ? 1 : 0).allowsHitTesting(shown).accessibilityHidden(!shown)
    }
}

#if DEBUG
/// Counts the evaluations of `MappingRowView.body`, for the hover probe (`Tests/TelekinTests/HoverProbeTests.swift`).
enum RowProbe {
    nonisolated(unsafe) static var bodies = 0
    /// Calls of the rows' `onHover` (SwiftUI's own, not the stand-in notification): what tells a harness that real
    /// pointer events reached SwiftUI's tracking.
    nonisolated(unsafe) static var pointerHovers = 0
    /// The rows' frames, for the pointer probe.
    nonisolated(unsafe) static var frames: [UUID: CGRect] = [:]
    /// Every `onHover` call in order (row, entered), so the pointer probe can tell flicker from one enter and exit.
    nonisolated(unsafe) static var hoverLog: [(row: UUID, on: Bool)] = []
    /// Stands in for the pointer entering or leaving a row: AppKit hover can't be driven from a test.
    static let hover = Notification.Name("telekin.probe.rowHover")
}
#endif
