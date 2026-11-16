import Foundation

public enum Effect: String, Codable, CaseIterable, Sendable {
    case keyCombo, missionControl, leftClick, rightClick, middleClick, mouseMove, scroll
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

/// One row in Settings: modifiers (a set), the input below them, an action.
/// Owned by the KnownDeviceType that lists it.
public struct Mapping: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var enabled: Bool
    public var modifiers: Set<Modifier>
    public var input: Input?
    public var action: Action?

    public init(id: UUID, enabled: Bool, modifiers: Set<Modifier>, input: Input?, action: Action?) {
        self.id = id
        self.enabled = enabled
        self.modifiers = modifiers
        self.input = input
        self.action = action
    }

    public var isComplete: Bool {
        guard input != nil, let action else { return false }
        return action.effect != .keyCombo || action.keys != nil
    }

    public var isValid: Bool { isComplete && input?.kind == action?.kind }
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

/// What the user set for one device type, and what the settings file stores:
/// the device type, its dead zone, its stick mode and its mappings. Saved and
/// compared as a whole.
public struct DeviceSettings: Equatable, Codable, Sendable {
    public let deviceType: DeviceType
    public var deadZonePercent: Int
    public var stickMode: StickMode
    public var mappings: [Mapping]

    public init(deviceType: DeviceType, deadZonePercent: Int, stickMode: StickMode = .precise, mappings: [Mapping] = []) {
        self.deviceType = deviceType
        self.deadZonePercent = deadZonePercent
        self.stickMode = stickMode
        self.mappings = mappings
    }

    /// What a device type has before the user sets anything.
    public init(defaultsFor deviceType: DeviceType) {
        self.init(deviceType: deviceType, deadZonePercent: Config.standard.defaultDeadZonePercent)
    }

    private enum CodingKeys: String, CodingKey { case deviceType, deadZonePercent, stickMode, mappings }

    /// A file written before stick modes existed has no `stickMode`: precise.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        deviceType = try c.decode(DeviceType.self, forKey: .deviceType)
        deadZonePercent = try c.decode(Int.self, forKey: .deadZonePercent)
        stickMode = try c.decodeIfPresent(StickMode.self, forKey: .stickMode) ?? .precise
        mappings = try c.decode([Mapping].self, forKey: .mappings)
    }

    /// Duplicates fire together: same modifier set and the same input, or the
    /// free stick against any direction of the same stick. The other active rows that do.
    public func duplicates(of row: Mapping) -> [Mapping] {
        mappings.filter { other in
            other.id != row.id && other.isActive && other.modifiers == row.modifiers
                && Self.fireTogether(other.input, row.input)
        }
    }

    private static func fireTogether(_ a: Input?, _ b: Input?) -> Bool {
        switch (a, b) {
        case let (a?, b?): a.firesWith(b)
        case (nil, nil): true
        default: false
        }
    }

    public func hasDuplicate(_ row: Mapping) -> Bool { !duplicates(of: row).isEmpty }

    public func status(of row: Mapping) -> MappingStatus {
        if !row.isComplete { return .incomplete }
        if !row.isValid { return .invalid }
        if row.enabled && hasDuplicate(row) { return .duplicate }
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
    public init(settings: [DeviceSettings], rememberedLabels: [DeviceType: InputLabels] = [:]) {
        self.rememberedLabels = rememberedLabels
        devices = settings.map(KnownDeviceType.init(settings:))
        for index in devices.indices {
            if let labels = rememberedLabels[devices[index].deviceType] { devices[index].runtime.labels = labels }
        }
    }

    /// What goes to disk, as a whole. When this changes, the settings file is saved.
    public var settings: [DeviceSettings] { devices.compactMap(\.settings) }

    public func known(_ type: DeviceType) -> KnownDeviceType? { devices.first { $0.deviceType == type } }

    /// Shown in the input recording overlay: the free stick will be left out.
    /// What the running input recording has seen so far (live in the sheet).
    public var recordingChain: [Input] { recording != nil ? recogniser.chainSoFar : [] }

    public var recordingDropsFreeStick: Bool { recording != nil && recogniser.dropsFreeStick }

    public func mapping(_ id: UUID) -> Mapping? {
        devices.lazy.flatMap(\.mappings).first { $0.id == id }
    }

    /// The mappings of `type` that apply now. The one place that says so: what
    /// fires, what counts as a modifier, what stays running all ask it.
    public func activeMappings(of type: DeviceType) -> [Mapping] {
        known(type)?.settings?.mappings.filter(\.isActive) ?? []
    }

    /// The inputs that are a modifier in a mapping that applies now.
    public func modifierInputs(of type: DeviceType) -> Set<Input> {
        activeMappings(of: type).reduce(into: []) { $0.formUnion($1.modifierInputs) }
    }

    /// The modifiers held now.
    public func heldModifiers(of type: DeviceType) -> Set<Input> {
        (known(type)?.runtime.held ?? []).intersection(modifierInputs(of: type))
    }
}
