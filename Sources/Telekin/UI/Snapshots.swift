#if DEBUG
import AppKit
import SwiftUI
import TelekinCore

/// Debug builds only: `Telekin --snapshot <dir>` writes a PNG of every state
/// the previews cover, light and dark, and quits. The app draws its own
/// windows, so this needs no Screen Recording permission. The normal startup
/// (devices, settings file, permission checks) is skipped.
enum Snapshots {
    static func directory(in arguments: [String]) -> URL? {
        guard let flag = arguments.firstIndex(of: "--snapshot"), arguments.indices.contains(flag + 1) else { return nil }
        return URL(fileURLWithPath: arguments[flag + 1], isDirectory: true)
    }

    private struct Case {
        let name: String
        let size: CGSize
        let view: AnyView
    }

    private static var cases: [Case] {
        let populated = Sample.populated
        var left = KnownDeviceType(detected: Sample.l)
        left.runtime.connectedCount = 1
        var unplugged = populated
        unplugged.runtime.connectedCount = 0
        var leftConfigured = left
        leftConfigured.settings = DeviceSettings(deviceType: Sample.l, deadZonePercent: 15)
        let fresh = Sample.row([], nil, nil)
        let draftRow = Sample.row([], .button("A"), Action(effect: .keyCombo, keys: nil))
        let page = CGSize(width: 900, height: 560)
        let sheetSize = CGSize(width: 400, height: 260)
        return [
            Case(name: "window-populated", size: CGSize(width: 1000, height: 600),
                 view: AnyView(window(Sample.state(populated, others: [left])))),
            // The initial selection: highlight, title and page must name the same item.
            Case(name: "window-start-connected", size: CGSize(width: 1000, height: 600),
                 view: AnyView(window(Sample.state(unplugged, others: [leftConfigured])))),
            Case(name: "window-start-detected", size: CGSize(width: 1000, height: 600),
                 view: AnyView(window(AppState(devices: [left])))),
            Case(name: "window-general", size: CGSize(width: 1000, height: 600),
                 view: AnyView(window(Sample.state(populated), selecting: .general))),
            Case(name: "device-key-draft", size: page, view: AnyView(Telekin.page(
                Sample.device(populated.mappings + [draftRow]), selection: draftRow.id, keyDrafts: [draftRow.id: [.command]]))),
            Case(name: "chips-zl-sl", size: CGSize(width: 260, height: 60), view: AnyView(
                HStack(spacing: 10) {
                    Chip(input: .button("ZL"), on: DeviceRuntime(deviceType: Sample.l))
                    Chip(input: .button("SL"), on: DeviceRuntime(deviceType: Sample.l))
                    Chip(input: .button("SR"), on: DeviceRuntime(deviceType: Sample.l))
                    Chip(input: .button("L"), on: DeviceRuntime(deviceType: Sample.l))
                }.padding().background(Color(nsColor: .windowBackgroundColor)))),
            Case(name: "device-narrow", size: CGSize(width: 640, height: 560), view: AnyView(Telekin.page(populated))),
            Case(name: "device-statuses", size: page, view: AnyView(Telekin.page(Sample.statuses))),
            Case(name: "device-selected", size: page,
                 view: AnyView(Telekin.page(populated, selection: populated.mappings[1].id))),
            Case(name: "device-new-row", size: page,
                 view: AnyView(Telekin.page(Sample.device(populated.mappings + [fresh]), selection: fresh.id))),
            Case(name: "device-key-recording", size: page,
                 view: AnyView(Telekin.page(populated, keyRecordingRow: Sample.dictation.id))),
            Case(name: "device-no-permission", size: page, view: AnyView(Telekin.page(populated, granted: false))),
            Case(name: "device-empty", size: page, view: AnyView(Telekin.page(Sample.device([])))),
            Case(name: "device-gamepad-remembered", size: page, view: AnyView(Telekin.page(Sample.gamepadRemembered))),
            Case(name: "device-gamepad-generic", size: page, view: AnyView(Telekin.page(Sample.gamepadGeneric))),
            // Mappings per app (UI.yaml previews scope_*).
            Case(name: "device-scope-no-apps", size: page, view: AnyView(Telekin.page(populated))),
            Case(name: "device-scope-app", size: CGSize(width: 900, height: 1100), view: AnyView(Telekin.page(
                Sample.withApps, apps: allApps, scope: Sample.notes, hover: hoveredGeneral))),
            Case(name: "device-scope-drag", size: page, view: AnyView(Telekin.page(
                Sample.withApps, selection: draggedGeneral, apps: allApps, dropTarget: .app(Sample.notes.bundleID)))),
            // Tall enough for the bottom edge of the outline; a row hovered, as under a live drag.
            Case(name: "device-list-drag", size: CGSize(width: 900, height: 1100), view: AnyView(Telekin.page(
                Sample.withApps, apps: allApps, scope: Sample.mail, hover: hoveredGeneral, listTarget: .allApps))),
            Case(name: "device-scope-app-empty", size: page, view: AnyView(Telekin.page(
                Sample.withApps, apps: allApps, scope: Sample.calendar))),
            Case(name: "device-scope-app-without-general", size: page, view: AnyView(Telekin.page(
                Sample.withoutGeneral, apps: [Sample.notes, Sample.mailWithoutGeneral, Sample.calendar], scope: Sample.mail))),
            // Extra modifiers (UI.yaml previews scope_modifiers): tall enough to show the Compatibility block.
            Case(name: "device-scope-modifiers", size: CGSize(width: 900, height: 1100), view: AnyView(Telekin.page(
                Sample.withExtraModifier, apps: allApps, scope: Sample.mail))),
            // Back to All Apps from an app with extra modifiers: only the general layers (only_its_own_scope).
            Case(name: "device-scope-back", size: CGSize(width: 900, height: 1100), view: AnyView(ScopeSwitch(Sample.twoExtraModifiers))),
            overlayCase("overlay-connected-100", Sample.r.name, 100, low: false),
            overlayCase("overlay-connected-50", Sample.r.name, 50, low: false),
            overlayCase("overlay-low-25", Sample.l.name, 25, low: true),
            overlayCase("overlay-low-0", Sample.l.name, 0, low: true),
            overlayCase("overlay-gamepad-60", "Xbox One", 60, low: false),
            Case(name: "sheet-partial", size: sheetSize, view: AnyView(sheet([.button("ZR"), .button("R")], fromAdd: true))),
            Case(name: "sheet-warning", size: sheetSize, view: AnyView(sheet([.button("A")], dropsStick: true))),
        ]
    }

