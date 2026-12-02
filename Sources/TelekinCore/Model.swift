import Foundation

public enum Effect: String, Codable, CaseIterable, Sendable {
    case keyCombo, missionControl, leftClick, rightClick, middleClick, mouseMove, scroll, ignore
}

/// In macOS menu order (fn first); `allCases` is that order.
public enum KeyModifier: String, Codable, CaseIterable, Sendable { case function = "fn", control, option, shift, command }

public struct Action: Hashable, Codable, Sendable {
    public var effect: Effect
    public var keys: KeyCombo?

    public init(effect: Effect, keys: KeyCombo?) {
        self.effect = effect
        self.keys = keys
    }

    public var kind: Kind { effect == .mouseMove || effect == .scroll ? .continuous : .trigger }
}

/// An app the user set up for mappings of its own. One list for all device types.
public struct KnownApp: Hashable, Codable, Sendable {
    /// How macOS identifies the app; the same across its updates.
    public let bundleID: String
    /// As macOS showed it when the app was added; shown also while the app isn't running.
    public let name: String
    /// The general mappings and extra modifiers apply while this app is in front, on a device type without a choice
    /// of its own (`GeneralChoice`). Off: only the app's own do. Also what a device type set up later starts with.
    public var includeGeneralDefault: Bool

    public init(bundleID: String, name: String, includeGeneralDefault: Bool = true) {
        self.bundleID = bundleID
        self.name = name
        self.includeGeneralDefault = includeGeneralDefault
    }

    /// The name shown everywhere: `name` without a leading vendor prefix ("Microsoft Teams" shows "Teams"). It stays
    /// whole when nothing is left after the prefix. The stored name is not changed.
    public func shownName(config: Config = .standard) -> String {
        for prefix in config.appNamePrefixes where name.hasPrefix(prefix + " ") {
            let rest = name.dropFirst(prefix.count + 1).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return rest }
        }
        return name
    }

    private enum CodingKeys: String, CodingKey { case bundleID, name, includeGeneralDefault }

    /// A file from before 1.6.0 has no default: every app includes the general ones.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bundleID = try c.decode(String.self, forKey: .bundleID)
        name = try c.decode(String.self, forKey: .name)
        includeGeneralDefault = try c.decodeIfPresent(Bool.self, forKey: .includeGeneralDefault) ?? true
    }
}

/// Which apps fit the scope bar, in sorted order, and which go to "»". `fits(shown, overflow)` says whether those apps
/// fit, `overflow` when a "»" has to fit too. The selected app always stays in the bar, at its sorted place.
public func splitApps(_ apps: [KnownApp], selected: String?, fits: ([KnownApp], Bool) -> Bool) -> (shown: [KnownApp], hidden: [KnownApp]) {
    if fits(apps, false) { return (apps, []) }
    var shown: [KnownApp] = []
    for app in apps {
        guard fits(shown + [app], true) else { break }
        shown.append(app)
    }
    if let selected = apps.first(where: { $0.bundleID == selected }), !shown.contains(selected) {
        while !shown.isEmpty, !fits(shown + [selected], true) { shown.removeLast() }
        shown.append(selected)
    }
    let inBar = apps.filter { shown.contains($0) }
    return (inBar, apps.filter { !shown.contains($0) })
}

/// The effect menu offers Ignore in an app's scope; under All Apps only a row that already has it still shows it.
public func offersIgnore(inApp: Bool, current: Effect?) -> Bool { inApp || current == .ignore }

/// An app running now, as macOS lists it: one the user may add.
public struct RunningApp: Hashable, Sendable {
    public let bundleID: String
    public let name: String
    /// The app declares a games category (`isGameCategory`).
    public let isGame: Bool

    public init(bundleID: String, name: String, isGame: Bool = false) {
        self.bundleID = bundleID
        self.name = name
        self.isGame = isGame
    }
}

