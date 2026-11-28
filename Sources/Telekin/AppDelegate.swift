import AppKit
import SwiftUI
import TelekinCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menu: StatusMenu?
    private var settingsWindow: NSWindow?
    private var hid: JoyConHID?
    private lazy var overlay = ConnectionOverlay(anchor: { [weak self] in self?.menu?.itemFrame })
    private var gameWatcher: GameWatcher?
    /// Latest stick positions, for continuous actions. Not in the store: they change with every report.
    private var sticks = StickPositions()
    private var gamepads: GamepadInput?
    private var frontApp: FrontApp?
    private var settingsClosing: NSObjectProtocol?
    /// Set when the normal start runs. A debug probe run returns before it, and its quit must not create the store.
    private var started = false
    // Lazy so the debug probe modes (snapshots, overlay probes) never open the user's real files (the settings file and the
    // label cache): nothing but the normal start and its quit touches the store.
    private lazy var store = Store(file: SettingsFile(url: FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Telekin/settings.json")),
        labelCache: LabelCacheFile(url: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Telekin/gamepad-labels.json")),
        ownBundleID: AppCatalog.own)

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if DebugProbes.start(CommandLine.arguments) { return }
        #endif
        started = true
        menu = StatusMenu(onSettings: { [weak self] in self?.showSettings() },
                          onGrant: { [weak self] in self?.store.send(.grantAccessRequested) },
                          onQuit: { NSApp.terminate(nil) })
        let output = ActionOutput(stick: { [weak self] id in
            guard let self else { return .zero }
            return sticks.read(by: id, in: store.state)
        })
        store.perform = { [weak self] action in
            // The case name tells what happened; its payload holds the key combination and the app's identifier.
            let kind = String(describing: action).prefix { $0 != "(" }
            log("output: \(kind)", private: String(String(describing: action).dropFirst(kind.count)))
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
                LoginItem.set(enabled: enabled)
                self?.store.send(.openAtLoginReported(LoginItem.isEnabled))
            case .openAccessibilitySettings: Permission.openSystemSettings()
            default: break
            }
            output.perform(action)
        }
        let deadZone: (DeviceType) -> Int = { [store] type in store.state.deadZonePercent(for: type) }
        let batteryLog = BatteryLogFile()
        hid = JoyConHID(deadZone: deadZone, stickMode: { [store] type in store.state.stickMode(for: type) },
                        onBattery: { entry, type in batteryLog.record(entry, of: type) }) { [weak self] event in
            self?.handle(event)
        }
        hid?.start()
        gamepads = GamepadInput(deadZone: deadZone) { [weak self] event in self?.handle(event) }
        store.send(.genericLabelsDescribed(GamepadInput.genericLabels()))
        gamepads?.start()
        gameWatcher = GameWatcher { [weak self] running in self?.hid?.gameChanged(running) }
        gameWatcher?.start()
        frontApp = FrontApp { [weak self] bundleID in self?.store.send(.frontAppChanged(bundleID)) }
        frontApp?.start()
        AppCatalog.watch { [weak self] in
            guard let self, store.settingsShown else { return }
            let (apps, directory) = appsAndIcons()
            store.setRunningApps(apps, directory: directory)
        }

        store.send(.openAtLoginReported(LoginItem.isEnabled))
        store.send(.appStarted(firstStart: FirstStart.consume(), granted: Permission.granted()))
        menu?.show(permissionGranted: store.state.permissionGranted)
        Permission.watch { [weak self] granted in
            guard let self, granted != store.state.permissionGranted else { return }
            log("permission \(granted ? "granted" : "missing")")
            store.send(.permissionChecked(granted: granted))
            menu?.show(permissionGranted: granted)
        }
    }

    /// Releases every held key and mouse button before the app exits, so
    /// nothing stays pressed in macOS.
    func applicationWillTerminate(_ notification: Notification) {
        // A debug probe run never started: creating the store here would load the real settings file and cache.
        guard started else { return }
        store.send(.quit)
    }

    private func handle(_ event: DeviceEvent) {
        sticks.record(event)
        if let reducerEvent = event.reducerEvent { store.send(reducerEvent) }
    }

    /// The running apps and the icons of those and of the known apps: read when the apps can change, then handed to
    /// the views as values.
    private func appsAndIcons() -> ([RunningApp], AppDirectory) {
        let apps = AppCatalog.running()
        return (apps, AppCatalog.directory(of: Array(Set(apps.map(\.bundleID) + store.state.apps.map(\.bundleID)))))
    }

    private func showSettings() {
        // Opening tells the hidden views once; the running apps are read now, not in a view body.
        let wasHidden = settingsWindow?.isVisible != true
        if wasHidden {
            let (apps, directory) = appsAndIcons()
            store.setSettingsShown(true, runningApps: apps, directory: directory)
        }
        if settingsWindow == nil {
            // The style is set at creation and the view attached after it: with NSWindow(contentViewController:) and a
            // styleMask change afterwards the pages' navigationTitle never reached the first window ("Untitled").
            // No window.title here: the pages set it, and a title set here would win.
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 520),
                                  styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            // A hosting view of its own, not an NSHostingController: it skips the redundant arrow cursor sets.
            window.contentView = SettingsCursor.hostingView(SettingsView(store: store))
            window.toolbarStyle = .unified
            window.setContentSize(NSSize(width: 1000, height: 520))
            window.isReleasedWhenClosed = false
            window.center()
            // The app the user is back in must count as in front at once (FrontAppChanges): read it again now and
            // once the focus has moved.
            settingsClosing = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main
            ) { [weak self] _ in
                self?.store.setSettingsShown(false, runningApps: [])
                self?.frontApp?.refresh()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.frontApp?.refresh() }
            }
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
