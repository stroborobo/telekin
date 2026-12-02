import SwiftUI
import TelekinCore

/// SwiftUI offers no way to stop dragging the divider shut or the View menu command, so the sidebar's split
/// view item is told directly that it cannot collapse.
private struct SidebarLock: NSViewRepresentable {
    final class Anchor: NSView {
        private var observed: (item: NSSplitViewItem, observation: NSKeyValueObservation)?
        // The split view exists only after SwiftUI has built the window's view tree, hence the next run loop pass.
        override func viewDidMoveToWindow() { DispatchQueue.main.async { [weak self] in self?.lock() } }
        func lock() {
            guard let root = window?.contentView?.superview ?? window?.contentView else { return }
            func controller(in view: NSView) -> NSSplitViewController? {
                if let found = (view as? NSSplitView)?.delegate as? NSSplitViewController { return found }
                return view.subviews.lazy.compactMap(controller(in:)).first
            }
            guard let item = controller(in: root)?.splitViewItems.first, item !== observed?.item else { return }
            // SwiftUI sets canCollapse back to true when the page changes, so it is held at false.
            item.canCollapse = false
            observed = (item, item.observe(\.canCollapse) { item, _ in if item.canCollapse { item.canCollapse = false } })
        }
    }

    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ view: Anchor, context: Context) { view.lock() }
}

enum SidebarItem: Hashable {
    case device(DeviceType)
    case general
}

/// The Settings window: device types in the sidebar, General pinned at its
/// bottom, the selected page on the right.
struct SettingsView: View {
    @ObservedObject var store: Store
    /// The one source of truth: sidebar highlight, toolbar, title and page all read it.
    @State private var selection: SidebarItem
    @State private var confirmingRemoval = false
    /// The app the device pages show; nil for All Apps. One for the window, kept across device pages, All Apps
    /// whenever Settings opens; never stored and never following the app in front.
    @State private var scope: String?
    /// The app the confirmation asks about: the selected one (toolbar menu) or the one of the scope bar's context menu.
    @State private var appToRemove: KnownApp?

    init(store: Store, initialSelection: SidebarItem? = nil) {
        self.store = store
        _selection = State(initialValue: initialSelection ?? Self.rule(store.state.devices))
    }

    private static func rule(_ devices: [KnownDeviceType]) -> SidebarItem {
        initialSelection(of: devices).map { .device($0) } ?? .general
    }

    var body: some View {
        VStack(spacing: 0) {
            if let error = store.storageError {
                Text(error)
                    .foregroundStyle(.white)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.red)
            }
            // Always visible and fixed in width (UI.yaml window.sidebar.collapsible: false): fixed visibility, no
            // toolbar toggle, and one width so the divider can neither be dragged shut nor moved.
            NavigationSplitView(columnVisibility: .constant(.all)) {
                Sidebar(store: store, selection: $selection)
                    .toolbar(removing: .sidebarToggle)
                    .background(SidebarLock())
                    .navigationSplitViewColumnWidth(200)
            } detail: {
                switch selection {
                case let .device(type):
                    if let known = store.known(type) {
                        DeviceDetail(known: known, store: store, scope: $scope, removeApp: requestRemoval)
                    }
                case .general:
                    GeneralPage(store: store)
                }
            }
        }
        // A selected type that has gone (detected and unplugged, removed) is replaced by the initial rule.
        .onChange(of: store.state.devices.map(\.deviceType)) {
            if case let .device(type) = selection, store.known(type) == nil {
                selection = Self.rule(store.state.devices)
            }
        }
        .onReceive(store.settingsReopened) {
            selection = Self.rule(store.state.devices)
            scope = nil
        }
        // A removed app can't stay selected.
        .onChange(of: store.state.apps) {
            if let scope, !store.state.apps.contains(where: { $0.bundleID == scope }) { self.scope = nil }
        }
        .sheet(isPresented: Binding(
            get: { store.state.recording != nil },
            // Esc dismisses the sheet; the Cancel button has already ended the recording.
            set: { if !$0 { store.send(.cancelInputRecording(.escape)) } }
        )) {
            if let recording = store.state.recording, let known = store.known(recording.deviceType) {
                InputRecordingSheet(
                    runtime: known.runtime, chain: store.state.recordingChain,
                    startedAt: recording.startedAt, timeout: Config.standard.recordingTimeout,
                    dropsStick: store.state.recordingDropsStick,
                    canSetManually: recording.startedFromAdd,
                    cancel: { store.send(.cancelInputRecording(.button)) }, setManually: { store.send(.setRecordingManually) })
            }
        }
        // The toolbar belongs to the window, not to a page: switching pages must not reshape the title bar.
        .toolbar {
            ToolbarItem {
                Button { currentDevice.map { store.send(.plusPressed($0.deviceType, id: UUID(), forApp: scope)) } } label: { Label("Add Mapping", systemImage: "plus") }
                    .keyboardShortcut("n", modifiers: .command)
                    .disabled(currentDevice == nil)
            }
            ToolbarItem {
                let more = AppMenu.more(deviceConfigured: currentDevice?.configured == true, app: scopeApp)
                Menu {
                    ForEach(more.items, id: \.title) { item in
                        Button(item.title) {
                            switch item.action {
                            case .removeDevice: confirmingRemoval = true
                            case .removeApp: scopeApp.map(requestRemoval)
                            case .select, .add: break
                            }
                        }
                        .disabled(!item.enabled)
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
                .disabled(!more.enabled)
            }
        }
        .confirmationDialog("Remove \(currentDevice?.deviceType.name ?? "device") and all its mappings?",
                            isPresented: $confirmingRemoval) {
            if let device = currentDevice {
                Button("Remove \(mappings(device.mappings.count, "Mapping"))", role: .destructive) {
                    store.send(.removeDeviceType(device.deviceType))
                }
            }
        }
        .confirmationDialog("Remove “\(appToRemove?.shownName() ?? "app")” and its mappings?",
                            isPresented: Binding(get: { appToRemove != nil }, set: { if !$0 { appToRemove = nil } }),
                            presenting: appToRemove) { app in
            Button("Remove \(mappings(appMappingCount(app), "Mapping"))", role: .destructive) { removeApp(app) }
        } message: { app in
            Text("\(mappings(appMappingCount(app), "mapping")) for \(app.shownName()) go, on every controller. The mappings for All Apps stay.")
        }
        // Sidebar plus one full mapping row, so rows never get clipped.
        .frame(minWidth: 940, minHeight: 400)
    }

    /// The app the device page shows, while a device page is shown.
    private var scopeApp: KnownApp? {
        guard currentDevice != nil, let scope else { return nil }
        return store.state.apps.first { $0.bundleID == scope }
    }

    /// "1 Mapping", "3 Mappings".
    private func mappings(_ count: Int, _ noun: String) -> String { "\(count) \(noun)\(count == 1 ? "" : "s")" }

    private func appMappingCount(_ app: KnownApp) -> Int {
        store.state.devices.flatMap(\.mappings).filter { $0.forApp == app.bundleID }.count
    }

    /// Without mappings at once, else after the confirmation (the same from the toolbar and the scope bar).
    private func requestRemoval(_ app: KnownApp) {
        if appMappingCount(app) == 0 { removeApp(app) } else { appToRemove = app }
    }

    /// When the removed app was shown, All Apps is shown.
    private func removeApp(_ app: KnownApp) {
        store.send(.removeKnownApp(app.bundleID))
        if scope == app.bundleID { scope = nil }
    }

    private var currentDevice: KnownDeviceType? {
        if case let .device(type) = selection { return store.known(type) }
        return nil
    }
}

struct Sidebar: View {
    @ObservedObject var store: Store
    @Binding var selection: SidebarItem

