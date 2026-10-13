import SwiftUI
import TelekinCore

// One preview per state in UI.yaml (previews), light and dark side by side.
// Open menus can't be previewed; check input, effect, key and context menus in
// the running app.

private enum Sample {
    static let r = DeviceType(name: "Joy-Con (R)")
    static let l = DeviceType(name: "Joy-Con (L)")

    static func key(_ code: Int, _ label: String, _ modifiers: Set<KeyModifier> = []) -> Action {
        Action(effect: .keyCombo, keys: KeyCombo(keyCode: code, modifiers: modifiers, label: label))
    }

    static func row(_ modifiers: Set<Input> = [], _ input: Input?, _ action: Action?, enabled: Bool = true) -> Mapping {
        Mapping(id: UUID(), enabled: enabled, modifiers: modifiers, input: input, action: action)
    }

    static func device(_ rows: [Mapping], connected: Bool = true) -> KnownDeviceType {
        var known = KnownDeviceType(deviceType: r, deadZonePercent: 15)
        known.configured = true
        known.connectedCount = connected ? 1 : 0
        known.mappings = rows
        return known
    }

    static func state(_ known: KnownDeviceType, granted: Bool = true, others: [KnownDeviceType] = []) -> AppState {
        var state = AppState(devices: [known] + others)
        state.permissionGranted = granted
        return state
    }

    static let dictation = row([], .button("ZR"), key(111, "F12"))
    static let populated = device([
        dictation,
        row([.button("ZR")], .button("A"), key(36, "↩")),
        row([.button("ZR")], .stick(.up), Action(effect: .scroll, keys: nil)),
        row([], .freeStick, Action(effect: .mouseMove, keys: nil)),
        row([], .button("B"), Action(effect: .leftClick, keys: nil)),
        row([], .button("X"), nil),
        row([], nil, nil),
    ])
    static let statuses: KnownDeviceType = {
        let duplicate = key(51, "⌫")
        return device([
            row([], .button("A"), key(111, "F12")),
            row([], .button("B"), nil),
            row([], .button("X"), Action(effect: .mouseMove, keys: nil)),
            row([], .button("Y"), duplicate), row([], .button("Y"), key(36, "↩")),
            row([], .button("R"), key(53, "⎋"), enabled: false),
            row([], .button("SL"), Action(effect: .keyCombo, keys: nil)),
        ])
    }()
}

private func both<Content: View>(width: CGFloat = 900, height: CGFloat = 520, @ViewBuilder _ content: () -> Content) -> some View {
    let view = content()
    return HStack(spacing: 0) {
        view.environment(\.colorScheme, .light).background(Color(white: 0.95))
        view.environment(\.colorScheme, .dark).background(Color(white: 0.12))
    }
    .frame(width: width * 2, height: height)
}

private func page(_ known: KnownDeviceType, granted: Bool = true, selection: UUID? = nil, keyRecordingRow: UUID? = nil) -> some View {
    let store = Store(previewing: Sample.state(known, granted: granted))
    return NavigationStack {
        DeviceDetail(known: known, store: store, selection: selection, keyRecordingRow: keyRecordingRow)
    }
}

#Preview("device: populated") { both { page(Sample.populated) } }
#Preview("device: row statuses") { both { page(Sample.statuses) } }
#Preview("device: hover and selected") {
    both { page(Sample.populated, selection: Sample.populated.mappings[1].id) }
}
#Preview("device: new row") {
    let new = Sample.row([], nil, nil)
    let known = Sample.device(Sample.populated.mappings + [new])
    return both { page(known, selection: new.id) }
}
#Preview("device: action key recording") {
    both { page(Sample.populated, keyRecordingRow: Sample.dictation.id) }
}
#Preview("device: disconnected") { both { page(Sample.device(Sample.populated.mappings, connected: false)) } }
#Preview("device: no permission") { both { page(Sample.populated, granted: false) } }
#Preview("device: empty") { both { page(Sample.device([])) } }

private func sheet(_ chain: [Input], dropsFreeStick: Bool = false, fromAdd: Bool = false) -> some View {
    InputRecordingSheet(deviceName: "Joy-Con (R)", chain: chain, startedAt: Date(), timeout: 10,
                        dropsFreeStick: dropsFreeStick, canSetManually: fromAdd, cancel: {}, setManually: {})
}

#Preview("recording: waiting") { both(width: 420, height: 300) { sheet([]) } }
#Preview("recording: partial") { both(width: 420, height: 300) { sheet([.button("ZR"), .button("R")]) } }
#Preview("recording: from add") { both(width: 420, height: 300) { sheet([.button("ZR")], fromAdd: true) } }
#Preview("recording: free stick warning") {
    both(width: 420, height: 320) { sheet([.button("A")], dropsFreeStick: true) }
}

private func window(_ state: AppState, selecting item: SidebarItem? = nil) -> some View {
    SettingsView(store: Store(previewing: state), initialSelection: item).frame(width: 940, height: 520)
}

#Preview("window: sidebar mixed") {
    var left = KnownDeviceType(deviceType: Sample.l, deadZonePercent: 15)
    left.connectedCount = 1
    return both(width: 940) { window(Sample.state(Sample.populated, others: [left])) }
}
#Preview("window: general granted") {
    both(width: 940) { window(Sample.state(Sample.populated), selecting: .general) }
}
#Preview("window: general missing") {
    both(width: 940) { window(Sample.state(Sample.populated, granted: false), selecting: .general) }
}
