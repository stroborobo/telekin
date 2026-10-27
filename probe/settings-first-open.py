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
  switch      SettingsView shown, then 6 switches between the two device pages and 2 to General and back,
              each timed ("PROBE switch to <page> <ms>": notification sets SettingsView.selection, then
              layoutSubtreeIfNeeded + displayIfNeeded; "settle" = until the main queue is idle again)
  follow      SettingsView shown; a new row is added ("+"), then the first row gets a three-modifier chain X+Y+B
              (moves to the last layer); PNGs of the window before and after each in
              $TELEKIN_PROBE_PNG (P6: selected, scrolled into view, highlighted)
  preload     SettingsView built hidden, shown 3 s later; the show is timed
Each timed step logs "PROBE <mode> <step> <ms>": hosting = view + controller,
window = NSWindow created and controller attached, layout = view layout
before showing, show = makeKeyAndOrderFront, draw = displayIfNeeded.
Windows are invisible (alpha 0, no mouse events) and never activate the app, so they stay out of the way.
Usage: python3 probe/settings-first-open.py <checkout>
"""
import sys

root = sys.argv[1] + "/Sources/Telekin/"
a = open(root + "AppDelegate.swift").read()
# A probe never touches Bo's real settings file: the path is required and must not be the real one.
a = a.replace("""    private let store = Store(file: SettingsFile(url: FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Telekin/settings.json")))""",
              """    let store = Store(file: SettingsFile(url: probeSettingsURL()))
    var probeWindows: [NSWindow] = []""", 1)
a += """

private func probeSettingsURL() -> URL {
    guard let path = ProcessInfo.processInfo.environment["TELEKIN_PROBE_SETTINGS"] else {
        fatalError("TELEKIN_PROBE_SETTINGS missing: a probe never uses the real settings file")
    }
    let real = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Telekin")
    guard !URL(fileURLWithPath: path).resolvingSymlinksInPath().path.hasPrefix(real.resolvingSymlinksInPath().path) else {
        fatalError("TELEKIN_PROBE_SETTINGS points into the real settings folder")
    }
    return URL(fileURLWithPath: path)
}
"""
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
v = open(root + "SettingsView.swift").read()
hook = """        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("probe.select"))) { note in
            if let name = note.object as? String { selection = name == "General" ? .general : .device(DeviceType(name: name)) }
        }
"""
anchor = "        .sheet(isPresented"
assert anchor in v
open(root + "SettingsView.swift", "w").write(v.replace(anchor, hook + anchor, 1))
open(root + "Probe.swift", "w").write('''import AppKit
import SwiftUI
import TelekinCore

extension AppDelegate {
    func probeFollow() {
        let dir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TELEKIN_PROBE_PNG"] ?? "/private/tmp/claude-501/follow")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let host = NSHostingController(rootView: SettingsView(store: store))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 560),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.contentViewController = host
        window.toolbarStyle = .unified
        window.setContentSize(NSSize(width: 1000, height: 560))
        window.center()
        probeWindows.append(window)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderFront(nil)
        let type = store.state.devices.first(where: \\.configured)!.deviceType
        func shot(_ name: String) {
            guard let view = window.contentView.flatMap({ $0.superview ?? $0 }),
                  let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\\(name).png"))
            func scrollViews(_ v: NSView) -> [NSScrollView] { (v as? NSScrollView).map { [$0] } ?? v.subviews.flatMap(scrollViews) }
            let offsets = scrollViews(view).map { String(format: "y=%.0f of %.0f", $0.contentView.bounds.origin.y, $0.documentView?.frame.height ?? 0) }
            log("PROBE shot \\(name) scroll \\(offsets) follow \\(String(describing: self.store.follow?.rowID)) selected-row-count \\(self.store.known(type)?.mappings.count ?? -1)")
        }
        func at(_ t: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: f) }
        at(1.5) { shot("1-initial") }
        at(2) { self.store.addMapping(to: self.store.known(type)!) }
        at(3.5) { shot("2-added") }
        at(4) {
            let id = self.store.known(type)!.mappings.first!.id
            log("PROBE moving \\(id) modifiers \\(self.store.known(type)!.mappings.first!.modifiers)")
            self.store.send(.setChain(id, modifiers: [.button("X"), .button("Y"), .button("B")], input: .button("A")))
        }
        at(5.5) { shot("3-moved") }
    }

    func probeSwitch() {
        let host = NSHostingController(rootView: SettingsView(store: store))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 520),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.contentViewController = host
        window.toolbarStyle = .unified
        window.center()
        probeWindows.append(window)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderFront(nil)
        window.displayIfNeeded()
        let names = store.state.devices.filter(\\.configured).map(\\.deviceType.name)
        let sequence = [names[1], names[0], names[1], names[0], names[1], names[0], "General", names[0], "General", names[1]]
        func next(_ i: Int) {
            guard i < sequence.count else { return }
            let t = CFAbsoluteTimeGetCurrent()
            NotificationCenter.default.post(name: Notification.Name("probe.select"), object: sequence[i])
            host.view.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            let t1 = CFAbsoluteTimeGetCurrent()
            DispatchQueue.main.async {
                let t2 = CFAbsoluteTimeGetCurrent()
                log(String(format: "PROBE switch to \\(sequence[i]) %.0f ms settle %.0f ms title \\(window.title)", (t1 - t) * 1000, (t2 - t) * 1000))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { next(i + 1) }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { next(0) }
    }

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
        if mode == "switch" { probeSwitch(); return }
        if mode == "follow" { probeFollow(); return }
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
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.orderFront(nil)
            step("show", t)
            t = CFAbsoluteTimeGetCurrent()
            window.displayIfNeeded()
            step("draw", t)
        }
        if mode == "preload" { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { show() } } else { show() }
    }
}
''')
