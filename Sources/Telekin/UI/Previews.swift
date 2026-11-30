#if DEBUG
import AppKit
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

    static func state(_ known: KnownDeviceType, granted: Bool = true, others: [KnownDeviceType] = [],
                      apps: [KnownApp] = []) -> AppState {
        var state = AppState(devices: [known] + others)
        state.permissionGranted = granted
        for app in apps {
            state = reduce(state, .addKnownApp(bundleID: app.bundleID, name: app.name, isGame: false), now: Date()).0
            state = reduce(state, .setIncludeGeneral(bundleID: app.bundleID, include: app.includeGeneral), now: Date()).0
        }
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

    // Mappings per app (UI.yaml previews scope_*): three known apps, Calendar without mappings here.
    static let notes = KnownApp(bundleID: "com.apple.Notes", name: "Notes")
    static let mail = KnownApp(bundleID: "com.apple.mail", name: "Mail")
    static let calendar = KnownApp(bundleID: "com.apple.iCal", name: "Calendar")
    private static func own(_ app: KnownApp, _ row: Mapping) -> Mapping {
        var row = row
        row.forApp = app.bundleID
        return row
    }
    /// The populated rows plus Notes's three and Mail's two; Notes's ZR + A replaces the general one.
    static let withApps = device(populated.mappings + [
        own(notes, row([], .button("+"), key("N", [.command]))),
        own(notes, row([], .button("SL"), key("Tab", [.control]))),
        own(notes, row([.button("ZR")], .button("A"), key("Return", [.command]))),
        own(mail, row([], .stick(.up), key("W"))),
        own(mail, row([], .button("A"), key("Space"))),
    ])

    /// Mail leaves out All Apps (UI.yaml previews scope_app_without_general): its rows, an Ignore row, the header with
    /// its switch off.
    static let mailWithoutGeneral = KnownApp(bundleID: mail.bundleID, name: mail.name, includeGeneral: false)
    static let withoutGeneral = device(populated.mappings + [
        own(mail, row([], .button("A"), key("Space"))),
        own(mail, row([], .button("B"), Action(effect: .ignore, keys: nil))),
        own(mail, row([], .stick(.up), key("W"))),
    ])

    /// Mail reads R as a modifier itself (UI.yaml previews scope_modifiers): R is its extra modifier, its
    /// layer "R held" is empty, and its own R row fires on a tap only.
    static let withExtraModifier: KnownDeviceType = {
        var known = device(withApps.mappings + [
            own(mail, row([], .button("+"), key("Esc"))),
            own(mail, row([], .button("R"), key("Tab"))),
        ])
        known.settings?.extraModifiers = [ExtraModifier(forApp: mail.bundleID, .button("R"))]
        return known
    }()

    /// Mail with ZR and R as extra modifiers and no ZR mapping of its own; All Apps has its ZR layer.
    static let twoExtraModifiers: KnownDeviceType = {
        var known = withExtraModifier
        known.settings?.extraModifiers = [ExtraModifier(forApp: mail.bundleID, .button("ZR")),
                                          ExtraModifier(forApp: mail.bundleID, .button("R"))]
        return known
    }()

    /// Coloured squares stand in for the apps' icons, as in the mockup.
    static let running = [RunningApp(bundleID: "com.apple.finder", name: "Finder"), RunningApp(bundleID: "com.apple.TextEdit", name: "TextEdit"),
                          RunningApp(bundleID: "com.apple.Safari", name: "Safari"), RunningApp(bundleID: "com.apple.Terminal", name: "Terminal")]

    static let directory: AppDirectory = {
        let colours: [String: NSColor] = [notes.bundleID: NSColor(red: 0.85, green: 0.47, blue: 0.34, alpha: 1),
                                             mail.bundleID: NSColor(red: 0.17, green: 0.29, blue: 0.48, alpha: 1),
                                             calendar.bundleID: NSColor(red: 0.36, green: 0.37, blue: 0.78, alpha: 1)]
        func square(_ id: String) -> NSImage {
            NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
                (colours[id] ?? .systemGray).setFill()
                NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
                return true
            }
        }
        let ids = running.map(\.bundleID) + [notes.bundleID, mail.bundleID, calendar.bundleID]
        return AppDirectory(icons: Dictionary(ids.map { ($0, square($0)) }, uniquingKeysWith: { a, _ in a }), fallback: square(""))
    }()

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
          keyDrafts: [UUID: Set<KeyModifier>] = [:], apps: [KnownApp] = [], scope: KnownApp? = nil,
          hover: UUID? = nil, dropTarget: ScopeTarget? = nil, listTarget: ListArea? = nil) -> some View {
    let store = Store(previewing: Sample.state(known, granted: granted, apps: apps), runningApps: Sample.running, directory: Sample.directory)
    return NavigationStack {
        DeviceDetail(known: known, store: store, scope: .constant(scope?.bundleID),
                     selection: selection, keyRecordingRow: keyRecordingRow, keyDrafts: keyDrafts, previewHover: hover,
                     dropTarget: dropTarget, listTarget: listTarget)
    }
}

