import AppKit
import ServiceManagement
import SwiftUI
import TelekinCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menu: StatusMenu?
    private var settingsWindow: NSWindow?
    private var hid: JoyConHID?
    private lazy var overlay = ConnectionOverlay(anchor: { [weak self] in self?.menu?.itemFrame })
    private var gameWatcher: GameWatcher?
    /// Latest stick position per device type, for continuous actions.
    /// By device type and stick key; a Joy-Con's one stick has the key "".
    private var sticks: [DeviceType: [String: StickVector]] = [:]
    private var gamepads: GamepadInput?
    // Lazy so the debug probe modes (snapshots, overlay probes) never open Bo's real settings file.
    private lazy var store = Store(file: SettingsFile(url: FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Telekin/settings.json")))

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if let directory = Snapshots.directory(in: CommandLine.arguments) {
            Task { @MainActor in await Snapshots.run(into: directory) }
            return
        }
        if OverlayProbe.demo(CommandLine.arguments) { return }
        #endif
        menu = StatusMenu(onSettings: { [weak self] in self?.showSettings() },
                          onGrant: { [weak self] in self?.store.send(.grantAccessRequested) },
                          onQuit: { NSApp.terminate(nil) })
        let output = ActionOutput(stick: { [weak self] id in
            guard let self, let owner = store.state.devices.first(where: { $0.mappings.contains { $0.id == id } })
            else { return .zero }
            let key = owner.mappings.first { $0.id == id }?.input?.movedStick?.id ?? DeviceEvent.joyConStickID
            return sticks[owner.deviceType]?[key] ?? .zero
        })
        store.perform = { [weak self] action in
            log("output: \(action)")
            // The permission explanation is the banner in Settings, shown while the grant is missing.
            if case .openSettings = action { self?.showSettings() }
            if case let .showConnectionOverlay(name, level, low, delay) = action {
                self?.overlay.show(OverlayContent(name: name, level: level, low: low), delay: delay)
            }
            switch action {
            case let .startRecordingTimeout(id, after):
                DispatchQueue.main.asyncAfter(deadline: .now() + after) { [weak self] in
                    self?.store.send(.recordingTimedOut(id))
                }
            // The state already holds the new mode: switch the connected Joy-Con's report mode at once.
            case let .stickModeChanged(type): self?.hid?.stickModeChanged(for: type)
            case let .setLoginItem(enabled):
                do {
                    if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                } catch {
                    log("open at login: \(error.localizedDescription)")
                }
                self?.store.send(.openAtLoginReported(SMAppService.mainApp.status == .enabled))
            case .openAccessibilitySettings: Permission.openSystemSettings()
            default: break
            }
            output.perform(action)
        }
        let deadZone: (DeviceType) -> Int = { [store] type in
            let deadZone = store.known(type)?.settings?.deadZonePercent ?? Config.standard.defaultDeadZonePercent
            return store.state.recording?.deviceType == type ? Config.standard.recordingDeadZone(deadZone) : deadZone
        }
        hid = JoyConHID(deadZone: deadZone, stickMode: { [store] type in store.known(type)?.settings?.stickMode ?? .precise }) { [weak self] event in
            self?.handle(event)
        }
        hid?.start()
        gamepads = GamepadInput(deadZone: deadZone) { [weak self] event in self?.handle(event) }
        gamepads?.start()
        gameWatcher = GameWatcher { [weak self] running in self?.hid?.gameChanged(running) }
        gameWatcher?.start()

        store.send(.openAtLoginReported(SMAppService.mainApp.status == .enabled))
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

    /// Releases every held key and mouse button before the app exits, so
    /// nothing stays pressed in macOS.
    func applicationWillTerminate(_ notification: Notification) {
        store.send(.quit)
    }

    private func handle(_ event: DeviceEvent) {
        if case let .stick(type, id, vector) = event { sticks[type, default: [:]][id] = vector }
        if let reducerEvent = event.reducerEvent { store.send(reducerEvent) }
    }

    private func showSettings() {
        if settingsWindow == nil {
            // The style is set at creation and the view attached after it: with NSWindow(contentViewController:) and a
            // styleMask change afterwards the pages' navigationTitle never reached the first window ("Untitled").
            // No window.title here: the pages set it, and a title set here would win.
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 520),
                                  styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.contentViewController = NSHostingController(rootView: SettingsView(store: store))
            window.toolbarStyle = .unified
            window.setContentSize(NSSize(width: 1000, height: 520))
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        } else if settingsWindow?.isVisible == false {
            // Every opening applies the initial selection to the current devices. The view stays: building a new
            // one took ~0.4 s on each reopening.
            store.settingsReopened.send()
        }
        // This app has no Dock icon, so a menu bar click doesn't make it active by itself. The window goes
        // up first and the app is activated after it; the window is made key once more on the next turn, when
        // the activation has arrived. A SwiftUI Menu's pop-up takes no selection while its app is inactive, and
        // the first opening used to run exactly in that gap.
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async { [weak self] in self?.settingsWindow?.makeKey() }
    }
}