    private static func overlayCase(_ name: String, _ device: String, _ level: Int, low: Bool) -> Case {
        Case(name: name, size: CGSize(width: 340, height: 100),
             view: AnyView(ConnectionOverlayView(content: OverlayContent(name: device, level: level, low: low))
                .frame(width: 340, height: 100)))
    }

    @MainActor
    static func run(into directory: URL) async {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var kept: [NSWindow] = []
        for item in cases {
            for (scheme, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let window = NSWindow(contentRect: CGRect(origin: .zero, size: item.size),
                                      styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
                window.toolbarStyle = .unified
                window.appearance = NSAppearance(named: appearance)
                window.contentViewController = NSHostingController(rootView: item.view)
                window.setContentSize(item.size)
                // Never ordered front: nothing appears on screen and the user's focus stays (UI.yaml previews.rendering).
                window.contentView?.layoutSubtreeIfNeeded()
                try? await Task.sleep(for: .milliseconds(900))
                if let view = window.contentView.flatMap({ $0.superview ?? $0 }),
                   let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                    view.cacheDisplay(in: view.bounds, to: bitmap)
                    try? bitmap.representation(using: .png, properties: [:])?
                        .write(to: directory.appendingPathComponent("\(item.name)-\(scheme).png"))
                }
                window.isReleasedWhenClosed = false
                window.orderOut(nil)
                kept.append(window)
            }
        }
        NSApp.terminate(nil)
    }
}