    var body: some View {
        List(selection: Binding<SidebarItem?>(get: { selection }, set: { if let item = $0 { selection = item } })) {
            let configured = store.state.devices.filter(\.configured)
            let detected = store.state.devices.filter(\.detected)
            if !configured.isEmpty {
                Section("Configured") {
                    ForEach(configured, id: \.deviceType) { known in
                        HStack {
                            Label(known.deviceType.name, systemImage: "gamecontroller")
                            Spacer()
                            if known.connected {
                                Circle().fill(.green).frame(width: 8, height: 8)
                                    .help("Connected")
                                    .accessibilityLabel("Connected")
                            }
                        }
                        .tag(SidebarItem.device(known.deviceType))
                    }
                }
            }
            if !detected.isEmpty {
                Section("Detected") {
                    ForEach(detected, id: \.deviceType) { known in
                        HStack {
                            Label(known.deviceType.name, systemImage: "gamecontroller").foregroundStyle(.secondary)
                            Spacer()
                            Button("Set Up") {
                                store.send(.addMapping(known.deviceType, id: UUID()))
                                selection = .device(known.deviceType)
                            }
                            .buttonStyle(.borderless)
                        }
                        .tag(SidebarItem.device(known.deviceType))
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                selection = .general
            } label: {
                Label("General", systemImage: "gearshape")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(selection == .general ? Color.accentColor.opacity(0.25) : .clear,
                                in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(8)
            .accessibilityAddTraits(selection == .general ? .isSelected : [])
        }
    }
}

/// The Settings window's cursor: at every row hover change AppKit re-evaluates the cursor, the `cursorUpdate:` climbs
/// to the window's root hosting view, and that sets the arrow again although it is already showing. With a customized
/// pointer (Accessibility > Display > Pointer) each such set re-renders the pointer image, ~5 ms.
enum SettingsCursor {
    /// Skip only while the window is key: then this window set the current cursor itself. A cursor another window or
    /// app left behind (AppKit's `current` and the screen can disagree) is still put right by the next update.
    static func skipsUpdate(current: NSCursor, windowIsKey: Bool) -> Bool {
        windowIsKey && current === NSCursor.arrow
    }

    /// The window's content view. It replaces an NSHostingController, which bridged the pages' title and the toolbar to
    /// the window by itself; a bare hosting view does that only when asked.
    static func hostingView<Content: View>(_ content: Content) -> SettingsHostingView<Content> {
        let view = SettingsHostingView(rootView: content)
        view.sceneBridgingOptions = .all
        return view
    }
}

class SettingsHostingView<Content: View>: NSHostingView<Content> {
    // The three seams below let a test drive `cursorUpdate` without a key window or a real cursor.
    var windowIsKey: Bool { window?.isKeyWindow ?? false }
    var currentCursor: NSCursor { .current }
    func passCursorUpdateOn(_ event: NSEvent) { super.cursorUpdate(with: event) }

    override func cursorUpdate(with event: NSEvent) {
        if SettingsCursor.skipsUpdate(current: currentCursor, windowIsKey: windowIsKey) { return }
        passCursorUpdateOn(event)
    }
}
