import SwiftUI
import TelekinCore

struct DeviceDetail: View {
    let known: KnownDeviceType
    @ObservedObject var store: Store
    @State private var confirmingRemoval = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !store.state.permissionGranted { PermissionBanner() }
            HStack {
                Spacer()
                if known.configured {
                    Button("Remove Device…") { confirmingRemoval = true }
                        .confirmationDialog("Remove \(known.deviceType.name) and all its mappings?",
                                            isPresented: $confirmingRemoval) {
                            Button("Remove \(known.mappings.count) Mappings", role: .destructive) {
                                store.send(.removeDeviceType(known.deviceType))
                            }
                        }
                }
            }
            if known.configured {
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
                .help("How far the stick must move before it counts as pressed. Raise it if the stick drifts.")
            }
            if known.mappings.isEmpty {
                Text("No mappings yet.").foregroundStyle(.secondary)
            }
            // A plain stack, not a List: List rows (a table) swallow clicks on
            // the key recorder, which is not an NSControl.
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(known.mappings) { row in
                        MappingRow(row: row, status: known.status(of: row), known: known, store: store)
                    }
                }
            }
            Button("Add Mapping") { store.send(.addMapping(known.deviceType, id: UUID())) }
        }
        .padding()
        .navigationTitle(known.deviceType.name)
        .navigationSubtitle(known.connected ? "Connected" : "Not Connected")
    }
}

struct MappingRow: View {
    let row: Mapping
    let status: MappingStatus
    let known: KnownDeviceType
    @ObservedObject var store: Store

    var body: some View {
        // Top-aligned, so a row with stacked modifiers keeps its controls on
        // the first line.
        HStack(alignment: .top, spacing: 12) {
            Toggle("", isOn: Binding(get: { row.enabled },
                                     set: { store.send(.setMappingEnabled(row.id, $0)) }))
                .labelsHidden()
                .accessibilityLabel("Enabled")
            // Fixed column widths, so rows line up and nothing shifts when a
            // dropdown changes.
            chainEditor.frame(width: 190, alignment: .leading)
            Button {
                store.send(.startInputRecording(row.id))
            } label: {
                Image(systemName: "dot.radiowaves.left.and.right")
            }
            .buttonStyle(.borderless)
            .disabled(!known.connected)
            .help(known.connected ? "Record the chain: press it on the Joy-Con" : "Connect the Joy-Con to record a chain")
            .accessibilityLabel("Record chain on the Joy-Con")
            Image(systemName: "arrow.right").foregroundStyle(.secondary)
            actionMenu.frame(width: 150, alignment: .leading)
            Group {
                if row.action?.effect == .keyCombo {
                    KeyRecorder(combo: row.action?.keys) { combo in
                        store.send(.assignAction(row.id, Action(effect: .keyCombo, keys: combo)))
                    }
                }
            }
            .frame(width: 130, alignment: .leading)
            Spacer()
            Button {
                store.send(.removeMapping(row.id))
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Remove mapping")
        }
        .padding(4)
        .background(statusColor.opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
        .help(statusHelp)
    }

    private var inputs: [Input] { JoyConLayout.forDeviceType(known.deviceType)?.inputs ?? [] }
    /// The free stick is offered as the input only, never as a modifier.
    private var modifierChoices: [Input] { inputs.filter { $0 != .freeStick } }

    /// The chain as stacked dropdowns: one per modifier, the input last.
    private var chainEditor: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(inputs.filter(row.modifiers.contains), id: \.self) { modifier in
                HStack(spacing: 4) {
                    Picker("Modifier", selection: Binding(
                        get: { Optional(modifier) },
                        set: { replacement in
                            var modifiers = row.modifiers.subtracting([modifier])
                            if let replacement { modifiers.insert(replacement) }
                            store.send(.setChain(row.id, modifiers: modifiers, input: row.input))
                        }
                    )) {
                        ForEach(modifierChoices.filter { $0 == modifier || !row.chain.contains($0) }, id: \.self) {
                            Text($0.name).tag(Optional($0))
                        }
                        Divider()
                        Text("Remove").tag(Input?.none)
                    }
                    .labelsHidden()
                    .frame(width: 150)
                    Text("+").foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 4) {
                Picker("Input", selection: Binding(
                    get: { row.input },
                    set: { store.send(.setChain(row.id, modifiers: row.modifiers.subtracting($0.map { [$0] } ?? []), input: $0)) }
                )) {
                    Text("Choose input").tag(Input?.none)
                    ForEach(inputs.filter { $0 == row.input || !row.modifiers.contains($0) }, id: \.self) {
                        Text($0.name).tag(Optional($0))
                    }
                }
                .labelsHidden()
                .frame(width: 150)
                Menu {
                    ForEach(modifierChoices.filter { !row.chain.contains($0) }, id: \.self) { input in
                        Button(input.name) {
                            store.send(.setChain(row.id, modifiers: row.modifiers.union([input]), input: row.input))
                        }
                    }
                } label: {
                    Image(systemName: "plus.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Add a modifier: an input held before the input")
                .accessibilityLabel("Add modifier")
            }
        }
    }

    private var actionMenu: some View {
        Picker("Action", selection: Binding(
            get: { row.action?.effect },
            set: { effect in
                store.send(.assignAction(row.id, effect.map { Action(effect: $0, keys: $0 == .keyCombo ? row.action?.keys : nil) }))
            }
        )) {
            Text("None").tag(Effect?.none)
            ForEach(Effect.allCases, id: \.self) { Text(effectLabel($0)).tag(Optional($0)) }
        }
        .labelsHidden()
        .fixedSize()
    }

    private var statusColor: Color {
        switch status {
        case .invalid: .red
        case .duplicate: .yellow
        case .incomplete, .ok: .clear
        }
    }

    private var statusHelp: String {
        switch status {
        case .invalid: "The input and the action don't fit: the free stick needs mouse move or scroll, everything else a trigger action."
        case .duplicate: "Another row fires on the same chain; both fire."
        case .incomplete, .ok: ""
        }
    }
}

func effectLabel(_ effect: Effect) -> String {
    switch effect {
    case .keyCombo: "Keys"
    case .missionControl: "Mission Control"
    case .leftClick: "Left click"
    case .rightClick: "Right click"
    case .middleClick: "Middle click"
    case .mouseMove: "Move mouse"
    case .scroll: "Scroll"
    }
}
