import SwiftUI
import TelekinCore

extension DeviceRuntime {
    /// The settings page shows nothing of the held inputs; without them an unchanged list compares equal, so a
    /// controller press (measured: ~20 ms, every built row evaluated its body) leaves the rows alone.
    var withoutLiveInput: DeviceRuntime {
        var copy = self
        copy.held = []
        copy.taps = [:]
        return copy
    }
}

struct DeviceDetail: View {
    let known: KnownDeviceType
    @ObservedObject var store: Store
    /// The app whose mappings the page shows and edits; nil for All Apps. One for the window (`scope_picker.selection`).
    @Binding var scope: String?
    private var directory: AppDirectory { store.directory }
    @State private var selection: UUID?
    @State private var keyRecordingRow: UUID?
    @State private var keyDrafts: [UUID: Set<KeyModifier>]
    @State private var dragged: Mapping?
    @State private var dropTarget: ScopeTarget?
    @State private var listTarget: ListArea?
    @State private var pending: Placement?
    /// Previews only: the row drawn as hovered.
    private let previewHover: UUID?
    /// Asks the window to remove an app (the scope bar's context menu).
    private let removeApp: (KnownApp) -> Void

    init(known: KnownDeviceType, store: Store, scope: Binding<String?>, selection: UUID? = nil,
         keyRecordingRow: UUID? = nil, keyDrafts: [UUID: Set<KeyModifier>] = [:], previewHover: UUID? = nil,
         dropTarget: ScopeTarget? = nil, listTarget: ListArea? = nil, removeApp: @escaping (KnownApp) -> Void = { _ in }) {
        self.removeApp = removeApp
        self.known = known
        self.store = store
        _scope = scope
        self.previewHover = previewHover
        _selection = State(initialValue: selection)
        _keyRecordingRow = State(initialValue: keyRecordingRow)
        _keyDrafts = State(initialValue: keyDrafts)
        _dropTarget = State(initialValue: dropTarget)
        _listTarget = State(initialValue: listTarget)
    }

    var body: some View {
        VStack(spacing: 0) {
            if !store.state.permissionGranted {
                PermissionBanner(grant: { store.send(.grantAccessRequested) }).padding([.horizontal, .top])
            }
            if scope == nil && known.shownSettings.mappings(forApp: nil).isEmpty {
                ContentUnavailableView {
                    Label("No Mappings", systemImage: "gamecontroller")
                } description: {
                    Text("Press + and then the buttons on your controller.")
                } actions: {
                    Button("Add Mapping", action: add)
                }
                // Shown also without a general mapping (extra_modifiers.place).
                compatibility.padding(.horizontal, 18)
            } else {
                LayerList(settings: known.shownSettings, runtime: known.runtime.withoutLiveInput, scope: scope,
                          apps: store.state.appsByName, dragged: $dragged, listTarget: $listTarget, drop: dropRow, place: place, previewHover: previewHover,
                          store: store, selection: $selection, keyRecordingRow: $keyRecordingRow, keyDrafts: $keyDrafts) {
                    // The stick settings are the device type's, the same in every app: under All Apps only.
                    if scope == nil { stick }
                    compatibility
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ScopeBar(scope: $scope, apps: store.state.appsByName,
                     counts: Dictionary(grouping: known.mappings.compactMap(\.forApp)) { $0 }.mapValues(\.count),
                     addable: store.state.addableApps(from: store.runningApps),
                     directory: directory, dragged: dragged, dropTarget: $dropTarget,
                     add: { app in
                         store.send(.addKnownApp(bundleID: app.bundleID, name: app.name, isGame: app.isGame))
                         scope = app.bundleID
                     },
                     drop: dropRow,
                     remove: removeApp)
        }
        // The page is reused for every controller (rebuilding it costs ~75 ms per switch). Selection and drafts
        // are ids of one controller's rows: left over, Delete would remove a row of the other controller unseen.
        .onChange(of: known.deviceType) {
            selection = nil
            keyRecordingRow = nil
            keyDrafts = [:]
        }
        // Changing the scope ends what belongs to the view left behind, as changing the controller does.
        .onChange(of: scope) {
            selection = nil
            keyRecordingRow = nil
            keyDrafts = [:]
            pending = nil
            dropTarget = nil
            listTarget = nil
            dragged = nil
        }
        .alert(pending?.question ?? "", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
               presenting: pending) { placement in
            Button("Replace", role: .destructive) { send(placement, replace: true) }
            Button("Keep Both") { send(placement, replace: false) }
            Button("Cancel", role: .cancel) {}.keyboardShortcut(.defaultAction)
        }
        .navigationTitle(known.deviceType.name)
        .navigationSubtitle(subtitle)
    }

    private var compatibility: some View {
        ExtraModifiers(settings: known.shownSettings, runtime: known.runtime, scope: scope,
                       includeGeneral: store.state.includesGeneral(scope),
                       add: { store.send(.addExtraModifier(known.deviceType, forApp: scope, $0)) },
                       remove: { store.send(.removeExtraModifier(known.deviceType, forApp: $0.forApp, $0.modifier)) })
    }

    private var stick: some View {
        ControllerSettings(settings: known.shownSettings, editable: known.configured,
                           setStickMode: { store.send(.setStickMode(known.deviceType, $0)) },
                           setDeadZone: { store.send(.setDeadZone(known.deviceType, $0)) })
    }

    /// Connected with the green dot of the sidebar, or Not Connected.
    private var subtitle: Text {
        known.connected
            ? Text(Image(systemName: "circle.fill")).foregroundColor(.green) + Text(" Connected")
            : Text("Not Connected")
    }

    /// A drop on a scope bar item or a list area. Only the row this very drag carries, and only while it still exists
    /// (only_its_own_row).
    private func dropRow(_ id: UUID?, _ target: String?, _ copy: Bool) {
        if let id, id == dragged?.id, let row = known.mappings.first(where: { $0.id == id }) {
            place(row, target, copy)
        }
        dragged = nil
    }

    private func add() { store.send(.plusPressed(known.deviceType, id: UUID(), forApp: scope)) }

    /// Moves or copies a row; when the target already has a mapping with the same chain, the alert asks first.
    private func place(_ row: Mapping, _ target: String?, _ copy: Bool) {
        let placement = Placement(row: row, target: target, copy: copy,
                                  question: "“\(target.flatMap { id in store.state.apps.first { $0.bundleID == id }?.shownName() } ?? "All Apps")” "
                                      + "already has a mapping for \(known.runtime.chainDescription(row)).")
        if known.shownSettings.chainMeaning(of: row, scope: target).conflicts.isEmpty {
            send(placement, replace: false)
        } else {
            pending = placement
        }
    }

    private func send(_ placement: Placement, replace: Bool) {
        // Nothing stays selected: a moved row leaves the shown scope, and a copy is followed only when it is in it.
        selection = nil
        store.send(placement.copy
            ? .copyMapping(placement.row.id, to: placement.target, replace: replace, newID: UUID())
            : .moveMapping(placement.row.id, to: placement.target, replace: replace))
    }
}
