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

/// A stick an input belongs to: the one of a Joy-Con, or one of a gamepad's two.
public enum Stick: Hashable, Sendable {
    case joyCon, left, right

    /// What identifies the stick in device events and, for a gamepad, in the
    /// settings file (GameController's element key). A Joy-Con's is internal.
    public var id: String {
        switch self {
        case .joyCon: DeviceEvent.joyConStickID
        case .left: GamepadLayout.leftStick
        case .right: GamepadLayout.rightStick
        }
    }

    /// The gamepad stick with this element key.
    init?(gamepadKey key: String) {
        switch key {
        case GamepadLayout.leftStick: self = .left
        case GamepadLayout.rightStick: self = .right
        default: return nil
        }
    }
}

/// One input a device type offers: a button, a direction of a stick (trigger),
/// a stick's free movement (continuous) or a stick's press. A button's key is
/// its identity, also on disk (see `name`).
public enum Input: Hashable, Codable, Sendable {
    case button(String)
    case direction(StickDirection, Stick)
    case free(Stick)
    /// The click of a stick: a button, but one that belongs to a stick.
    case press(Stick)

    /// A direction of a Joy-Con's stick.
    public static func stick(_ direction: StickDirection) -> Input { .direction(direction, .joyCon) }
    /// The free movement of a Joy-Con's stick.
    public static let freeStick = Input.free(.joyCon)

    public var kind: Kind {
        if case .free = self { .continuous } else { .trigger }
    }

    /// The stick this input moves: a direction or the free movement; nil for a
    /// button, also for a stick's press.
    public var movedStick: Stick? {
        switch self {
        case let .direction(_, stick), let .free(stick): stick
        case .button, .press: nil
        }
    }

    /// A stick's direction or its free movement: never a modifier (1.5.0). The stick's click is a button.
    public var isStickInput: Bool { movedStick != nil }

    /// This input as a modifier; nil for the free stick, which never is one. A stick direction still reads as one so
    /// a file from before 1.5.0 loads; nothing new makes one (`isStickInput`).
    public var asModifier: Modifier? {
        switch self {
        case let .button(key): .button(key)
        case let .direction(direction, stick): .direction(direction, stick)
        case let .press(stick): .press(stick)
        case .free: nil
        }
    }

    // MARK: settings file

    /// The input as the settings file writes it: `name`, `stick` and `stickID`
    /// (only a gamepad's inputs have one). The name is the identity of a button
    /// on disk; for the others it is derived.
    public var name: String {
        switch self {
        case let .button(key): key
        case let .direction(direction, .joyCon): "Stick \(direction.arrow)"
        case let .direction(direction, stick): "\(stick.id) \(direction.rawValue.capitalized)"
        case let .free(.joyCon): "Stick"
        case let .free(stick): stick.id
        case .press(.joyCon): "Stick press"
        case let .press(stick): "\(stick.id) Button"
        }
    }

    private enum Part: String, Codable { case none, direction, free }

    private var part: Part {
        switch self {
        case .button, .press: .none
        case .direction: .direction
        case .free: .free
        }
    }

    /// Only a gamepad's moved stick; its press is a button on disk.
    private var storedStickID: String? {
        guard let stick = movedStick, stick != .joyCon else { return nil }
        return stick.id
    }

    private enum CodingKeys: String, CodingKey { case name, stick, stickID }

    /// Strict: a `stick` or `stickID` that doesn't fit the name is an error, as
    /// no version of Telekin wrote one. A gamepad stick's press is written
    /// without a `stickID`, like any button.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let name = try c.decode(String.self, forKey: .name)
        let part = try c.decode(Part.self, forKey: .stick)
        let stickID = try c.decodeIfPresent(String.self, forKey: .stickID)
        guard let input = Input(name: name, part: part, stickID: stickID) else {
            throw DecodingError.dataCorruptedError(
                forKey: .name, in: c,
                debugDescription: "input \(name) does not fit stick \(part.rawValue) and stickID \(stickID ?? "none")")
        }
        self = input
    }

    private init?(name: String, part: Part, stickID: String?) {
        let stick: Stick
        if let stickID {
            guard part != .none, let found = Stick(gamepadKey: stickID) else { return nil }
            stick = found
        } else {
            stick = .joyCon
        }
        let candidates: [Input]
        switch part {
        case .none:
            let sticks = [Stick.joyCon, .left, .right]
            // A name that belongs to a stick's direction or free movement is no button.
            let moved = sticks.flatMap { stick in StickDirection.allCases.map { Input.direction($0, stick) } + [.free(stick)] }
            guard !moved.contains(where: { $0.name == name }) else { return nil }
            candidates = sticks.map(Input.press).filter { $0.name == name } + [.button(name)]
        case .direction: candidates = StickDirection.allCases.map { .direction($0, stick) }
        case .free: candidates = [.free(stick)]
        }
        guard let input = candidates.first(where: { $0.name == name && $0.part == part && $0.storedStickID == stickID })
        else { return nil }
        self = input
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(part, forKey: .stick)
        try c.encodeIfPresent(storedStickID, forKey: .stickID)
    }
}

/// An input that can be a modifier: every input but the free stick, so a free
/// stick as modifier can't be written down (spec invariant FreeStickNeverModifier).
public enum Modifier: Hashable, Codable, Sendable {
    case button(String)
    case direction(StickDirection, Stick)
    case press(Stick)

    public static func stick(_ direction: StickDirection) -> Modifier { .direction(direction, .joyCon) }

    /// A stick direction, possible only in a file from before 1.5.0.
    public var isStickInput: Bool { if case .direction = self { true } else { false } }

    public var input: Input {
        switch self {
        case let .button(key): .button(key)
        case let .direction(direction, stick): .direction(direction, stick)
        case let .press(stick): .press(stick)
        }
    }

    public init(from decoder: Decoder) throws {
        let input = try Input(from: decoder)
        guard let modifier = input.asModifier else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "the free stick can't be a modifier"))
        }
        self = modifier
    }

    public func encode(to encoder: Encoder) throws { try input.encode(to: encoder) }
}
