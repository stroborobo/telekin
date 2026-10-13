import SwiftUI
import TelekinCore

/// One mapping: enabled switch, chain, arrow, action, status. Every change
/// happens here, in the row (menus, not popovers).
struct MappingRowView: View {
    let row: Mapping
    let known: KnownDeviceType
    let isSelected: Bool
    @ObservedObject var store: Store
    @State private var hovering = false

    private var showControls: Bool { hovering || isSelected }

    var body: some View {
        HStack(spacing: 10) {
            Toggle("Enabled", isOn: Binding(get: { row.enabled }, set: { store.send(.setMappingEnabled(row.id, $0)) }))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
            chain
            Image(systemName: "arrow.right").foregroundStyle(.tertiary)
            action
            Spacer(minLength: 8)
            trailing.frame(width: 44, alignment: .trailing)
        }
        .padding(.vertical, 3)
        .onHover { hovering = $0 }
    }

    // MARK: chain

    private var chain: some View {
        HStack(spacing: 4) {
            ForEach(sortedModifiers, id: \.self) { modifier in
                Menu {
                    InputMenuItems(known: known, current: modifier, excluded: row.chain, allowFree: false, record: nil) { choice in
                        setChain(modifiers: row.modifiers.subtracting([modifier]).union([choice]), input: row.input)
                    }
                    Divider()
                    Button("Remove") { setChain(modifiers: row.modifiers.subtracting([modifier]), input: row.input) }
                } label: {
                    Chip(text: modifier.name, dimmed: true)
                }
                .chipMenu()
                Text("+").foregroundStyle(.tertiary)
            }
            Menu {
                InputMenuItems(known: known, current: row.input, excluded: row.modifiers, allowFree: true,
                               record: { store.send(.startInputRecording(row.id)) }) { choice in
                    setChain(modifiers: row.modifiers.subtracting([choice]), input: choice)
                }
            } label: {
                Chip(text: row.input?.name ?? "Choose Input", dashed: row.input == nil)
            }
            .chipMenu()
            if known.tapOnly(row), let input = row.input {
                Text("tap")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help("\(input.name) is a modifier in \(chainsUsing(input)). "
                          + "Only a short press triggers this; holding and dragging don't work.")
            }
            controls
        }
    }

    /// Hover controls: add a modifier, record the chain on the controller.
    @ViewBuilder
    private var controls: some View {
        if showControls {
            Menu {
                InputMenuItems(known: known, current: nil, excluded: row.chain, allowFree: false, record: nil) { choice in
                    setChain(modifiers: row.modifiers.union([choice]), input: row.input)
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
            .disabled(!known.connected)
            .help(known.connected ? "Record the chain: press it on the controller" : "Connect the controller to record a chain")
            .accessibilityLabel("Record on controller")
        }
    }

    private var sortedModifiers: [Input] {
        (JoyConLayout.forDeviceType(known.deviceType)?.inputs ?? []).filter(row.modifiers.contains)
    }

    private func setChain(modifiers: Set<Input>, input: Input?) {
        store.send(.setChain(row.id, modifiers: modifiers, input: input))
    }

    private func chainsUsing(_ input: Input) -> String {
        known.chainsUsingAsModifier(input).map(known.chainDescription).joined(separator: ", ")
    }

    // MARK: action

    private var action: some View {
        HStack(spacing: 6) {
            if let effect = row.action?.effect {
                Menu {
                    EffectMenuItems(current: effect, choose: assign)
                } label: {
                    Image(systemName: effectSymbol(effect))
                }
                .chipMenu(indicator: true)
                if effect == .keyCombo {
                    KeyRecorder(combo: row.action?.keys) { combo in
                        store.send(.assignAction(row.id, Action(effect: .keyCombo, keys: combo)))
                    }
                } else {
                    Text(effectLabel(effect))
                }
            } else {
                Menu {
                    EffectMenuItems(current: nil, choose: assign)
                } label: {
                    Chip(text: "Choose Action", dashed: true)
                }
                .chipMenu()
            }
        }
    }

    private func assign(_ effect: Effect) {
        store.send(.assignAction(row.id, Action(effect: effect, keys: effect == .keyCombo ? row.action?.keys : nil)))
    }

    // MARK: trailing

    @ViewBuilder
    private var trailing: some View {
        HStack(spacing: 4) {
            if showControls {
                Button {
                    store.send(.removeMapping(row.id))
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Delete this mapping")
                .accessibilityLabel("Delete mapping")
            }
            switch known.status(of: row) {
            case .invalid:
                Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
                    .help("\(row.input?.name ?? "Input") and \(row.action.map { effectLabel($0.effect) } ?? "action") don't fit together.")
                    .accessibilityLabel("Invalid")
            case .duplicate:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                    .help("Fires together with \(known.duplicates(of: row).map(known.chainDescription).joined(separator: ", ")). "
                          + "All matching rows fire.")
                    .accessibilityLabel("Duplicate")
            case .incomplete, .ok:
                EmptyView()
            }
        }
    }
}

extension View {
    /// A borderless menu that looks like its label (a chip or a symbol).
    func chipMenu(indicator: Bool = false) -> some View {
        menuStyle(.borderlessButton)
            .menuIndicator(indicator ? .visible : .hidden)
            .fixedSize()
    }
}
