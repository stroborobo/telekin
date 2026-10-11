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
