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
                window.orderFrontRegardless()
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
#endif
