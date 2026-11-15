import Foundation

/// How the user sees one gamepad input: its name and, when the device gave
/// one, an SF Symbol name.
public struct InputLabel: Equatable, Sendable {
    public var name: String
    public var symbol: String?
    public init(name: String, symbol: String? = nil) { self.name = name; self.symbol = symbol }
}

/// What the connected gamepads call their inputs. The stored key stays the
/// same on every brand ("Button A"); what the user sees follows the device in
/// hand, from GameController's `localizedName` and `sfSymbolsName`. Filled by
/// the app shell on connect; a key nobody described shows as itself.
public final class DeviceLabels: @unchecked Sendable {
    public static let shared = DeviceLabels()

    private let lock = NSLock()
    private var byKey: [String: InputLabel] = [:]
    private var symbolByName: [String: String] = [:]

    public func register(_ labels: [String: InputLabel]) {
        lock.lock(); defer { lock.unlock() }
        for (key, label) in labels {
            byKey[key] = label
            if let symbol = label.symbol { symbolByName[label.name] = symbol }
        }
    }

    public func knows(_ key: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return byKey[key] != nil
    }

    public func label(for input: Input) -> InputLabel {
        lock.lock(); defer { lock.unlock() }
        if let label = byKey[input.name] { return label }
        // The free stick has no element of its own in GameController.
        if input.stick == .free, let id = input.stickID {
            let side = id.hasPrefix("Left") ? "Left" : id.hasPrefix("Right") ? "Right" : id
            return InputLabel(name: "\(side) Stick", symbol: id.hasPrefix("Right") ? "r.joystick" : "l.joystick")
        }
        return InputLabel(name: input.name)
    }

    /// The symbol of the input a chip shows under this text.
    public func symbol(forDisplayName name: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return symbolByName[name]
    }
}

/// The inputs of an extended gamepad, named by GameController's element keys,
/// in display order: bumpers, triggers, face buttons, D-pad, Menu/View/Home,
/// left stick (click, directions, free), right stick (the same). Inputs
/// GameController doesn't expose (the Elite 2's paddles) are not listed.
public enum GamepadLayout {
    public static let leftStick = "Left Thumbstick"
    public static let rightStick = "Right Thumbstick"

    public static func stickInput(_ id: String, _ direction: StickDirection) -> Input {
        Input(name: "\(id) \(direction.rawValue.capitalized)", stick: .direction, stickID: id)
    }

    public static func freeStick(_ id: String) -> Input { Input(name: id, stick: .free, stickID: id) }

    /// The click of a stick is a button; the stick belongs to it by name only.
    public static func stickButton(_ id: String) -> Input { .button("\(id) Button") }

    public static let buttons: [Input] = [
        "Left Shoulder", "Right Shoulder", "Left Trigger", "Right Trigger",
        "Button A", "Button B", "Button X", "Button Y",
        "Direction Pad Up", "Direction Pad Left", "Direction Pad Right", "Direction Pad Down",
        "Button Menu", "Button Options", "Button Home",
    ].map(Input.button)

    public static func stickInputs(_ id: String) -> [Input] {
        [stickButton(id)] + StickDirection.allCases.map { stickInput(id, $0) } + [freeStick(id)]
    }

    public static let inputs: [Input] = buttons + stickInputs(leftStick) + stickInputs(rightStick)
}

/// Every input a device type offers, in display order; empty for a type
/// Telekin can't read.
public func inputs(of type: DeviceType) -> [Input] {
    switch type.family {
    case .joyCon: JoyConLayout.forDeviceType(type)?.inputs ?? []
    case .gamepad: GamepadLayout.inputs
    }
}

/// Where the sticks of a gamepad are and what a sample of one means: like a
/// Joy-Con's stick in precise mode, with the device type's dead zone.
public struct GamepadStick: Equatable, Sendable {
    public var direction: StickDirection?
    public var vector: StickVector
    public var free: Bool { direction != nil }

    public static let neutral = GamepadStick(direction: nil, vector: .zero)

    /// `x` and `y` run -1…1, up is positive. `held` is what the stick pressed
    /// before: it is released only a bit inside the dead zone and keeps its
    /// direction near the diagonal, so it doesn't flicker at either boundary.
    public static func read(x: Double, y: Double, deadZonePercent: Int, held: StickDirection?) -> GamepadStick {
        let magnitude = min(1, (x * x + y * y).squareRoot())
        let deadZone = Double(deadZonePercent) / 100
        let threshold = held != nil ? max(0, deadZone - JoyConLayout.releaseBand) : deadZone
        guard magnitude > threshold, magnitude > 0 else { return .neutral }
        let direction = direction(x: x, y: y, held: held)
        guard magnitude > deadZone, deadZone < 1 else { return GamepadStick(direction: direction, vector: .zero) }
        let scale = (magnitude - deadZone) / (1 - deadZone) / magnitude
        return GamepadStick(direction: direction, vector: StickVector(x: x * scale, y: y * scale))
    }

    private static func direction(x: Double, y: Double, held: StickDirection?) -> StickDirection {
        func along(_ d: StickDirection) -> Double {
            switch d {
            case .up: y
            case .down: -y
            case .right: x
            case .left: -x
            }
        }
        let stronger: StickDirection = abs(y) >= abs(x) ? (y > 0 ? .up : .down) : (x > 0 ? .right : .left)
        guard let held, held != stronger, along(held) > 0 else { return stronger }
        return along(stronger) > along(held) * JoyConLayout.switchRatio ? stronger : held
    }
}

/// The SF Symbol a chip shows for an input instead of its name, or nil when it
/// has none (then the name is shown as text). A gamepad's come from the device
/// (`DeviceLabels`); a Joy-Con's from a fixed table in the same symbol family,
/// l.* on the left Joy-Con and r.* on the right.
public func symbol(of input: Input, on type: DeviceType) -> String? {
    switch type.family {
    case .gamepad:
        return DeviceLabels.shared.label(for: input).symbol
    case .joyCon:
        let side = JoyConLayout.forDeviceType(type)?.side == .left ? "l" : "r"
        switch input.stick {
        case .free: return "\(side).joystick"
        case .direction:
            guard let direction = StickDirection.allCases.first(where: { .stick($0) == input }) else { return nil }
            return "\(side).joystick.tilt.\(direction.rawValue)"
        case .none:
            switch input.name {
            case "ZR": return "zr.rectangle.roundedtop"
            case "ZL": return "zl.rectangle.roundedtop"
            case "R": return "r.rectangle.roundedbottom"
            case "L": return "l.rectangle.roundedbottom"
            case "A", "B", "X", "Y": return "\(input.name.lowercased()).circle"
            case "+": return "plus.circle"
            case "−": return "minus.circle"
            case "Home": return "house.circle"
            case "Capture": return "camera.circle"
            case "SL": return "button.angledtop.vertical.left"
            case "SR": return "button.angledtop.vertical.right"
            case "Stick press": return "\(side).joystick.press.down"
            case "Up", "Down", "Left", "Right": return "dpad.\(input.name.lowercased()).fill"
            default: return nil
            }
        }
    }
}
