/// What a device tells Telekin, from either adapter: it connects, disconnects,
/// presses or releases an input, moves a stick, reports its battery.
public enum DeviceEvent: Equatable, Sendable {
    /// The id of a Joy-Con's one stick. Internal: the settings file writes `stickID` only for gamepads.
    public static let joyConStickID = ""

    case connected(DeviceType)
    /// What the device calls its inputs, sent right after it connected.
    case described(DeviceType, InputLabels)
    case disconnected(DeviceType)
    case pressed(DeviceType, Input)
    case released(DeviceType, Input)
    /// A stick's position, by its id (a gamepad's element key such as "Left Thumbstick", `joyConStickID` for a Joy-Con).
    case stick(DeviceType, id: String, StickVector)
    /// A percentage; see `Event.batteryRead`.
    case batteryRead(DeviceType, level: Int)

    /// What the reducer gets for it; nil for a stick, which only continuous actions read.
    public var reducerEvent: Event? {
        switch self {
        case let .connected(type): .deviceConnected(type)
        case let .described(type, labels): .inputsDescribed(type, labels)
        case let .disconnected(type): .deviceDisconnected(type)
        case let .pressed(type, input): .inputPressed(type, input)
        case let .released(type, input): .inputReleased(type, input)
        case .stick: nil
        case let .batteryRead(type, level): .batteryRead(type, level: level)
        }
    }
}
