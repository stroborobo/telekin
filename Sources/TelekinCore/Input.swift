/// A kind of controller as macOS reports it, e.g. "Joy-Con (R)".
public struct DeviceType: Hashable, Codable, Sendable {
    public let name: String
    public init(name: String) { self.name = name }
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

    /// The name as chips and menus show it (Title Case). The stored `name` stays
    /// as it is: mappings on disk identify inputs by it.
    public var displayName: String { name == "Stick press" ? "Stick Press" : name }

    public var kind: Kind { stick == .free ? .continuous : .trigger }

    public static func button(_ name: String) -> Input { Input(name: name, stick: .none) }
    public static func stick(_ direction: StickDirection) -> Input {
        Input(name: "Stick \(direction.arrow)", stick: .direction)
    }
    public static let freeStick = Input(name: "Stick", stick: .free)
}