extension AppState {
    /// What "+" in the scope bar offers: the running apps (with a Dock icon, as the shell lists them) by name,
    /// without Telekin itself and without the apps already known.
    public func addableApps(from running: [RunningApp]) -> [RunningApp] {
        running
            .filter { app in app.bundleID != ownBundleID && !apps.contains { $0.bundleID == app.bundleID } }
            .reduce(into: [RunningApp]()) { unique, app in if !unique.contains(where: { $0.bundleID == app.bundleID }) { unique.append(app) } }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

/// Whether dropping a row onto a scope copies it (`row.drag`): ⌥ copies and ⌘ moves, as in Finder; otherwise the
/// drop that takes the mapping from no app where it applied: onto an app it copies, onto All Apps (nil) it moves.
public func dropCopies(to target: String?, option: Bool, command: Bool) -> Bool {
    if option { return true }
    if command { return false }
    return target != nil
}

/// The two parts of the list in an app's view that take a dragged row (`row.drag.list_targets`): the app's own part
/// and the All Apps part. Each stands for the scope a drop there places the row in.
public enum ListArea: Hashable, Sendable {
    case app, allApps

    /// The scope a drop on this area places a row in, in the view of `scope`.
    public func target(inScope scope: String) -> String? { self == .app ? scope : nil }

    /// With the switch off no part of All Apps takes a row (`layers.scope.app.general.include`).
    public func takesDrops(includesGeneral: Bool) -> Bool { self == .app || includesGeneral }

    /// Whether the area takes this row: the rows of the other part (`canDrop`), and nothing while it takes no drops.
    public func accepts(_ row: Mapping, inScope scope: String, includesGeneral: Bool) -> Bool {
        takesDrops(includesGeneral: includesGeneral) && canDrop(row, onto: target(inScope: scope))
    }
}

/// The one drop rule (`row.drag`): a row goes to every scope but the one it is in already; `target` is an app, or nil
/// for All Apps.
public func canDrop(_ row: Mapping, onto target: String?) -> Bool { row.forApp != target }

/// The row a drop acts on: the one this very drag carries (`only_its_own_row`), and only while it still exists.
public func droppedRow(payload: UUID?, dragged: Mapping?, among mappings: [Mapping]) -> Mapping? {
    guard let payload, let dragged, dragged.id == payload else { return nil }
    return mappings.first { $0.id == payload }
}

/// A button the user declared a modifier for one device type, in general (`forApp` nil) or for one app, without a
/// mapping that uses it: while it is held, only mappings that name it fire. A file from before 1.5.0 may
/// hold a stick direction: it is kept and shown, never counts, and can be removed.
public struct ExtraModifier: Hashable, Codable, Sendable {
    public var forApp: String?
    public var modifier: Modifier

    public init(forApp: String? = nil, _ modifier: Modifier) {
        self.forApp = forApp
        self.modifier = modifier
    }

    private enum CodingKeys: String, CodingKey { case forApp, modifier = "input" }

    /// Counts while `scope` (an app, or nil for none) is in front: not a stick input, and general or the scope's.
    func counts(in scope: String?, generalCounts: Bool = true) -> Bool {
        !modifier.isStickInput && isInScope(forApp, scope, generalCounts: generalCounts)
    }
}

/// One row in Settings: modifiers (a set), the input below them, an action.
/// Owned by the KnownDeviceType that lists it. A general mapping (`forApp` nil)
/// is for every app; an app's mapping only while that app is in front.
public struct Mapping: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var enabled: Bool
    public var modifiers: Set<Modifier>
    public var input: Input?
    public var action: Action?
    /// The bundle identifier of the app this mapping is for; nil for a general one.
    public var forApp: String?

    public init(id: UUID, enabled: Bool, modifiers: Set<Modifier>, input: Input?, action: Action?, forApp: String? = nil) {
        self.id = id
        self.enabled = enabled
        self.modifiers = modifiers
        self.input = input
        self.action = action
        self.forApp = forApp
    }

    private enum CodingKeys: String, CodingKey { case id, enabled, modifiers, input, action, forApp }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        enabled = try c.decode(Bool.self, forKey: .enabled)
        modifiers = try c.decode(Set<Modifier>.self, forKey: .modifiers)
        input = try c.decodeIfPresent(Input.self, forKey: .input)
        action = try c.decodeIfPresent(Action.self, forKey: .action)
        forApp = try c.decodeIfPresent(String.self, forKey: .forApp)
    }

    /// The modifier set is written in a stable order, so the same settings always give the same file.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(enabled, forKey: .enabled)
        let sorted = try modifiers.map { modifier -> (String, Modifier) in
            let json = JSONEncoder()
            json.outputFormatting = .sortedKeys
            return (String(decoding: try json.encode(modifier), as: UTF8.self), modifier)
        }.sorted { $0.0 < $1.0 }.map(\.1)
        try c.encode(sorted, forKey: .modifiers)
        try c.encodeIfPresent(input, forKey: .input)
        try c.encodeIfPresent(action, forKey: .action)
        try c.encodeIfPresent(forApp, forKey: .forApp)
    }

    public var isComplete: Bool {
        guard input != nil, let action else { return false }
        return action.effect != .keyCombo || action.keys != nil
    }

    /// A stick input among the modifiers is only possible in a file from before 1.5.0: such a mapping never fires.
    /// Ignore fits every input, a stick input too.
    public var isValid: Bool { isComplete && (input?.kind == action?.kind || action?.effect == .ignore) && !modifiers.contains(where: \.isStickInput) }
    public var isActive: Bool { enabled && isValid }

    /// The modifiers as inputs.
    public var modifierInputs: Set<Input> { Set(modifiers.map(\.input)) }

    /// Modifiers plus the input.
    public var chain: Set<Input> { modifierInputs.union(input.map { [$0] } ?? []) }
}

