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

/// A device type Telekin knows: connected now, configured, or both.
public struct KnownDeviceType: Equatable, Sendable {
    public let deviceType: DeviceType
    public var configured = false
    public var connectedCount = 0
    public var deadZonePercent: Int
    public var stickMode = StickMode.precise
    /// Percent, 0 to 100; nil until read since the last connect (for good on a device that reports none). Live state, never stored.
    public var batteryLevel: Int?
    public var mappings: [Mapping] = []
    /// What the device calls its inputs; set when it connects, never stored.
    public var labels = InputLabels()
    public var held: Set<Input> = []
    public var taps: [Input: TapCandidate] = [:]

    public init(deviceType: DeviceType, deadZonePercent: Int) {
        self.deviceType = deviceType
        self.deadZonePercent = deadZonePercent
    }

    public var connected: Bool { connectedCount > 0 }
    public var detected: Bool { connected && !configured }
    public func batteryLow(config: Config = .standard) -> Bool { batteryLevel.map { $0 <= config.batteryLowPercent } ?? false }
    public var activeMappings: [Mapping] { mappings.filter(\.isActive) }
    public var modifierInputs: Set<Input> { activeMappings.reduce(into: []) { $0.formUnion($1.modifierInputs) } }
    public var heldModifiers: Set<Input> { held.intersection(modifierInputs) }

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
    var recogniser = ChainRecogniser()

    public init(devices: [KnownDeviceType] = []) {
        self.devices = devices
    }

    /// What goes to disk: configured types without live state. When this
    /// changes, the settings file is saved.
    public var persistentDevices: [KnownDeviceType] {
        devices.filter(\.configured).map { known in
            var stored = KnownDeviceType(deviceType: known.deviceType, deadZonePercent: known.deadZonePercent)
            stored.configured = true
            stored.stickMode = known.stickMode
            stored.mappings = known.mappings
            return stored
        }
    }

    /// Shown in the input recording overlay: the free stick will be left out.
    /// What the running input recording has seen so far (live in the sheet).
    public var recordingChain: [Input] { recording != nil ? recogniser.chainSoFar : [] }

    public var recordingDropsFreeStick: Bool { recording != nil && recogniser.dropsFreeStick }

    public func mapping(_ id: UUID) -> Mapping? {
        devices.lazy.flatMap(\.mappings).first { $0.id == id }
    }
}
