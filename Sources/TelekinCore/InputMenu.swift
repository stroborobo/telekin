/// One entry of the input menu: what it picks, how it reads, its symbol, and
/// whether it is the current choice (a checkmark).
public struct InputMenuItem: Equatable, Sendable {
    public let input: Input
    public let title: String
    public let symbol: String?
    /// The short name the view draws like a symbol (thin rounded outline) when the input has no symbol: the rule of
    /// a chip (`Chip(input:on:)`), in every menu that lists inputs. Nil when the symbol shows.
    public let drawnName: String?
    public let selected: Bool
}

/// One stick of the input menu: its directions (a submenu, even when every
/// one is left out), the free stick and its press, in that order.
public struct InputMenuStick: Equatable, Sendable {
    public let title: String
    public let directionsTitle: String
    public let directions: [InputMenuItem]
    public let free: InputMenuItem?
    public let press: InputMenuItem?
}

/// The menu behind every input chip, as the Core describes it: the buttons,
/// then one section per stick. The view renders this and decides nothing.
public struct InputMenu: Equatable, Sendable {
    /// "Record Controller…" when asked for and the device is connected, else nil. The event comes from the caller
    /// (a recording of this chip's row).
    public let recordTitle: String?
    public let buttonsTitle: String
    /// "Remove" when asked for (the menu of a modifier chip), else nil; the event comes from the caller.
    public let removeTitle: String?
    public let buttons: [InputMenuItem]
    public let sticks: [InputMenuStick]
}

extension DeviceRuntime {
    /// The input menu of this device type. `excluded` inputs are left out
    /// (the current one never); a stick's directions and free movement only when `allowStick` (a stick is never a modifier).
    /// `offersRecord`: the menu may start a recording (it does only while a device is connected). `offersRemove`: the
    /// menu of a modifier chip, which can also remove it.
    public func inputMenu(current: Input?, excluded: Set<Input>, allowStick: Bool, offersRecord: Bool = false,
                          offersRemove: Bool = false) -> InputMenu {
        let recordTitle = offersRecord && connected ? "Record Controller…" : nil
        func item(_ input: Input, title: String? = nil) -> InputMenuItem? {
            guard !excluded.contains(input) || input == current else { return nil }
            let label = label(of: input)
            return InputMenuItem(input: input, title: title ?? label.name, symbol: label.symbol,
                                 drawnName: label.symbol == nil ? label.name : nil, selected: input == current)
        }

        switch deviceType.family {
        case .gamepad:
            return InputMenu(
                recordTitle: recordTitle, buttonsTitle: "Buttons", removeTitle: offersRemove ? "Remove" : nil,
                buttons: GamepadLayout.buttons.compactMap { item($0) },
                sticks: [(Stick.left, "Left Stick"), (Stick.right, "Right Stick")].map { stick, title in
                    InputMenuStick(
                        title: title, directionsTitle: "Direction",
                        directions: allowStick ? StickDirection.allCases.compactMap { item(.direction($0, stick)) } : [],
                        free: allowStick ? item(.free(stick), title: "Free") : nil,
                        press: item(.press(stick), title: "Click"))
                })
        case .joyCon:
            let buttons = (JoyConLayout.forDeviceType(deviceType)?.inputs ?? []).filter { input in
                if case .button = input { true } else { false }
            }
            return InputMenu(
                recordTitle: recordTitle, buttonsTitle: "Buttons", removeTitle: offersRemove ? "Remove" : nil,
                buttons: buttons.compactMap { item($0) },
                sticks: [InputMenuStick(
                    title: "Stick", directionsTitle: "Direction",
                    directions: allowStick ? StickDirection.allCases.compactMap { item(.stick($0), title: $0.rawValue.capitalized) } : [],
                    free: allowStick ? item(.freeStick, title: "Free") : nil,
                    press: item(.press(.joyCon), title: "Press"))])
        }
    }
}
