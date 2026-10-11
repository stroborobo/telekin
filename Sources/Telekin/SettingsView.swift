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
        .frame(minWidth: 640, minHeight: 400)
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
            if known.mappings.isEmpty {
                Text("No mappings yet.").foregroundStyle(.secondary)
            }
            List {
                ForEach(known.mappings) { row in
                    MappingRow(row: row, status: known.status(of: row), known: known, store: store)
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
            ChainLabel(row: row)
            Image(systemName: "arrow.right").foregroundStyle(.secondary)
            Text(row.action.map(actionLabel) ?? "")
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
            Text(row.input?.name ?? "")
        }
        .frame(minWidth: 80, alignment: .leading)
    }
}

func actionLabel(_ action: Action) -> String {
    switch action.effect {
    case .keyCombo: action.keys?.label ?? ""
    case .missionControl: "Mission Control"
    case .leftClick: "Left click"
    case .rightClick: "Right click"
    case .middleClick: "Middle click"
    case .mouseMove: "Move mouse"
    case .scroll: "Scroll"
    }
}
