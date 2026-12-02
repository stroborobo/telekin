import Foundation
import Testing
@testable import TelekinCore

// The key menu as the Core describes it (spec 1.8.1, R11; UI `key_menu`): the record item, then the section Key with
// its groups; the keys of the current keyboard layout come in as a value, the Core does not read the system.

private let layout = LayoutKeys(letters: ["A", "B", "C"], digits: ["0", "1"], punctuation: [",", ".", "/"])

@Test func theKeyMenuIsTheRecordItemThenTheKeyGroupsInTheSpecsOrder() {
    let menu = KeyMenu.make(current: nil, layout: layout)
    #expect(menu.recordTitle == "Record Keyboard…")
    #expect(menu.sectionTitle == "Key")
    #expect(menu.groups.map(\.title) == ["Letters and Digits", "Punctuation", "Function Keys", "Special Keys", "Navigation"])
}

@Test func lettersAndDigitsAreTwoPartsOfOneGroupTheOtherGroupsHaveOne() {
    let groups = KeyMenu.make(current: nil, layout: layout).groups
    #expect(groups[0].parts.map { $0.map(\.key) } == [["A", "B", "C"], ["0", "1"]])
    #expect(groups[1].parts.map { $0.map(\.key) } == [[",", ".", "/"]])
    #expect(groups[2].parts.map { $0.map(\.key) } == [(1...20).map { "F\($0)" }])
    #expect(groups[3].parts.map { $0.map(\.key) } == [["Esc", "Return", "Tab", "Space", "Delete", "Forward Delete"]])
    #expect(groups[4].parts.map { $0.map(\.key) } == [["Up", "Down", "Left", "Right", "Home", "End", "Page Up", "Page Down"]])
}

@Test func theCurrentKeyAloneIsChecked() {
    let combo = KeyCombo(modifiers: [.command], key: "B")
    let groups = KeyMenu.make(current: combo, layout: layout).groups
    #expect(groups.flatMap(\.parts).flatMap { $0 }.filter(\.selected).map(\.key) == ["B"])
    #expect(KeyMenu.make(current: KeyCombo(modifiers: [], key: "Esc"), layout: layout).groups[3].parts[0][0].selected)
    #expect(KeyMenu.make(current: nil, layout: layout).groups.flatMap(\.parts).flatMap { $0 }.allSatisfy { !$0.selected })
}
