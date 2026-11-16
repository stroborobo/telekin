#if DEBUG
import SwiftUI
import TelekinCore

// One preview per state in UI.yaml (previews), light and dark side by side.
// Open menus can't be previewed; check input, effect, key and context menus in
// the running app.

enum Sample {
    static let r = DeviceType(name: "Joy-Con (R)")
    static let l = DeviceType(name: "Joy-Con (L)")

    static func key(_ key: String, _ modifiers: Set<KeyModifier> = []) -> Action {
        Action(effect: .keyCombo, keys: KeyCombo(modifiers: modifiers, key: key))
    }

    static func row(_ modifiers: Set<Modifier> = [], _ input: Input?, _ action: Action?, enabled: Bool = true) -> Mapping {
        Mapping(id: UUID(), enabled: enabled, modifiers: modifiers, input: input, action: action)
    }

    static func device(_ rows: [Mapping], connected: Bool = true) -> KnownDeviceType {
        var known = KnownDeviceType(settings: DeviceSettings(deviceType: r, deadZonePercent: 15, mappings: rows))
        known.runtime.connectedCount = connected ? 1 : 0
        return known
    }

    static func state(_ known: KnownDeviceType, granted: Bool = true, others: [KnownDeviceType] = []) -> AppState {
        var state = AppState(devices: [known] + others)
        state.permissionGranted = granted
        return state
    }

    static let dictation = row([], .button("ZR"), key("F12"))
    static let populated = device([
        dictation,
        row([.button("ZR")], .button("A"), key("Return")),
        row([.button("ZR")], .freeStick, Action(effect: .scroll, keys: nil)),
        row([], .freeStick, Action(effect: .mouseMove, keys: nil)),
        row([], .button("B"), Action(effect: .leftClick, keys: nil)),
        row([], .button("X"), nil),
        row([], nil, nil),
    ])

    /// An Xbox controller that isn't connected: the rows name its bumpers and triggers.
    static let xbox = DeviceType(name: "Xbox One", family: .gamepad)
    private static let gamepadRows = [
        row([], .button("Left Shoulder"), key("F5")),
        row([], .button("Right Shoulder"), key("F6")),
        row([], .button("Left Trigger"), key("F7")),
        row([], .button("Right Trigger"), key("F8")),
        row([.button("Left Trigger")], .button("Button A"), key("Return")),
        row([], GamepadLayout.freeStick(.right), Action(effect: .scroll, keys: nil)),
    ]
    /// What the Xbox controller described last (the cache file's content).
    static let xboxLabels = InputLabels([
        "Left Shoulder": InputLabel(name: "LB", symbol: "lb.rectangle.roundedbottom"),
        "Right Shoulder": InputLabel(name: "RB", symbol: "rb.rectangle.roundedbottom"),
        "Left Trigger": InputLabel(name: "LT", symbol: "lt.rectangle.roundedtop"),
        "Right Trigger": InputLabel(name: "RT", symbol: "rt.rectangle.roundedtop"),
        "Button A": InputLabel(name: "A Button", symbol: "a.circle"),
    ])
    /// What GameController's generic extended gamepad calls them.
    static let genericLabels = InputLabels([
        "Left Shoulder": InputLabel(name: "L1 Button", symbol: "l1.rectangle.roundedbottom"),
        "Right Shoulder": InputLabel(name: "R1 Button", symbol: "r1.rectangle.roundedbottom"),
        "Left Trigger": InputLabel(name: "L2 Button", symbol: "l2.rectangle.roundedtop"),
        "Right Trigger": InputLabel(name: "R2 Button", symbol: "r2.rectangle.roundedtop"),
        "Button A": InputLabel(name: "A Button", symbol: "a.circle"),
    ])
    private static func gamepad(_ state: AppState) -> KnownDeviceType { state.devices[0] }
    /// Not connected, with the symbols its device described last.
    static let gamepadRemembered = gamepad(AppState(
        settings: [DeviceSettings(deviceType: xbox, deadZonePercent: 15, mappings: gamepadRows)],
        rememberedLabels: [xbox: xboxLabels]))
    /// Not connected, nothing remembered: the generic gamepad's symbols.
    static let gamepadGeneric = gamepad(reduce(
        AppState(settings: [DeviceSettings(deviceType: xbox, deadZonePercent: 15, mappings: gamepadRows)]),
        .genericLabelsDescribed(genericLabels), now: Date()).0)

