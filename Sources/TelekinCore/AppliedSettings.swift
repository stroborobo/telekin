import Foundation

extension AppState {
    /// The dead zone of a device type right now: its own, the default for a type
    /// without settings, and while an input recording of that type runs, the
    /// recording's (a stick that moves freely would otherwise end the chain).
    public func deadZonePercent(for type: DeviceType, config: Config = .standard) -> Int {
        let deadZone = known(type)?.settings?.deadZonePercent ?? config.defaultDeadZonePercent
        return recording?.deviceType == type ? config.recordingDeadZone(deadZone) : deadZone
    }

    /// The stick mode of a device type: its own, precise for a type without settings.
    public func stickMode(for type: DeviceType) -> StickMode {
        known(type)?.settings?.stickMode ?? .precise
    }

    /// The stick a mapping's action reads: the device type that owns the mapping and the
    /// stick its input names (a Joy-Con's one stick has `DeviceEvent.joyConStickID`). nil for an unknown mapping.
    public func stickRead(by mappingID: UUID) -> (type: DeviceType, stickID: String)? {
        guard let owner = devices.first(where: { $0.mappings.contains { $0.id == mappingID } }) else { return nil }
        let stickID = owner.mappings.first { $0.id == mappingID }?.input?.movedStick?.id ?? DeviceEvent.joyConStickID
        return (owner.deviceType, stickID)
    }
}

/// The latest position of every stick, by device type and stick, for the
/// continuous actions. Kept apart from `AppState`: it changes with every
/// report and would redraw Settings at report rate. The composition root owns it.
public struct StickPositions: Equatable, Sendable {
    private var latest: [DeviceType: [String: StickVector]] = [:]

    public init() {}

    /// Notes a stick event; any other event changes nothing.
    public mutating func record(_ event: DeviceEvent) {
        if case let .stick(type, id, vector) = event { latest[type, default: [:]][id] = vector }
    }

    /// At rest until the stick has reported.
    public func position(of type: DeviceType, stickID: String) -> StickVector {
        latest[type]?[stickID] ?? .zero
    }

    /// What the action of a mapping reads: at rest for an unknown mapping.
    public func read(by mappingID: UUID, in state: AppState) -> StickVector {
        guard let (type, stickID) = state.stickRead(by: mappingID) else { return .zero }
        return position(of: type, stickID: stickID)
    }
}
