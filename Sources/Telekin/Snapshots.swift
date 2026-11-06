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
        var left = KnownDeviceType(deviceType: Sample.l, deadZonePercent: 15)
        left.connectedCount = 1
        var unplugged = populated
        unplugged.connectedCount = 0
        var leftConfigured = left
        leftConfigured.configured = true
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
            Case(name: "device-statuses", size: page, view: AnyView(Telekin.page(Sample.statuses))),
            Case(name: "device-selected", size: page,
                 view: AnyView(Telekin.page(populated, selection: populated.mappings[1].id))),
            Case(name: "device-new-row", size: page,
                 view: AnyView(Telekin.page(Sample.device(populated.mappings + [fresh]), selection: fresh.id))),
            Case(name: "device-key-recording", size: page,
                 view: AnyView(Telekin.page(populated, keyRecordingRow: Sample.dictation.id))),
            Case(name: "device-no-permission", size: page, view: AnyView(Telekin.page(populated, granted: false))),
            Case(name: "device-empty", size: page, view: AnyView(Telekin.page(Sample.device([])))),
            overlayCase("overlay-connected-8", Sample.r.name, 8, low: false),
            overlayCase("overlay-connected-4", Sample.r.name, 4, low: false),
            overlayCase("overlay-low-2", Sample.l.name, 2, low: true),
            overlayCase("overlay-low-0", Sample.l.name, 0, low: true),
            Case(name: "sheet-partial", size: sheetSize, view: AnyView(sheet([.button("ZR"), .button("R")], fromAdd: true))),
            Case(name: "sheet-warning", size: sheetSize, view: AnyView(sheet([.button("A")], dropsFreeStick: true))),
        ]
    }

    private static func overlayCase(_ name: String, _ device: String, _ level: Int, low: Bool) -> Case {
        Case(name: name, size: CGSize(width: 340, height: 100),
             view: AnyView(ConnectionOverlayView(content: OverlayContent(name: device, level: level, low: low))
                .background(.regularMaterial, in: Capsule())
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
                // Never ordered front: nothing appears on screen and Bo's focus stays (UI.yaml previews.rendering).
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

    /// `--overlay-demo <name> <level> <light|dark> [white|black|gray|photo] [variant]`: the real pill under the real
    /// status item for 12 s, optionally over a backdrop panel just below the menu bar and with a glass variant.
    @MainActor static func demo(_ arguments: [String]) -> Bool {
        guard let flag = arguments.firstIndex(of: "--overlay-demo"), arguments.count > flag + 3 else { return false }
        let name = arguments[flag + 1], level = Int(arguments[flag + 2]) ?? 8
        NSApp.appearance = NSAppearance(named: arguments[flag + 3] == "dark" ? .darkAqua : .aqua)
        let menu = StatusMenu(onSettings: {}, onQuit: {})
        let rest = Array(arguments.dropFirst(flag + 4))
        let overlay = ConnectionOverlay(anchor: { menu.itemFrame }, variant: rest.dropFirst().first.flatMap { Int($0) } ?? Glass.systemPillVariant)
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
            overlay.show(OverlayContent(name: name, level: level, low: level <= Config.standard.batteryLowLevel), duration: 10)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 13) { NSApp.terminate(nil) }
        return true
    }

    /// `--glass-sheet`: every glass variant as the real pill, 4 columns, over a light/dark striped backdrop,
    /// top left of the main screen, for 15 s. The number under a pill is its variant.
    @MainActor static func sheet(_ arguments: [String]) -> Bool {
        guard arguments.contains("--glass-sheet"), let screen = NSScreen.main else { return false }
        let cell = CGSize(width: 260, height: 86), columns = 4, rows = 5
        let area = CGRect(x: screen.frame.minX + 20, y: screen.visibleFrame.maxY - 20 - cell.height * CGFloat(rows),
                          width: cell.width * CGFloat(columns), height: cell.height * CGFloat(rows))
        func panel(_ frame: CGRect, level: NSWindow.Level, _ content: NSView) -> NSPanel {
            let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = level
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.ignoresMouseEvents = true
            panel.isReleasedWhenClosed = false
            panel.contentView = content
            panel.orderFrontRegardless()
            return panel
        }
        let backdrop = NSHostingView(rootView: HStack(spacing: 0) {
            ForEach(0..<columns, id: \.self) { column in
                VStack(spacing: 0) {
                    ForEach(0..<rows, id: \.self) { row in
                        ZStack {
                            LinearGradient(colors: (column + row) % 2 == 0 ? [.white, .blue.opacity(0.5)] : [.black, .orange.opacity(0.7)],
                                           startPoint: .leading, endPoint: .trailing)
                            Text("sharp text behind the glass " + String(repeating: "Telekin ", count: 3))
                                .font(.system(size: 9)).foregroundStyle(.gray).lineLimit(1)
                        }
                        .frame(width: cell.width, height: cell.height)
                    }
                }
            }
        })
        var kept: [NSPanel] = [panel(area, level: .statusBar, backdrop)]
        for variant in 0..<20 {
            let origin = CGPoint(x: area.minX + CGFloat(variant % columns) * cell.width + 12,
                                 y: area.maxY - CGFloat(variant / columns + 1) * cell.height + 28)
            let host = NSHostingView(rootView: ConnectionOverlayView(content: OverlayContent(name: Sample.r.name, level: 8, low: false)))
            host.frame = CGRect(origin: .zero, size: ConnectionOverlay.size)
            let glass = Glass.view(cornerRadius: ConnectionOverlay.size.height / 2, variant: variant, content: host)
            kept.append(panel(CGRect(origin: origin, size: ConnectionOverlay.size), level: .popUpMenu, glass))
            let label = NSTextField(labelWithString: "variant \(variant)")
            label.font = .systemFont(ofSize: 11, weight: .bold)
            label.textColor = .systemRed
            kept.append(panel(CGRect(x: origin.x, y: origin.y - 20, width: 100, height: 16), level: .popUpMenu, label))
        }
        objc_setAssociatedObject(NSApp as Any, "sheet", kept, .OBJC_ASSOCIATION_RETAIN)
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { NSApp.terminate(nil) }
        return true
    }
}
#endif
