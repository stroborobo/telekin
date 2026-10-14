import Testing
@testable import TelekinCore

@Test func theFunctionKeysRunFromF1ToF20() {
    #expect(KeyCatalogue.functionKeys.map(\.name) == (1...20).map { "F\($0)" })
    #expect(KeyCatalogue.named("F12")?.keyCode == 111)
    #expect(KeyCatalogue.named("F13")?.keyCode == 105)
}

@Test func escIsAmongTheSpecialKeys() {
    #expect(KeyCatalogue.named("Esc")?.keyCode == 53)
    #expect(KeyCatalogue.specialKeys.map(\.name) == ["Esc", "Return", "Tab", "Space", "Delete", "Forward Delete"])
}

@Test func theNavigationKeysAreComplete() {
    #expect(KeyCatalogue.navigationKeys.map(\.name) == ["Up", "Down", "Left", "Right", "Home", "End", "Page Up", "Page Down"])
}

@Test func everyNamedKeyHasAUniqueKeyCodeAndAName() {
    let all = KeyCatalogue.all
    #expect(Set(all.map(\.keyCode)).count == all.count)
    #expect(Set(all.map(\.name)).count == all.count)
    for key in all { #expect(KeyCatalogue.named(keyCode: key.keyCode) == key) }
}
