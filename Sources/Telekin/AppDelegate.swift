import AppKit
import ServiceManagement
import SwiftUI
import TelekinCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menu: StatusMenu?
    private var settingsWindow: NSWindow?
    private var hid: JoyConHID?
    /// Latest stick position per device type, for continuous actions.
    private var sticks: [DeviceType: StickVector] = [:]
    private let store = Store(file: SettingsFile(url: FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Telekin/settings.json")))

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if let directory = Snapshots.directory(in: CommandLine.arguments) {
            Task { @MainActor in await Snapshots.run(into: directory) }
            return
        }
        #endif
        menu = StatusMenu(onSettings: { [weak self] in self?.showSettings() },
                          onQuit: { NSApp.terminate(nil) })
        let output = ActionOutput(stick: { [weak self] id in
            guard let self, let owner = store.state.devices.first(where: { $0.mappings.contains { $0.id == id } })
            else { return .zero }
            return sticks[owner.deviceType] ?? .zero
        })
        store.perform = { [weak self] action in
            log("output: \(action)")
            // The permission explanation is the banner in Settings, shown while the grant is missing.
            if case .openSettings = action { self?.showSettings() }
            output.perform(action)
        }
        hid = JoyConHID(deadZone: { [store] type in
            let deadZone = store.known(type)?.deadZonePercent ?? Config.standard.defaultDeadZonePercent
            return store.state.recording?.deviceType == type ? Config.standard.recordingDeadZone(deadZone) : deadZone
        }) { [weak self] event in
            self?.handle(event)
        }
        hid?.start()

        store.send(.setOpenAtLogin(SMAppService.mainApp.status == .enabled))
        let firstStart = !UserDefaults.standard.bool(forKey: "launchedBefore")
        UserDefaults.standard.set(true, forKey: "launchedBefore")
        store.send(.appStarted(firstStart: firstStart, granted: Permission.granted()))
        menu?.show(permissionGranted: store.state.permissionGranted)
        // Checked at short intervals: the grant can change any time in System Settings.
        let permissionTimer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            let granted = Permission.granted()
            guard granted != store.state.permissionGranted else { return }
            log("permission \(granted ? "granted" : "missing")")
            store.send(.permissionChecked(granted: granted))
            menu?.show(permissionGranted: granted)
        }
        RunLoop.main.add(permissionTimer, forMode: .common)
    }

    /// Opening the app again (Finder, `open`) shows Settings; there is no Dock icon to click.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    /// Releases every held key and mouse button before the app exits, so
    /// nothing stays pressed in macOS.
    func applicationWillTerminate(_ notification: Notification) {
        store.send(.quit)
    }

    private func handle(_ event: JoyConHID.Event) {
        switch event {
        case let .connected(type): store.send(.deviceConnected(type))
        case let .disconnected(type): store.send(.deviceDisconnected(type))
        case let .pressed(type, input): store.send(.inputPressed(type, input))
        case let .released(type, input): store.send(.inputReleased(type, input))
        case let .stick(type, vector): sticks[type] = vector
        }
    }

    private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(store: store)))
            window.title = "Telekin Settings"
            window.styleMask = [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
            window.toolbarStyle = .unified
            window.setContentSize(NSSize(width: 1000, height: 520))
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
