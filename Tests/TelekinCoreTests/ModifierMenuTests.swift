import Foundation
import Testing
@testable import TelekinCore

// The modifier keycap menu as the Core describes it (spec 1.8.2, R11).

private func lines(_ menu: ModifierMenu) -> [String] {
    menu.items.map { "\($0.title)\($0.selected ? " ✓" : "")" }
}

@Test func theModifierMenuListsTheModifiersInMenuOrderWithTheirSymbols() {
    let menu = ModifierMenu.make(current: nil, taken: [], offersRemove: false)
    #expect(menu.sectionTitle == "Modifier")
    #expect(lines(menu) == ["Command ⌘", "Option ⌥", "Control ⌃", "Shift ⇧", "fn fn"])
    #expect(menu.items.map(\.modifier) == [.command, .option, .control, .shift, .function])
    #expect(menu.removeTitle == nil)
}

@Test func modifiersAlreadyInTheCombinationAreLeftOutExceptTheCurrentOne() {
    let menu = ModifierMenu.make(current: .shift, taken: [.shift, .command], offersRemove: true)
    #expect(lines(menu) == ["Option ⌥", "Control ⌃", "Shift ⇧ ✓", "fn fn"])
    #expect(menu.removeTitle == "Remove")
}
