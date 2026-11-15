import Testing
@testable import TelekinCore

/// A keyboard layout as the character each key code types per layer.
private func layout(_ table: [KeyLayer: [Int: String]]) -> @Sendable (Int, KeyLayer) -> String? {
    { code, layer in table[layer]?[code] }
}

private let us = layout([.base: [6: "z", 16: "y", 33: "[", 30: "]", 44: "/"], .shift: [33: "{", 44: "?"]])
// German: Z and Y swapped, "[" only with Option, "/" only with Shift.
private let german = layout([.base: [16: "z", 6: "y"], .shift: [26: "/"], .option: [23: "[", 22: "]"]])

@Test func aNamedKeyIsItselfOnAnyLayout() {
    let combo = KeyCombo(modifiers: [.command], key: "F12")
    #expect(keyStroke(for: combo, character: us) == KeyStroke(keyCode: 111, modifiers: [.command]))
    #expect(keyStroke(for: combo, character: german) == KeyStroke(keyCode: 111, modifiers: [.command]))
}

@Test func aCharacterKeyIsTheKeyThatTypesItOnTheCurrentLayout() {
    let z = KeyCombo(modifiers: [.command], key: "Z")
    #expect(keyStroke(for: z, character: us)?.keyCode == 6)
    #expect(keyStroke(for: z, character: german)?.keyCode == 16)
}

@Test func aCharacterOnTheBaseLayerAddsNoModifier() {
    let bracket = KeyCombo(modifiers: [.command, .shift], key: "[")
    #expect(keyStroke(for: bracket, character: us) == KeyStroke(keyCode: 33, modifiers: [.command, .shift]))
}

@Test func aCharacterOnlyTypedWithShiftOrOptionAddsThatModifier() {
    let slash = KeyCombo(modifiers: [.command], key: "/")
    #expect(keyStroke(for: slash, character: german) == KeyStroke(keyCode: 26, modifiers: [.command, .shift]))
    let bracket = KeyCombo(modifiers: [.command], key: "[")
    #expect(keyStroke(for: bracket, character: german) == KeyStroke(keyCode: 23, modifiers: [.command, .option]))
}

@Test func theBaseLayerWinsOverShiftAndOption() {
    // "/" is on the base layer of the US layout and with Shift only on German.
    #expect(keyStroke(for: KeyCombo(modifiers: [], key: "/"), character: us)?.modifiers == [])
}

@Test func aCharacterNoLayerTypesCannotBeSent() {
    #expect(keyStroke(for: KeyCombo(modifiers: [], key: "ß"), character: us) == nil)
}

@Test func matchingIgnoresCase() {
    #expect(keyStroke(for: KeyCombo(modifiers: [], key: "Y"), character: us)?.keyCode == 16)
}

// MARK: Modifier key events

@Test func modifiersArePressedInOrderThenTheKeyAndReleasedInReverse() {
    let stroke = KeyStroke(keyCode: 48, modifiers: [.command, .control, .shift])
    #expect(stroke.events(down: true) == [
        KeyEvent(keyCode: 59, down: true, isModifier: true, flags: [.control]),
        KeyEvent(keyCode: 56, down: true, isModifier: true, flags: [.control, .shift]),
        KeyEvent(keyCode: 55, down: true, isModifier: true, flags: [.control, .shift, .command]),
        KeyEvent(keyCode: 48, down: true, isModifier: false, flags: [.control, .shift, .command]),
    ])
    #expect(stroke.events(down: false) == [
        KeyEvent(keyCode: 48, down: false, isModifier: false, flags: [.control, .shift, .command]),
        KeyEvent(keyCode: 55, down: false, isModifier: true, flags: [.control, .shift]),
        KeyEvent(keyCode: 56, down: false, isModifier: true, flags: [.control]),
        KeyEvent(keyCode: 59, down: false, isModifier: true, flags: []),
    ])
}

@Test func aStrokeWithoutModifiersIsJustTheKey() {
    let stroke = KeyStroke(keyCode: 0, modifiers: [])  // A
    #expect(stroke.events(down: true) == [KeyEvent(keyCode: 0, down: true, isModifier: false, flags: [])])
    #expect(stroke.events(down: false) == [KeyEvent(keyCode: 0, down: false, isModifier: false, flags: [])])
}

// MARK: fn flag of arrow, navigation and function keys

@Test func theKeyEventOfAFunctionKeyCarriesFnWithoutAnFnKeyEvent() {
    let stroke = KeyStroke(keyCode: 111, modifiers: [])  // F12
    #expect(stroke.events(down: true) == [KeyEvent(keyCode: 111, down: true, isModifier: false, flags: [.function])])
    #expect(stroke.events(down: false) == [KeyEvent(keyCode: 111, down: false, isModifier: false, flags: [.function])])
}

@Test func arrowAndNavigationKeysCarryFnToo() {
    for code in [126, 125, 123, 124, 115, 119, 116, 121, 117] {  // arrows, Home, End, Page Up/Down, Forward Delete
        #expect(KeyStroke(keyCode: code, modifiers: []).events(down: true).last?.flags == [.function])
    }
}

@Test func fnOnTheKeyEventDoesNotChangeTheModifierEvents() {
    let events = KeyStroke(keyCode: 126, modifiers: [.command]).events(down: true)
    #expect(events == [
        KeyEvent(keyCode: 55, down: true, isModifier: true, flags: [.command]),
        KeyEvent(keyCode: 126, down: true, isModifier: false, flags: [.command, .function]),
    ])
}

@Test func keysWithoutFnImplicationStayWithoutIt() {
    for code in [53, 36, 48, 49, 51] {  // Esc, Return, Tab, Space, Delete
        #expect(KeyStroke(keyCode: code, modifiers: []).events(down: true).last?.flags == [])
    }
}

@Test func theModifierKeyCodes() {
    let all = KeyStroke(keyCode: 0, modifiers: Set(KeyModifier.allCases))
    #expect(all.events(down: true).dropLast().map(\.keyCode) == [63, 59, 58, 56, 55])
}
