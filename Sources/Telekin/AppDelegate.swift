import AppKit
import Combine
import ServiceManagement
import SwiftUI
import TelekinCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menu: StatusMenu?
    private var settingsWindow: NSWindow?
    private var hid: JoyConHID?
    private lazy var overlay = ConnectionOverlay(anchor: { [weak self] in self?.menu?.itemFrame })
    private var gameWatcher: GameWatcher?
    private var stickModeWatch: AnyCancellable?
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
                          onQuit: { NSApp.terminate(nil) })
        let output = ActionOutput(stick: { [weak self] id in
            guard let self, let owner = store.state.devices.first(where: { $0.mappings.contains { $0.id == id } })
            else { return .zero }
            let key = owner.mappings.first { $0.id == id }?.input?.stickID ?? ""
            return sticks[owner.deviceType]?[key] ?? .zero
        })
        store.perform = { [weak self] action in
            log("output: \(action)")
            // The permission explanation is the banner in Settings, shown while the grant is missing.
            if case .openSettings = action { self?.showSettings() }
            if case let .showConnectionOverlay(name, level, low, delay) = action {
                self?.overlay.show(OverlayContent(name: name, level: level, low: low), delay: delay)
            }
            output.perform(action)
        }
        hid = JoyConHID(deadZone: { [store] type in
            let deadZone = store.known(type)?.deadZonePercent ?? Config.standard.defaultDeadZonePercent
            return store.state.recording?.deviceType == type ? Config.standard.recordingDeadZone(deadZone) : deadZone
        }, stickMode: { [store] type in store.known(type)?.stickMode ?? .precise }) { [weak self] event in
            self?.handle(event)
        }
        hid?.start()
        gamepads = GamepadInput(deadZone: { [store] type in
            let deadZone = store.known(type)?.deadZonePercent ?? Config.standard.defaultDeadZonePercent
            return store.state.recording?.deviceType == type ? Config.standard.recordingDeadZone(deadZone) : deadZone
        }) { [weak self] event in self?.handle(event) }
        gamepads?.start()
        gameWatcher = GameWatcher { [weak self] running in self?.hid?.gameChanged(running) }
        gameWatcher?.start()
        // A stick mode changed in Settings switches the connected Joy-Con's report mode at once.
        stickModeWatch = store.$state
            .map { Dictionary(uniqueKeysWithValues: $0.devices.map { ($0.deviceType, $0.stickMode) }) }
            .removeDuplicates()
            .dropFirst()
            // @Published fires before the value changes; look again on the next turn.
            .receive(on: DispatchQueue.main)
            .sink { [weak self] modes in modes.keys.forEach { self?.hid?.stickModeChanged(for: $0) } }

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
        case let .stick(type, vector): sticks[type, default: [:]][""] = vector
        case let .stickOf(type, id, vector): sticks[type, default: [:]][id] = vector
        case let .batteryRead(type, level): store.send(.batteryRead(type, level: level))
        }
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
