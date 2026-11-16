import Foundation

/// How the user sees one gamepad input: its name and, when the device gave
/// one, an SF Symbol name.
public struct InputLabel: Equatable, Codable, Sendable {
    public var name: String
    public var symbol: String?
    public init(name: String, symbol: String? = nil) { self.name = name; self.symbol = symbol }
}

/// What a gamepad type calls its inputs. The stored key stays the same on
/// every brand ("Button A"); what the user sees follows the device in hand,
/// from GameController's `localizedName` and `sfSymbolsName`. Filled by an
/// event when the device connects; a key nobody described shows as itself.
public struct InputLabels: Equatable, Codable, Sendable {
    private var byKey: [String: InputLabel]

    public init(_ byKey: [String: InputLabel] = [:]) { self.byKey = byKey }

    public init(from decoder: Decoder) throws { byKey = try decoder.singleValueContainer().decode([String: InputLabel].self) }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(byKey)
    }

    func label(of input: Input) -> InputLabel {
        if let described = byKey[input.name] { return described }
        // The free stick has no element of its own in GameController.
        switch input {
        case .free(.left): return InputLabel(name: "Left Stick", symbol: "l.joystick")
        case .free(.right): return InputLabel(name: "Right Stick", symbol: "r.joystick")
        default: return InputLabel(name: input.name)
        }
    }
}

extension DeviceRuntime {
    /// How the user sees one input of this device type: its name and, when it
    /// has one, an SF Symbol name (then chips show the symbol alone). A
    /// gamepad's come from the device (`labels`); a Joy-Con's from a fixed
    /// table in the same symbol family, l.* on the left Joy-Con, r.* on the right.
    public func label(of input: Input) -> InputLabel {
        switch deviceType.family {
        case .gamepad: labels.label(of: input)
        case .joyCon: joyConLabel(of: input)
        }
    }

    private func joyConLabel(of input: Input) -> InputLabel {
        let side = JoyConLayout.forDeviceType(deviceType)?.side == .left ? "l" : "r"
        switch input {
        case .press: return InputLabel(name: "Stick Press", symbol: "\(side).joystick.press.down")
        case .free: return InputLabel(name: input.name, symbol: "\(side).joystick")
        case let .direction(direction, _):
            return InputLabel(name: input.name, symbol: "\(side).joystick.tilt.\(direction.rawValue)")
        case let .button(key):
            let symbol: String? = switch key {
            case "ZR": "zr.rectangle.roundedtop"
            case "ZL": "zl.rectangle.roundedtop"
            case "R": "r.rectangle.roundedbottom"
            case "L": "l.rectangle.roundedbottom"
            case "A", "B", "X", "Y": "\(key.lowercased()).circle"
            case "+": "plus.circle"
            case "−": "minus.circle"
            case "Home": "house.circle"
            case "Capture": "camera.circle"
            case "Up", "Down", "Left", "Right": "dpad.\(key.lowercased()).fill"
            default: nil
            }
            return InputLabel(name: key, symbol: symbol)
        }
    }
}

/// The inputs of an extended gamepad, named by GameController's element keys,
/// in display order: bumpers, triggers, face buttons, D-pad, Menu/View/Home,
/// left stick (click, directions, free), right stick (the same). Inputs
/// GameController doesn't expose (the Elite 2's paddles) are not listed.
public enum GamepadLayout {
    public static let leftStick = "Left Thumbstick"
    public static let rightStick = "Right Thumbstick"

    public static func stickInput(_ stick: Stick, _ direction: StickDirection) -> Input { .direction(direction, stick) }

    public static func freeStick(_ stick: Stick) -> Input { .free(stick) }

    /// The click of a stick is a button; the stick belongs to it by name only.
    public static func stickButton(_ stick: Stick) -> Input { .press(stick) }

    public static let buttons: [Input] = [
        "Left Shoulder", "Right Shoulder", "Left Trigger", "Right Trigger",
        "Button A", "Button B", "Button X", "Button Y",
        "Direction Pad Up", "Direction Pad Left", "Direction Pad Right", "Direction Pad Down",
        "Button Menu", "Button Options", "Button Home",
    ].map(Input.button)

    public static func stickInputs(_ stick: Stick) -> [Input] {
        [stickButton(stick)] + StickDirection.allCases.map { stickInput(stick, $0) } + [freeStick(stick)]
    }

    public static let inputs: [Input] = buttons + stickInputs(.left) + stickInputs(.right)
}

/// Every input a device type offers, in display order; empty for a type
/// Telekin can't read.
public func inputs(of type: DeviceType) -> [Input] {
    switch type.family {
    case .joyCon: JoyConLayout.forDeviceType(type)?.inputs ?? []
    case .gamepad: GamepadLayout.inputs
    }
}

extension DeviceType {
    /// The type of the gamepad whose GameController `productCategory` is given; nil for a Joy-Con, which
    /// GameController also lists and JoyConHID reads as raw HID.
    public static func gamepad(productCategory: String) -> DeviceType? {
        productCategory.contains("Joy-Con") ? nil : DeviceType(name: productCategory, family: .gamepad)
    }
}