    static let statuses: KnownDeviceType = {
        let duplicate = key("Delete")
        return device([
            row([], .button("A"), key("F12")),
            row([], .button("B"), nil),
            row([], .button("X"), Action(effect: .mouseMove, keys: nil)),
            row([], .button("Y"), duplicate), row([], .button("Y"), key("Return")),
            row([], .button("R"), key("Esc"), enabled: false),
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

func page(_ known: KnownDeviceType, granted: Bool = true, selection: UUID? = nil, keyRecordingRow: UUID? = nil,
          keyDrafts: [UUID: Set<KeyModifier>] = [:]) -> some View {
    let store = Store(previewing: Sample.state(known, granted: granted))
    return NavigationStack {
        DeviceDetail(known: known, store: store, selection: selection, keyRecordingRow: keyRecordingRow,
                     keyDrafts: keyDrafts)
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
#Preview("device: key draft") {
    let row = Sample.row([], .button("A"), Action(effect: .keyCombo, keys: nil))
    let known = Sample.device(Sample.populated.mappings + [row])
    return both { page(known, selection: row.id, keyDrafts: [row.id: [.command]]) }
}
#Preview("device: disconnected") { both { page(Sample.device(Sample.populated.mappings, connected: false)) } }
#Preview("device: gamepad remembered") { both { page(Sample.gamepadRemembered) } }
#Preview("device: gamepad generic") { both { page(Sample.gamepadGeneric) } }
#Preview("device: no permission") { both { page(Sample.populated, granted: false) } }
#Preview("device: empty") { both { page(Sample.device([])) } }

func sheet(_ chain: [Input], dropsFreeStick: Bool = false, fromAdd: Bool = false) -> some View {
    InputRecordingSheet(runtime: DeviceRuntime(deviceType: Sample.r), chain: chain, startedAt: Date(), timeout: 10,
                        dropsFreeStick: dropsFreeStick, canSetManually: fromAdd, cancel: {}, setManually: {})
}

#Preview("recording: waiting") { both(width: 420, height: 300) { sheet([]) } }
#Preview("recording: partial") { both(width: 420, height: 300) { sheet([.button("ZR"), .button("R")]) } }
#Preview("recording: from add") { both(width: 420, height: 300) { sheet([.button("ZR")], fromAdd: true) } }
#Preview("recording: free stick warning") {
    both(width: 420, height: 320) { sheet([.button("A")], dropsFreeStick: true) }
}

#Preview("overlay: connected") {
    both(width: 340, height: 100) {
        ConnectionOverlayView(content: OverlayContent(name: Sample.r.name, level: 100, low: false))
    }
}
#Preview("overlay: battery low") {
    both(width: 340, height: 100) {
        ConnectionOverlayView(content: OverlayContent(name: Sample.l.name, level: 25, low: true))
    }
}

func window(_ state: AppState, selecting item: SidebarItem? = nil) -> some View {
    SettingsView(store: Store(previewing: state), initialSelection: item).frame(width: 940, height: 520)
}

#Preview("window: sidebar mixed") {
    var left = KnownDeviceType(detected: Sample.l)
    left.runtime.connectedCount = 1
    return both(width: 940) { window(Sample.state(Sample.populated, others: [left])) }
}
#Preview("window: general granted") {
    both(width: 940) { window(Sample.state(Sample.populated), selecting: .general) }
}
#Preview("window: page switch") {
    // The same window chrome on a device page and on General (P7).
    both(width: 940) {
        VStack(spacing: 0) {
            window(Sample.state(Sample.populated))
            window(Sample.state(Sample.populated), selecting: .general)
        }
    }
}
#Preview("window: general missing") {
    both(width: 940) { window(Sample.state(Sample.populated, granted: false), selecting: .general) }
}
#endif
