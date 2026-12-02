import SwiftUI
import TelekinCore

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

/// The menu behind every input chip: Record Controller…, then what the Core
/// describes (`DeviceRuntime.inputMenu`): the buttons, and per stick its
/// directions, the free stick and its press.
struct InputMenuItems: View {
    let runtime: DeviceRuntime
    let current: Input?
    let excluded: Set<Input>
    let allowStick: Bool
    let record: (() -> Void)?
    /// Set for the menu of a modifier chip: its last item removes the modifier.
    var remove: (() -> Void)? = nil
    let choose: (Input) -> Void

    private func item(_ item: InputMenuItem) -> some View {
        choiceButton(item.title, symbol: item.symbol, selected: item.selected) { choose(item.input) }
    }

    var body: some View {
        let menu = runtime.inputMenu(current: current, excluded: excluded, allowStick: allowStick, offersRecord: record != nil,
                                    offersRemove: remove != nil)
        if let record, let title = menu.recordTitle {
            Button(title, action: record)
            Divider()
        }
        Section(menu.buttonsTitle) {
            ForEach(menu.buttons, id: \.input) { item($0) }
        }
        ForEach(menu.sticks, id: \.title) { stick in
            Section(stick.title) {
                Menu(stick.directionsTitle) {
                    ForEach(stick.directions, id: \.input) { item($0) }
                }
                if let free = stick.free { item(free) }
                if let press = stick.press { item(press) }
            }
        }
        if let remove, let title = menu.removeTitle {
            Divider()
            Button(title, action: remove)
        }
    }
}

/// The menu behind the action button; incompatible effects stay selectable
/// and make the row show "invalid".
struct EffectMenuItems: View {
    let current: Effect?
    /// Ignore is offered in an app's scope; under All Apps only a row that already has it still shows it.
    let inApp: Bool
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
        if offersIgnore(inApp: inApp, current: current) {
            Divider()
            choiceButton(effectLabel(.ignore), symbol: effectSymbol(.ignore), selected: current == .ignore) { choose(.ignore) }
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
    case .ignore: "Ignore"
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
    case .ignore: "nosign"
    }
}
