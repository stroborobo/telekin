import SwiftUI
import TelekinCore

struct SettingsView: View {
    @ObservedObject var store: Store
    @State private var selection: DeviceType?

    var body: some View {
        VStack(spacing: 0) {
            if let error = store.storageError {
                Text(error)
                    .foregroundStyle(.white)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.red)
            }
            if store.permissionPromptVisible && !store.state.permissionGranted {
                PermissionPrompt(dismiss: { store.permissionPromptVisible = false })
            }
            NavigationSplitView {
                List(selection: $selection) {
                    section("Configured", store.state.devices.filter(\.configured))
                    section("Detected", store.state.devices.filter(\.detected))
                }
                .navigationSplitViewColumnWidth(min: 180, ideal: 200)
            } detail: {
                if let type = selection, let known = store.known(type) {
                    DeviceDetail(known: known, store: store)
                } else {
                    Text(store.state.devices.isEmpty ? "Connect a Joy-Con." : "Pick a device on the left.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .overlay {
            if let detection = store.state.detection {
                DetectionOverlay(deviceName: detection.deviceType.name,
                                 cancel: { store.send(.cancelDetection($0)) })
            }
        }
        // Sidebar plus one full mapping row, so rows never get clipped.
        .frame(minWidth: 900, minHeight: 400)
        .onAppear { selection = selection ?? store.state.devices.first?.deviceType }
    }

    @ViewBuilder
    private func section(_ title: String, _ devices: [KnownDeviceType]) -> some View {
        if !devices.isEmpty {
            Section(title) {
                ForEach(devices, id: \.deviceType) { known in
                    HStack {
                        Text(known.deviceType.name)
                        Spacer()
                        Circle()
                            .fill(known.connected ? Color.green : Color.secondary.opacity(0.3))
                            .frame(width: 8, height: 8)
                            .help(known.connected ? "Connected" : "Not connected")
                            .accessibilityLabel(known.connected ? "Connected" : "Not connected")
                    }
                    .tag(known.deviceType)
                }
            }
        }
    }
}

struct DeviceDetail: View {
    let known: KnownDeviceType
    @ObservedObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(known.deviceType.name).font(.title2)
                Text(known.connected ? "connected" : "not connected").foregroundStyle(.secondary)
                Spacer()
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
    }
}

struct MappingRow: View {
    let row: Mapping
    let status: MappingStatus
    let known: KnownDeviceType
    @ObservedObject var store: Store

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Toggle("", isOn: Binding(get: { row.enabled },
                                     set: { store.send(.setMappingEnabled(row.id, $0)) }))
                .labelsHidden()
                .accessibilityLabel("Enabled")
            // Fixed column widths, so rows line up and nothing shifts when a
            // dropdown changes.
            // A menu label shows only its first line, so the stacked chain
            // sits beside the menu instead of inside it.
            HStack(spacing: 4) {
                ChainLabel(row: row)
                Spacer(minLength: 0)
                chainMenu
            }
            .frame(width: 150, alignment: .leading)
            Button {
                store.send(.startDetection(row.id))
            } label: {
                Image(systemName: "dot.radiowaves.left.and.right")
            }
            .buttonStyle(.borderless)
            .disabled(!known.connected)
            .help(known.connected ? "Detect the chain: press it on the Joy-Con" : "Connect the Joy-Con to detect a chain")
            .accessibilityLabel("Detect chain on the Joy-Con")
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

    /// The chain as a menu: the input, and the modifiers as toggles.
    private var chainMenu: some View {
        Menu {
            Picker("Input", selection: Binding(
                get: { row.input },
                set: { store.send(.setChain(row.id, modifiers: row.modifiers.subtracting($0.map { [$0] } ?? []), input: $0)) }
            )) {
                Text("None").tag(Input?.none)
                ForEach(inputs, id: \.self) { Text($0.name).tag(Optional($0)) }
            }
            Menu("Modifiers") {
                ForEach(inputs.filter { $0 != row.input }, id: \.self) { input in
                    Toggle(input.name, isOn: Binding(
                        get: { row.modifiers.contains(input) },
                        set: { on in
                            let modifiers = on ? row.modifiers.union([input]) : row.modifiers.subtracting([input])
                            store.send(.setChain(row.id, modifiers: modifiers, input: row.input))
                        }
                    ))
                }
            }
        } label: {
            Image(systemName: "chevron.up.chevron.down")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Choose the input and modifiers")
        .accessibilityLabel("Edit chain")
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

/// Modifiers stacked above the input.
struct ChainLabel: View {
    let row: Mapping

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(row.modifiers.sorted { $0.name < $1.name }, id: \.self) { modifier in
                Text(modifier.name + " +").font(.caption).foregroundStyle(.secondary)
            }
            Text(row.input?.name ?? "Choose input").foregroundStyle(row.input == nil ? .secondary : .primary)
        }
        .frame(minWidth: 80, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Chain")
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

struct PermissionPrompt: View {
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow).font(.title2)
            VStack(alignment: .leading, spacing: 6) {
                Text("Telekin needs permission to send keys and mouse events").font(.headline)
                Text("Open System Settings > Privacy & Security > Accessibility and switch Telekin on. "
                     + "Until then you can set everything up, but nothing reaches your Mac.")
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Open Accessibility Settings") { Permission.openSystemSettings() }
                        .keyboardShortcut(.defaultAction)
                    Button("Not Now", action: dismiss)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.yellow.opacity(0.15))
    }
}

/// Blocks the window while a chain is detected.
struct DetectionOverlay: View {
    let deviceName: String
    let cancel: (CancelReason) -> Void

    var body: some View {
        ZStack {
            Rectangle().fill(.black.opacity(0.35))
            VStack(spacing: 12) {
                Image(systemName: "gamecontroller").font(.largeTitle)
                Text("Press the chain on \(deviceName)").font(.headline)
                Text("Hold the modifiers, press the input last, then release everything.\nMove the stick in one direction for that direction, in several for the free stick.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button("Cancel") { cancel(.button) }
                // Escape cancels too, with its own reason.
                Button("") { cancel(.escape) }
                    .keyboardShortcut(.cancelAction)
                    .frame(width: 0, height: 0)
                    .opacity(0)
                    .accessibilityHidden(true)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}
