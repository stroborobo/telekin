import ServiceManagement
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
                .safeAreaInset(edge: .bottom) {
                    Toggle("Open at login", isOn: Binding(
                        get: { store.state.openAtLogin },
                        set: { setOpenAtLogin($0) }
                    ))
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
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
            if let recording = store.state.recording {
                InputRecordingOverlay(deviceName: recording.deviceType.name, startedAt: recording.startedAt,
                                 dropsFreeStick: store.state.recordingDropsFreeStick,
                                 cancel: { store.send(.cancelInputRecording($0)) })
            }
        }
        // Sidebar plus one full mapping row, so rows never get clipped.
        .frame(minWidth: 940, minHeight: 400)
        .onAppear { selection = selection ?? store.state.devices.first?.deviceType }
    }

    /// Registers or removes the login item, then records what macOS reports.
    private func setOpenAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            log("open at login: \(error.localizedDescription)")
        }
        store.send(.setOpenAtLogin(SMAppService.mainApp.status == .enabled))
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
    @State private var confirmingRemoval = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(known.deviceType.name).font(.title2)
                Text(known.connected ? "connected" : "not connected").foregroundStyle(.secondary)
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

/// Blocks the window while a chain is recorded.
struct InputRecordingOverlay: View {
    let deviceName: String
    let startedAt: Date
    let dropsFreeStick: Bool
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
                if dropsFreeStick {
                    Label("The free stick can't be a modifier; it is left out of this chain.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                TimelineView(.periodic(from: startedAt, by: 1)) { context in
                    let left = Int((Config.standard.recordingTimeout - context.date.timeIntervalSince(startedAt)).rounded(.up))
                    Text("\(max(0, left)) s left").monospacedDigit().font(.title3)
                }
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
