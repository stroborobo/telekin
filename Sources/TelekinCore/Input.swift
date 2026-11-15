/// joyCon: Joy-Con (R) or (L), read as raw HID with its own report modes.
/// gamepad: an extended gamepad read through GameController.
public enum DeviceFamily: String, Codable, Sendable { case joyCon, gamepad }

/// A kind of controller as macOS reports it, e.g. "Joy-Con (R)", or for a
/// gamepad its GameController product category, e.g. "Xbox One".
public struct DeviceType: Hashable, Codable, Sendable {
    public let name: String
    public let family: DeviceFamily
    public init(name: String, family: DeviceFamily = .joyCon) {
        self.name = name
        self.family = family
    }

    private enum CodingKeys: String, CodingKey { case name, family }

    // The family is stored only for gamepads, so files with Joy-Cons stay as they were.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        family = try c.decodeIfPresent(DeviceFamily.self, forKey: .family) ?? .joyCon
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        if family != .joyCon { try c.encode(family, forKey: .family) }
    }
}

public enum Kind: Sendable { case trigger, continuous }

public enum StickPart: String, Codable, Sendable { case none, direction, free }

/// Directions as seen with the Joy-Con held upright like a remote, stick on
/// top: "up" points away from the hand.
public enum StickDirection: String, Codable, CaseIterable, Sendable {
    // Listed top, left, right, bottom, like the face buttons.
    case up, left, right, down

    var arrow: String {
        switch self {
        case .up: "↑"
        case .down: "↓"
        case .left: "←"
        case .right: "→"
        }
    }
}

/// One input a device type offers: a button, a stick direction (trigger) or
/// the free stick (continuous). The name is its identity, also on disk.
public struct Input: Hashable, Codable, Sendable {
    public let name: String
    public let stick: StickPart
    /// Which stick a stick input belongs to: nil on a Joy-Con (one stick), a
    /// gamepad's stick key ("Left Thumbstick") otherwise.
    public let stickID: String?

    public init(name: String, stick: StickPart, stickID: String? = nil) {
        self.name = name
        self.stick = stick
        self.stickID = stickID
    }

    private enum CodingKeys: String, CodingKey { case name, stick, stickID }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        stick = try c.decode(StickPart.self, forKey: .stick)
        stickID = try c.decodeIfPresent(String.self, forKey: .stickID)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(stick, forKey: .stick)
        try c.encodeIfPresent(stickID, forKey: .stickID)
    }

    /// The name as chips and menus show it (Title Case; a gamepad's from the
    /// device when it told). The stored `name` stays as it is: mappings on
    /// disk identify inputs by it.
    public var displayName: String {
        if stickID != nil || DeviceLabels.shared.knows(name) { return DeviceLabels.shared.label(for: self).name }
        return name == "Stick press" ? "Stick Press" : name
    }

    public var kind: Kind { stick == .free ? .continuous : .trigger }

    public static func button(_ name: String) -> Input { Input(name: name, stick: .none) }
    public static func stick(_ direction: StickDirection) -> Input {
        Input(name: "Stick \(direction.arrow)", stick: .direction)
    }
    public static let freeStick = Input(name: "Stick", stick: .free)
}
