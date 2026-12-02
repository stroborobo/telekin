import SwiftUI
import TelekinCore

/// A menu item with a checkmark on the current choice. `drawnName`: an input without a symbol shows its chip's drawn
/// short name where the symbol would be (the checkmark wins on the current choice).
private func choiceButton(_ title: String, symbol: String? = nil, drawnName: String? = nil, selected: Bool,
                          action: @escaping () -> Void) -> some View {
    Button(action: action) {
        if selected {
            Label(title, systemImage: "checkmark")
        } else if let symbol {
            Label(title, systemImage: symbol)
        } else if let drawnName {
            Label { Text(title) } icon: { Image(nsImage: DrawnName.menuImage(drawnName)) }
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
        choiceButton(item.title, symbol: item.symbol, drawnName: item.drawnName, selected: item.selected) { choose(item.input) }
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

/// The menu behind the action button; the Core describes it (`EffectMenu`), this only turns it into controls.
struct EffectMenuItems: View {
    let current: Effect?
    /// Ignore is offered in an app's scope; under All Apps only a row that already has it still shows it.
    let inApp: Bool
    let choose: (Effect) -> Void

    private func item(_ item: EffectMenuItem) -> some View {
        choiceButton(item.title, symbol: item.symbol, selected: item.selected) { choose(item.effect) }
    }

    var body: some View {
        ForEach(Array(EffectMenu.make(current: current, inApp: inApp).entries.enumerated()), id: \.offset) { _, entry in
            switch entry {
            case let .item(effect): item(effect)
            case let .section(title, items): Section(title) { ForEach(items, id: \.effect) { item($0) } }
            case .divider: Divider()
            }
        }
    }
}