/// Debug builds only, for looking at the real overlay panel with `screencapture`
/// (the SwiftUI snapshots above cannot show the glass). Neither mode takes focus.
enum OverlayProbe {
    /// The demo's objects must outlive `demo()`: the overlay's timers hold it weakly.
    nonisolated(unsafe) private static var kept: (StatusMenu, ConnectionOverlay)?
    nonisolated(unsafe) private static var backdropPanel: NSPanel?

    /// A busy photo stand-in (no photo is at hand): seeded blobs and fine lines in many colours.
    private struct Busy: View {
        var body: some View {
            Canvas { context, size in
                var seed: UInt64 = 7
                func next() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
                for _ in 0..<260 {
                    let r = 4 + next() * 28
                    let rect = CGRect(x: next() * size.width - r, y: next() * size.height - r, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(Color(hue: next(), saturation: 0.4 + next() * 0.6, brightness: 0.2 + next() * 0.8)))
                }
                for i in 0..<60 {
                    var line = Path(); line.move(to: CGPoint(x: Double(i) * size.width / 60, y: 0)); line.addLine(to: CGPoint(x: next() * size.width, y: size.height))
                    context.stroke(line, with: .color(.white.opacity(0.5)), lineWidth: 1)
                }
            }
        }
    }

    /// `--overlay-demo <name> <level> <light|dark> [white|black|gray|photo] `: the real pill under the real
    /// status item for 12 s, optionally over a backdrop panel just below the menu bar.
    @MainActor static func demo(_ arguments: [String]) -> Bool {
        guard let flag = arguments.firstIndex(of: "--overlay-demo"), arguments.count > flag + 3 else { return false }
        let name = arguments[flag + 1], level = Int(arguments[flag + 2]) ?? 100
        NSApp.appearance = NSAppearance(named: arguments[flag + 3] == "dark" ? .darkAqua : .aqua)
        let menu = StatusMenu(onSettings: {}, onGrant: {}, onQuit: {})
        let rest = Array(arguments.dropFirst(flag + 4))
        let overlay = ConnectionOverlay(anchor: { menu.itemFrame })
        kept = (menu, overlay)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if let backdrop = rest.first, let item = menu.itemFrame {
                let view: AnyView = backdrop == "white" ? AnyView(Color.white) : backdrop == "black" ? AnyView(Color.black) : backdrop == "gray" ? AnyView(Color(red: 0x1a/255, green: 0x1a/255, blue: 0x1a/255)) : AnyView(Busy())
                let panel = NSPanel(contentRect: CGRect(x: item.midX - 250, y: item.minY - 200, width: 500, height: 200),
                                    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
                panel.level = .mainMenu
                panel.ignoresMouseEvents = true
                panel.isReleasedWhenClosed = false
                panel.contentView = NSHostingView(rootView: view)
                panel.orderFrontRegardless()
                backdropPanel = panel
            }
            overlay.show(OverlayContent(name: name, level: level, low: level <= Config.standard.batteryLowPercent), duration: 10)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 13) { NSApp.terminate(nil) }
        return true
    }
}

/// The one entry of the debug probes, asked once at start: `--snapshot` or an overlay probe on the command line
/// starts it and the app then does nothing else. Neither opens the user's real settings file.
enum DebugProbes {
    @MainActor static func start(_ arguments: [String]) -> Bool {
        if let directory = Snapshots.directory(in: arguments) {
            Task { @MainActor in await Snapshots.run(into: directory) }
            return true
        }
        if PointerProbe.start(arguments) { return true }
        if LiveCheck.start(arguments) { return true }
        return OverlayProbe.demo(arguments)
    }
}
#endif
