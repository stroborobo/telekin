import SwiftUI
import TelekinCore

private let stickPress = Input.button("Stick press")

/// A menu item with a checkmark on the current choice.
private func choiceButton(_ title: String, symbol: String? = nil, selected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        if selected {
            Label(title, systemImage: "checkmark")
        } else if let symbol {
            Label(title, systemImage: symbol)
        } else {
            Text(title)
        }
    }
}

/// The menu behind every input chip: Record on Controller…, then Buttons and
/// Stick (Direction ▸, Free, Press). `excluded` inputs are left out; the free
/// stick only when `allowFree` is false.
struct InputMenuItems: View {
    let known: KnownDeviceType
    let current: Input?
    let excluded: Set<Input>
    let allowFree: Bool
    let record: (() -> Void)?
    let choose: (Input) -> Void

    private var inputs: [Input] { TelekinCore.inputs(of: known.deviceType) }
    private func symbol(for input: Input) -> String? { TelekinCore.symbol(of: input, on: known.deviceType) }
    private func offered(_ input: Input) -> Bool { !excluded.contains(input) || input == current }

    var body: some View {
        if let record, known.connected {
            Button("Record on Controller…", action: record)
            Divider()
        }
        if known.deviceType.family == .gamepad {
            gamepadBody
        } else {
            joyConBody
        }
    }

    /// Buttons (the D-pad among them), then one section per stick.
    @ViewBuilder private var gamepadBody: some View {
        let stickButtons = Set([GamepadLayout.leftStick, GamepadLayout.rightStick].map(GamepadLayout.stickButton))
        Section("Buttons") {
            ForEach(inputs.filter { $0.stick == .none && !stickButtons.contains($0) && offered($0) }, id: \.self) { input in
                choiceButton(input.displayName, symbol: symbol(for: input), selected: input == current) { choose(input) }
            }
        }
        ForEach([(GamepadLayout.leftStick, "Left Stick"), (GamepadLayout.rightStick, "Right Stick")], id: \.0) { id, title in
            Section(title) {
                Menu("Direction") {
                    ForEach(StickDirection.allCases, id: \.self) { direction in
                        let input = GamepadLayout.stickInput(id, direction)
                        if offered(input) {
                            choiceButton(input.displayName, symbol: symbol(for: input),
                                         selected: input == current) { choose(input) }
                        }
                    }
                }
                if allowFree, offered(GamepadLayout.freeStick(id)) {
                    choiceButton("Free", symbol: symbol(for: GamepadLayout.freeStick(id)), selected: current == GamepadLayout.freeStick(id)) { choose(GamepadLayout.freeStick(id)) }
                }
                if offered(GamepadLayout.stickButton(id)) {
                    choiceButton("Click", symbol: symbol(for: GamepadLayout.stickButton(id)), selected: current == GamepadLayout.stickButton(id)) { choose(GamepadLayout.stickButton(id)) }
                }
            }
        }
    }

    @ViewBuilder private var joyConBody: some View {
        Section("Buttons") {
            ForEach(inputs.filter { $0.stick == .none && $0 != stickPress && offered($0) }, id: \.self) { input in
                choiceButton(input.displayName, symbol: symbol(for: input), selected: input == current) { choose(input) }
            }
        }
        Section("Stick") {
            Menu("Direction") {
                ForEach(StickDirection.allCases, id: \.self) { direction in
                    let input = Input.stick(direction)
                    if offered(input) {
                        choiceButton(direction.rawValue.capitalized, symbol: symbol(for: input), selected: input == current) { choose(input) }
                    }
                }
            }
            if allowFree, offered(.freeStick) {
                choiceButton("Free", symbol: symbol(for: .freeStick), selected: current == .freeStick) { choose(.freeStick) }
            }
            if offered(stickPress) {
                choiceButton("Press", symbol: symbol(for: stickPress), selected: current == stickPress) { choose(stickPress) }
            }
        }
    }
}

/// The menu behind the action button; incompatible effects stay selectable
/// and make the row show "invalid".
struct EffectMenuItems: View {
    let current: Effect?
    let choose: (Effect) -> Void

    var body: some View {
        ForEach([Effect.keyCombo, .missionControl, .leftClick, .rightClick, .middleClick], id: \.self) { effect in
            choiceButton(effectLabel(effect), symbol: effectSymbol(effect), selected: effect == current) { choose(effect) }
        }
        Divider()
        Section("Free Stick Only") {
            ForEach([Effect.mouseMove, .scroll], id: \.self) { effect in
                choiceButton(effectLabel(effect), symbol: effectSymbol(effect), selected: effect == current) { choose(effect) }
            }
        }
    }
}

func effectLabel(_ effect: Effect) -> String {
    switch effect {
    case .keyCombo: "Key Combination"
    case .missionControl: "Mission Control"
    case .leftClick: "Left Click"
    case .rightClick: "Right Click"
    case .middleClick: "Middle Click"
    case .mouseMove: "Move Mouse"
    case .scroll: "Scroll"
    }
}

func effectSymbol(_ effect: Effect) -> String {
    switch effect {
    case .keyCombo: "keyboard"
    case .missionControl: "rectangle.3.group"
    case .leftClick: "cursorarrow.click"
    case .rightClick: "cursorarrow.click.2"
    case .middleClick: "cursorarrow.click"
    case .mouseMove: "arrow.up.and.down.and.arrow.left.and.right"
    case .scroll: "arrow.up.and.down"
    }
}
