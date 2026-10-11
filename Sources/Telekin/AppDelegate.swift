import AppKit
import SwiftUI
import TelekinCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menu: StatusMenu?
    private var settingsWindow: NSWindow?
    private var hid: JoyConHID?
    private let store = Store(file: SettingsFile(url: FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Telekin/settings.json")))

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu = StatusMenu(onSettings: { [weak self] in self?.showSettings() },
                          onQuit: { NSApp.terminate(nil) })
        let output = ActionOutput()
        store.perform = { action in
            log("output: \(action)")
            output.perform(action)
        }
        hid = JoyConHID(deadZone: { [store] type in
            store.known(type)?.deadZonePercent ?? Config.standard.defaultDeadZonePercent
        }) { [weak self] event in
            self?.handle(event)
        }
        hid?.start()
    }

    private func handle(_ event: JoyConHID.Event) {
        switch event {
        case let .connected(type): store.send(.deviceConnected(type))
        case let .disconnected(type): store.send(.deviceDisconnected(type))
        case let .pressed(type, input): store.send(.inputPressed(type, input))
        case let .released(type, input): store.send(.inputReleased(type, input))
        case .stick: break
        }
    }

    private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(store: store)))
            window.title = "Telekin Settings"
            window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
            window.setContentSize(NSSize(width: 760, height: 480))
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