/// precise: the full report mode with the analog stick (dead zone, speed by
/// deflection). simple: the simple mode, all buttons but the stick only as 8
/// directions and at a fixed speed.
public enum StickMode: String, Codable, Sendable { case precise, simple }

public enum MappingStatus: Sendable { case incomplete, invalid, duplicate, ok }

/// An input that is a modifier somewhere and was just pressed: it may still
/// turn out to be a tap.
public struct TapCandidate: Equatable, Sendable {
    public var modifiersAtPress: Set<Input>
    public var pressedAt: Date
    public var interrupted: Bool
}

/// The user's choice for one app on one device type: whether the general mappings and extra modifiers apply while the
/// app is in front. Only `SetIncludeGeneral` makes one; without one, the app's default counts.
public struct GeneralChoice: Hashable, Codable, Sendable {
    public let app: String
    public let include: Bool

    public init(app: String, include: Bool) {
        self.app = app
        self.include = include
    }
}

/// What the user set for one device type, and what the settings file stores:
/// the device type, its dead zone, its stick mode and its mappings. Saved and
/// compared as a whole.
public struct DeviceSettings: Equatable, Codable, Sendable {
    public let deviceType: DeviceType
    public var deadZonePercent: Int
    public var stickMode: StickMode
    public var mappings: [Mapping]
    /// In the order they were added; shown in canonical input order.
    public var extraModifiers: [ExtraModifier]
    /// At most one per app.
    public var generalChoices: [GeneralChoice]

    public init(deviceType: DeviceType, deadZonePercent: Int, stickMode: StickMode = .precise, mappings: [Mapping] = [],
                extraModifiers: [ExtraModifier] = [], generalChoices: [GeneralChoice] = []) {
        self.deviceType = deviceType
        self.deadZonePercent = deadZonePercent
        self.stickMode = stickMode
        self.mappings = mappings
        self.extraModifiers = extraModifiers
        self.generalChoices = generalChoices
    }

    /// What a device type has before the user sets anything.
    public init(defaultsFor deviceType: DeviceType) {
        self.init(deviceType: deviceType, deadZonePercent: Config.standard.defaultDeadZonePercent)
    }

    private enum CodingKeys: String, CodingKey { case deviceType, deadZonePercent, stickMode, mappings, extraModifiers, generalChoices }