let allApps = [Sample.notes, Sample.mail, Sample.calendar]

/// The page after a scope change (`layers.extra_modifier_layer.only_its_own_scope`): Mail has ZR and R as
/// extra modifiers, All Apps has ZR layers of its own; it opens in Mail and switches to All Apps.
struct ScopeSwitch: View {
    let known: KnownDeviceType
    @State private var scope: String? = Sample.mail.bundleID
    @StateObject private var store: Store

    init(_ known: KnownDeviceType) {
        self.known = known
        _store = StateObject(wrappedValue: Store(previewing: Sample.state(known, apps: allApps), runningApps: Sample.running, directory: Sample.directory))
    }

    var body: some View {
        NavigationStack {
            DeviceDetail(known: known, store: store, scope: $scope)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            scope = nil
        }
    }
}
/// The general B row, hovered in Notes's view (Override shows).
let hoveredGeneral = Sample.populated.mappings[4].id
/// The general ZR + A row: dragged onto Notes in the drag preview.
let draggedGeneral = Sample.populated.mappings[1].id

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
#Preview("device: scope, no apps") { both { page(Sample.populated) } }
#Preview("device: scope, app") {
    both { page(Sample.withApps, apps: allApps, scope: Sample.notes, hover: hoveredGeneral) }
}
#Preview("device: scope, drag") {
    both { page(Sample.withApps, selection: draggedGeneral, apps: allApps, dropTarget: .app(Sample.notes.bundleID)) }
}
#Preview("device: list drag") {
    both { page(Sample.withApps, apps: allApps, scope: Sample.mail, listTarget: .allApps) }
}
#Preview("device: scope, app empty") { both { page(Sample.withApps, apps: allApps, scope: Sample.calendar) } }
#Preview("device: scope, app without general") {
    both { page(Sample.withoutGeneral, apps: [Sample.notes, Sample.mailWithoutGeneral, Sample.calendar], scope: Sample.mail) }
}
#Preview("device: scope, modifiers") {
    both { page(Sample.withExtraModifier, apps: allApps, scope: Sample.mail) }
}

func sheet(_ chain: [Input], dropsStick: Bool = false, fromAdd: Bool = false) -> some View {
    InputRecordingSheet(runtime: DeviceRuntime(deviceType: Sample.r), chain: chain, startedAt: Date(), timeout: 10,
                        dropsStick: dropsStick, canSetManually: fromAdd, cancel: {}, setManually: {})
}

#Preview("recording: waiting") { both(width: 420, height: 300) { sheet([]) } }
#Preview("recording: partial") { both(width: 420, height: 300) { sheet([.button("ZR"), .button("R")]) } }
#Preview("recording: from add") { both(width: 420, height: 300) { sheet([.button("ZR")], fromAdd: true) } }
#Preview("recording: free stick warning") {
    both(width: 420, height: 320) { sheet([.button("A")], dropsStick: true) }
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
    SettingsView(store: Store(previewing: state, runningApps: Sample.running, directory: Sample.directory), initialSelection: item).frame(width: 940, height: 520)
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
