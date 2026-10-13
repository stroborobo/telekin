import Foundation
import Testing
@testable import TelekinCore

@Test func functionKeysAreNamed() {
    #expect(KeyCombo.make(keyCode: 111, modifiers: [], characters: "\u{F70F}").label == "F12")
}

@Test func modifiersComeFirstInMacOSOrder() {
    #expect(KeyCombo.make(keyCode: 111, modifiers: [.command, .shift, .control, .option], characters: "").label == "⌃⌥⇧⌘F12")
}

@Test func specialKeysUseTheirSymbols() {
    #expect(KeyCombo.make(keyCode: 36, modifiers: [], characters: "\r").label == "↩")
    #expect(KeyCombo.make(keyCode: 51, modifiers: [.option], characters: "\u{7F}").label == "⌥⌫")
    #expect(KeyCombo.make(keyCode: 53, modifiers: [], characters: "\u{1B}").label == "⎋")
    #expect(KeyCombo.make(keyCode: 126, modifiers: [], characters: "").label == "↑")
}

@Test func letterKeysAreUppercase() {
    #expect(KeyCombo.make(keyCode: 30, modifiers: [.command, .shift], characters: "]").label == "⇧⌘]")
    #expect(KeyCombo.make(keyCode: 13, modifiers: [.command], characters: "w").label == "⌘W")
}

@Test func fnComesFirstInTheLabel() {
    #expect(KeyCombo.make(keyCode: 0, modifiers: [.function, .command], characters: "a").label == "fn⌘A")
}

@Test func fnIsDroppedForKeysMacOSMarksWithFnItself() {
    // Arrow, navigation and function keys carry the fn flag without fn being held.
    #expect(KeyCombo.make(keyCode: 123, modifiers: [.function], characters: "").modifiers == [])
    #expect(KeyCombo.make(keyCode: 117, modifiers: [.function, .option], characters: "").modifiers == [.option])
    #expect(KeyCombo.make(keyCode: 111, modifiers: [.function], characters: "").modifiers == [])
}

@Test func fnIsKeptForOrdinaryKeys() {
    #expect(KeyCombo.make(keyCode: 0, modifiers: [.function], characters: "a").modifiers == [.function])
}

@Test func aStoredComboWithoutFnStillDecodes() throws {
    let json = #"{"keyCode":111,"modifiers":["command"],"label":"⌘F12"}"#
    let combo = try JSONDecoder().decode(KeyCombo.self, from: Data(json.utf8))
    #expect(combo.modifiers == [.command])
}
