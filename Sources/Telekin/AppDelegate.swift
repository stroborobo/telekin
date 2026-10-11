import AppKit
import TelekinCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menu: StatusMenu?
    private var settingsWindow: NSWindow?
    private var hid: JoyConHID?
    private var lastStickLog = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu = StatusMenu(onSettings: { [weak self] in self?.showSettings() },
                          onQuit: { NSApp.terminate(nil) })
        hid = JoyConHID(deadZone: { _ in Config.standard.defaultDeadZonePercent }) { [weak self] event in
            self?.handle(event)
        }
        hid?.start()
    }

    private func handle(_ event: JoyConHID.Event) {
        switch event {
        case .connected, .disconnected: break
        case let .pressed(type, input): log("\(type.name) pressed \(input.name)")
        case let .released(type, input): log("\(type.name) released \(input.name)")
        case let .stick(type, vector):
            guard Date().timeIntervalSince(lastStickLog) > 0.2 else { return }
            lastStickLog = Date()
            log(String(format: "\(type.name) stick x=%.2f y=%.2f", vector.x, vector.y))
        }
    }

    private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 480),
                                  styleMask: [.titled, .closable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "Telekin Settings"
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
