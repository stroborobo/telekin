import Testing
@testable import TelekinCore

@Test func theFunctionKeysRunFromF1ToF20() {
    #expect(KeyCatalogue.functionKeys.map(\.name) == (1...20).map { "F\($0)" })
    #expect(KeyCatalogue.functionKeys.first { $0.name == "F12" }?.keyCode == 111)
    #expect(KeyCatalogue.functionKeys.first { $0.name == "F13" }?.keyCode == 105)
}

@Test func escIsAmongTheSpecialKeys() {
    let esc = KeyCatalogue.specialKeys.first { $0.name == "Esc" }
    #expect(esc?.keyCode == 53)
    #expect(KeyCatalogue.specialKeys.map(\.name) == ["Esc", "Return", "Tab", "Space", "Delete", "Forward Delete"])
}

@Test func theNavigationKeysAreComplete() {
    #expect(KeyCatalogue.navigationKeys.map(\.name) == ["Up", "Down", "Left", "Right", "Home", "End", "Page Up", "Page Down"])
}

@Test func everyCatalogueKeyHasAUniqueKeyCodeAndALabel() {
    let all = KeyCatalogue.functionKeys + KeyCatalogue.specialKeys + KeyCatalogue.navigationKeys
    #expect(Set(all.map(\.keyCode)).count == all.count)
    for key in all { #expect(!KeyCombo(choosing: key, modifiers: []).label.isEmpty) }
}

@Test func choosingAKeyKeepsTheModifiers() {
    let current = KeyCombo.make(keyCode: 111, modifiers: [.command, .shift], characters: "")
    let esc = KeyCatalogue.specialKeys[0]
    let chosen = current.choosing(esc)
    #expect(chosen.modifiers == [.command, .shift])
    #expect(chosen.keyCode == 53)
    #expect(chosen.label == "⇧⌘⎋")
}

@Test func togglingAModifierAddsAndRemovesItAndUpdatesTheLabel() {
    let f5 = KeyCombo.make(keyCode: 96, modifiers: [], characters: "")
    let withOption = f5.toggling(.option)
    #expect(withOption.modifiers == [.option])
    #expect(withOption.label == "⌥F5")
    #expect(withOption.toggling(.option) == f5)
}

@Test func aLayoutNamedKeyKeepsItsNameWhenModifiersChange() {
    let z = KeyCombo(choosing: Key(name: "Z", keyCode: 6), modifiers: [.command])
    #expect(z.label == "⌘Z")
    #expect(z.toggling(.shift).label == "⇧⌘Z")
}
