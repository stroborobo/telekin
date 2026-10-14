import Foundation
import Testing
@testable import TelekinCore

@Test func functionKeysAreNamed() {
    #expect(KeyCombo.recorded(keyCode: 111, modifiers: [], characters: "\u{F70F}")?.key == "F12")
}

@Test func modifiersComeFirstInMacOSOrder() {
    let combo = KeyCombo(modifiers: [.command, .shift, .control, .option], key: "F12")
    #expect(combo.label == "⌃⌥⇧⌘F12")
}

@Test func specialKeysUseTheirSymbols() {
    #expect(KeyCombo(modifiers: [], key: "Return").label == "↩")
    #expect(KeyCombo(modifiers: [.option], key: "Delete").label == "⌥⌫")
    #expect(KeyCombo(modifiers: [], key: "Esc").label == "⎋")
    #expect(KeyCombo(modifiers: [], key: "Up").label == "↑")
}

@Test func aRecordedCharacterKeyIsItsUpperCaseCharacter() {
    #expect(KeyCombo.recorded(keyCode: 30, modifiers: [.command, .shift], characters: "]")?.key == "]")
    #expect(KeyCombo.recorded(keyCode: 13, modifiers: [.command], characters: "w")?.key == "W")
    #expect(KeyCombo.recorded(keyCode: 13, modifiers: [.command], characters: "w")?.label == "⌘W")
}

@Test func aKeyThatTypesNothingCannotBeRecorded() {
    #expect(KeyCombo.recorded(keyCode: 71, modifiers: [], characters: "") == nil)
}

@Test func fnComesFirstInTheLabel() {
    #expect(KeyCombo(modifiers: [.function, .command], key: "A").label == "fn⌘A")
}

@Test func fnIsDroppedForKeysMacOSMarksWithFnItself() {
    // Arrow, navigation and function keys carry the fn flag without fn being held.
    #expect(KeyCombo.recorded(keyCode: 123, modifiers: [.function], characters: "")?.modifiers == [])
    #expect(KeyCombo.recorded(keyCode: 117, modifiers: [.function, .option], characters: "")?.modifiers == [.option])
    #expect(KeyCombo.recorded(keyCode: 111, modifiers: [.function], characters: "")?.modifiers == [])
}

@Test func fnIsKeptForOrdinaryAndSpecialKeys() {
    #expect(KeyCombo.recorded(keyCode: 0, modifiers: [.function], characters: "a")?.modifiers == [.function])
    #expect(KeyCombo.recorded(keyCode: 36, modifiers: [.function], characters: "\r")?.modifiers == [.function])
}

@Test func choosingAKeyKeepsTheModifiers() {
    let current = KeyCombo(modifiers: [.command, .shift], key: "F12")
    #expect(current.choosing("Esc") == KeyCombo(modifiers: [.command, .shift], key: "Esc"))
    #expect(current.choosing("Z").label == "⇧⌘Z")
}

@Test func togglingAModifierAddsAndRemovesItAndUpdatesTheLabel() {
    let f5 = KeyCombo(modifiers: [], key: "F5")
    let withOption = f5.toggling(.option)
    #expect(withOption.modifiers == [.option])
    #expect(withOption.label == "⌥F5")
    #expect(withOption.toggling(.option) == f5)
}

@Test func theCapsAreOnePerModifierAndTheKey() {
    #expect(KeyCombo(modifiers: [.command, .shift], key: "]").caps == ["⇧", "⌘", "]"])
    #expect(KeyCombo(modifiers: [], key: "F12").caps == ["F12"])
}

@Test func theCombinationIsStoredAsModifiersAndKey() throws {
    let json = try JSONEncoder().encode(KeyCombo(modifiers: [.command], key: "W"))
    let object = try JSONSerialization.jsonObject(with: json) as? [String: Any]
    #expect(Set(object?.keys ?? [:].keys) == ["modifiers", "key"])
}