    /// A file written before stick modes existed has no `stickMode`: precise.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        deviceType = try c.decode(DeviceType.self, forKey: .deviceType)
        deadZonePercent = try c.decode(Int.self, forKey: .deadZonePercent)
        stickMode = try c.decodeIfPresent(StickMode.self, forKey: .stickMode) ?? .precise
        mappings = try c.decode([Mapping].self, forKey: .mappings)
        extraModifiers = try c.decodeIfPresent([ExtraModifier].self, forKey: .extraModifiers) ?? []
        generalChoices = try c.decodeIfPresent([GeneralChoice].self, forKey: .generalChoices) ?? []
    }

    /// Written only when there are any, as a mapping's `forApp`: a file without them reads the same in every version.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(deviceType, forKey: .deviceType)
        try c.encode(deadZonePercent, forKey: .deadZonePercent)
        try c.encode(stickMode, forKey: .stickMode)
        try c.encode(mappings, forKey: .mappings)
        if !extraModifiers.isEmpty { try c.encode(extraModifiers, forKey: .extraModifiers) }
        if !generalChoices.isEmpty { try c.encode(generalChoices, forKey: .generalChoices) }
    }

    /// The extra modifiers of one scope: an app's, or the general ones (nil).
    public func extraModifiers(forApp app: String?) -> [Modifier] {
        extraModifiers.filter { $0.forApp == app }.map(\.modifier)
    }

    /// The extra modifiers that count now: the general ones and the front app's.
    public func applyingExtraModifiers(frontApp: String?, generalCounts: Bool = true) -> Set<Input> {
        Set(extraModifiers.filter { $0.counts(in: frontApp, generalCounts: generalCounts) }.map(\.modifier.input))
    }

    /// The extra modifiers a row's view counts, as `modifierRows` does for mappings.
    private func extraModifierInputs(seenBy row: Mapping, shownFor app: String?, generalCounts: Bool) -> Set<Input> {
        let scope = row.forApp ?? app
        return Set(extraModifiers.filter { $0.counts(in: scope, generalCounts: generalCounts) }.map(\.modifier.input))
    }

    /// What an input can fire now: active, not replaced, and general or the front app's.
    public func applying(frontApp: String?, generalCounts: Bool = true) -> [Mapping] {
        mappings.filter { chainMeaning(of: $0, scope: frontApp, generalCounts: generalCounts).applies }
    }

    /// The mappings a row's view counts as modifiers, whatever app is in front: a general row under All Apps looks
    /// at the general ones; an app's row, and a general row shown in that app's view, at the general ones and the app's.
    private func modifierRows(seenBy row: Mapping, shownFor app: String?, generalCounts: Bool) -> [Mapping] {
        let scope = row.forApp ?? app
        return mappings.filter { $0.isActive && isInScope($0.forApp, scope, generalCounts: generalCounts) }
    }

    /// Fires only on a short press: the input is a modifier in an active mapping the row sees (rule InputReleased).
    /// `app`: the app whose view shows a general row (`layers.scope.app.tap_badge`); nil under All Apps.
    /// `generalCounts`: the row's app includes the general mappings and extra modifiers (`AppState.includesGeneral`).
    public func tapOnly(_ row: Mapping, shownFor app: String? = nil, generalCounts: Bool = true) -> Bool {
        guard let input = row.input else { return false }
        return modifierRows(seenBy: row, shownFor: app, generalCounts: generalCounts).contains { $0.modifierInputs.contains(input) }
            || extraModifierInputs(seenBy: row, shownFor: app, generalCounts: generalCounts).contains(input)
    }

    /// The mappings the row sees in which `input` is held as a modifier.
    public func chainsUsingAsModifier(_ input: Input, seenBy row: Mapping, shownFor app: String? = nil,
                                      generalCounts: Bool = true) -> [Mapping] {
        modifierRows(seenBy: row, shownFor: app, generalCounts: generalCounts).filter { $0.modifierInputs.contains(input) }
    }

    /// The mappings of one scope: an app's, or the general ones (nil).
    public func mappings(forApp app: String?) -> [Mapping] { mappings.filter { $0.forApp == app } }

    public func status(of row: Mapping) -> MappingStatus {
        if !row.isComplete { return .incomplete }
        if !row.isValid { return .invalid }
        if row.enabled && !chainMeaning(of: row, scope: row.forApp).duplicates.isEmpty { return .duplicate }
        return .ok
    }
}

/// What is true about a device type right now and is never stored: its
/// connections, battery, the names it gives its inputs, what is held.
public struct DeviceRuntime: Equatable, Sendable {
    public let deviceType: DeviceType
    public var connectedCount = 0
    /// Percent, 0 to 100; nil until read since the last connect (for good on a device that reports none).
    public var batteryLevel: Int?
    /// What the device calls its inputs; set when it connects.
    public var labels = InputLabels()
    public var held: Set<Input> = []
    public var taps: [Input: TapCandidate] = [:]

    public init(deviceType: DeviceType) { self.deviceType = deviceType }

    public var connected: Bool { connectedCount > 0 }
    public func batteryLow(config: Config = .standard) -> Bool { batteryLevel.map { $0 <= config.batteryLowPercent } ?? false }
}

/// A device type Telekin knows: connected now, configured, or both. Its
/// settings exist once it is configured; a type that is only detected has
/// runtime and no settings.
public struct KnownDeviceType: Equatable, Sendable {
    public var settings: DeviceSettings?
    public var runtime: DeviceRuntime

    public init(settings: DeviceSettings) {
        self.settings = settings
        runtime = DeviceRuntime(deviceType: settings.deviceType)
    }

    /// Detected: connected, not configured.
    public init(detected deviceType: DeviceType) {
        settings = nil
        runtime = DeviceRuntime(deviceType: deviceType)
    }

    public var deviceType: DeviceType { runtime.deviceType }
    public var configured: Bool { settings != nil }
    public var connected: Bool { runtime.connected }
    public var detected: Bool { connected && !configured }

    /// What the settings page shows and the adapters use: the settings, or the defaults of a type nobody set up.
    public var shownSettings: DeviceSettings { settings ?? DeviceSettings(defaultsFor: deviceType) }
    public var mappings: [Mapping] { settings?.mappings ?? [] }
}

