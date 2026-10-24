"""Instruments a telekin checkout (path as argument) to measure the first Settings opening.

TELEKIN_PROBE_MODE picks what the app does 1 s after launch (the permission
opening at launch is suppressed; settings must come from TELEKIN_PROBE_SETTINGS, never Bo's own file;
HID input and event output are off in every mode):
  none        nothing (memory baseline)
  empty       first window: an empty SwiftUI view (Text), timed and shown
  sidebar     Sidebar alone in a hosting controller, timed and shown
  detail      DeviceDetail (first device) alone, timed and shown
  full        SettingsView, timed and shown
  hidden      SettingsView built, not shown (memory/CPU of a preloaded window)
  klayout     cost of KeyboardLayout.letters + digits + punctuation (UCKeyTranslate), 20 calls
  preload     SettingsView built hidden, shown 3 s later; the show is timed
Each timed step logs "PROBE <mode> <step> <ms>": hosting = view + controller,
window = NSWindow created and controller attached, layout = view layout
before showing, show = makeKeyAndOrderFront, draw = displayIfNeeded.
Usage: python3 probe/settings-first-open.py <checkout>
"""
import sys

root = sys.argv[1] + "/Sources/Telekin/"
a = open(root + "AppDelegate.swift").read()
a = a.replace("    private let store = Store(file: SettingsFile(url: FileManager.default",
              "    let store = Store(file: SettingsFile(url: ProcessInfo.processInfo.environment[\"TELEKIN_PROBE_SETTINGS\"].map { URL(fileURLWithPath: $0) } ?? FileManager.default", 1)
a = a.replace("            .appendingPathComponent(\"Telekin/settings.json\")))",
              "            .appendingPathComponent(\"Telekin/settings.json\")))\n    var probeWindows: [NSWindow] = []", 1)
a = a.replace("if case .openSettings = action { self?.showSettings() }",
              'if case .openSettings = action, ProcessInfo.processInfo.environment["TELEKIN_PROBE_MODE"] == nil { self?.showSettings() }', 1)
# Probe instances run beside the installed app: no Joy-Con input, no posted key or mouse events.
a = a.replace("        hid?.start()\n", '        if ProcessInfo.processInfo.environment["TELEKIN_PROBE_MODE"] == nil { hid?.start() }\n', 1)
a = a.replace("            output.perform(action)\n", '            if ProcessInfo.processInfo.environment["TELEKIN_PROBE_MODE"] == nil { output.perform(action) }\n', 1)
a = a.replace("        RunLoop.main.add(permissionTimer, forMode: .common)\n", """        RunLoop.main.add(permissionTimer, forMode: .common)
        if let mode = ProcessInfo.processInfo.environment["TELEKIN_PROBE_MODE"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in probeRun(mode) }
        }
""", 1)
open(root + "AppDelegate.swift", "w").write(a)
open(root + "Probe.swift", "w").write('''import AppKit
import SwiftUI
import TelekinCore

extension AppDelegate {
    func probeRun(_ mode: String) {
        func ms(_ since: CFAbsoluteTime) -> String { String(format: "%.0f", (CFAbsoluteTimeGetCurrent() - since) * 1000) }
        func step(_ name: String, _ since: CFAbsoluteTime) { log("PROBE \\(mode) \\(name) \\(ms(since))") }
        let first = store.state.devices.first(where: \\.configured)
        let view: AnyView
        switch mode {
        case "none": return
        case "klayout":
            let t = CFAbsoluteTimeGetCurrent()
            for _ in 0..<20 { _ = KeyboardLayout.letters.count + KeyboardLayout.digits.count + KeyboardLayout.punctuation.count }
            log(String(format: "PROBE klayout per call %.2f ms", (CFAbsoluteTimeGetCurrent() - t) * 1000 / 20))
            return
        case "empty": view = AnyView(Text("hello"))
        case "sidebar": view = AnyView(Sidebar(store: store, selection: .constant(.device(first!.deviceType))))
        case "detail": view = AnyView(DeviceDetail(known: first!, store: store))
        default: view = AnyView(SettingsView(store: store))
        }
        var t = CFAbsoluteTimeGetCurrent()
        let host = NSHostingController(rootView: view)
        step("hosting", t)
        t = CFAbsoluteTimeGetCurrent()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 520),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.contentViewController = host
        window.toolbarStyle = .unified
        window.setContentSize(NSSize(width: 1000, height: 520))
        window.isReleasedWhenClosed = false
        window.center()
        probeWindows.append(window)
        step("window", t)
        t = CFAbsoluteTimeGetCurrent()
        host.view.layoutSubtreeIfNeeded()
        step("layout", t)
        if mode == "hidden" { return }
        func show() {
            var t = CFAbsoluteTimeGetCurrent()
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            step("show", t)
            t = CFAbsoluteTimeGetCurrent()
            window.displayIfNeeded()
            step("draw", t)
        }
        if mode == "preload" { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { show() } } else { show() }
    }
}
''')