public struct AppState: Equatable, Sendable {
    public var permissionGranted = false
    public var openAtLogin = false
    public var devices: [KnownDeviceType] = []
    /// The apps set up for mappings of their own, in the order they were added. Stored.
    public internal(set) var apps: [KnownApp] = []
    /// The bundle identifier of the app in front, as macOS reports it; nil while unknown or for an app without one.
    public internal(set) var frontAppID: String?
    /// Telekin's own bundle identifier, set at start; nil only where the build has none (a bare debug executable).
    /// Never a known app: its mappings could never apply, since Telekin is in front only while Settings is.
    public internal(set) var ownBundleID: String?
    /// Mappings whose action is held down (trigger) or streaming (continuous).
    public var running: Set<UUID> = []
    /// At most one input recording runs; completed and cancelled ones are gone.
    public var recording: InputRecording?
    /// How the most recent input recording ended; nil until one has.
    public var lastRecordingEnd: RecordingEnd?
    /// How many input recordings have started; the next one is named by it (`RecordingID`).
    public internal(set) var recordingsStarted = 0
    /// What each gamepad device type's device described last, as the cache file holds it (never the settings file).
    public internal(set) var rememberedLabels: [DeviceType: InputLabels] = [:]
    var recogniser = ChainRecogniser()

    public init(devices: [KnownDeviceType] = []) {
        self.devices = devices
    }

    /// At start: the stored settings, nothing connected; a gamepad type that isn't connected shows what its
    /// device described last, when the cache has it.
    public init(settings: [DeviceSettings], apps: [KnownApp] = [], rememberedLabels: [DeviceType: InputLabels] = [:],
                ownBundleID: String? = nil) {
        self.apps = apps
        self.ownBundleID = ownBundleID
        self.rememberedLabels = rememberedLabels
        devices = settings.map(KnownDeviceType.init(settings:))
        for index in devices.indices {
            if let labels = rememberedLabels[devices[index].deviceType] { devices[index].runtime.labels = labels }
        }
    }

    /// What goes to disk, as a whole. When this changes, the settings file is saved.
    public var settings: [DeviceSettings] { devices.compactMap(\.settings) }

    /// The known apps as the scope bar, its » menu and Move to / Copy to list them: by shown name, as Finder sorts
    /// names; apps with the same shown name keep the order they were added.
    public var appsByName: [KnownApp] {
        apps.enumerated()
            .sorted { a, b in
                let order = a.element.shownName().localizedStandardCompare(b.element.shownName())
                return order == .orderedSame ? a.offset < b.offset : order == .orderedAscending
            }
            .map(\.element)
    }

    /// Whether the general mappings and extra modifiers count on `type` while `app` is in front: the user's choice for
    /// this device type wins, without one the app's default counts (`KnownApp.includeGeneralDefault`), also on a type
    /// that is not listed yet. Always for All Apps (nil) and for an unknown app.
    public func includesGeneral(_ app: String?, on type: DeviceType) -> Bool {
        guard let app, let knownApp = apps.first(where: { $0.bundleID == app }) else { return true }
        return known(type)?.settings?.generalChoices.first { $0.app == app }?.include ?? knownApp.includeGeneralDefault
    }

    public func known(_ type: DeviceType) -> KnownDeviceType? { devices.first { $0.deviceType == type } }

    /// What the running input recording has seen so far (live in the sheet).
    public var recordingChain: [Input] { recording != nil ? recogniser.chainSoFar : [] }

    /// Shown in the input recording overlay: a stick input will be left out.
    public var recordingDropsStick: Bool { recording != nil && recogniser.dropsStick }

    public func mapping(_ id: UUID) -> Mapping? {
        devices.lazy.flatMap(\.mappings).first { $0.id == id }
    }

    /// The mappings of `type` that apply now, with the app in front. The one place that says so: what
    /// fires, what counts as a modifier, what stays running all ask it.
    public func applyingMappings(of type: DeviceType) -> [Mapping] {
        known(type)?.settings?.applying(frontApp: frontAppID, generalCounts: includesGeneral(frontAppID, on: type)) ?? []
    }

    /// The inputs that are a modifier in a mapping that applies now.
    public func modifierInputs(of type: DeviceType) -> Set<Input> {
        applyingMappings(of: type).reduce(into: known(type)?.settings?.applyingExtraModifiers(frontApp: frontAppID, generalCounts: includesGeneral(frontAppID, on: type)) ?? []) {
            $0.formUnion($1.modifierInputs)
        }
    }

    /// The modifiers held now.
    public func heldModifiers(of type: DeviceType) -> Set<Input> {
        (known(type)?.runtime.held ?? []).intersection(modifierInputs(of: type))
    }
}
