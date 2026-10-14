import Foundation
import Testing
@testable import TelekinCore

private func known(_ rows: [Mapping]) -> KnownDeviceType {
    var known = KnownDeviceType(deviceType: joyConR, deadZonePercent: 15)
    known.configured = true
    known.mappings = rows
    return known
}

@Test func aModifierInputIsTapOnly() {
    let zrChain = mapping([.button("ZR")], .button("A"), key("F5"))
    let zrAlone = mapping([], .button("ZR"), key("F12"))
    let plain = mapping([], .button("B"), key("F1"))
    let k = known([zrChain, zrAlone, plain])
    #expect(k.tapOnly(zrAlone))
    #expect(!k.tapOnly(zrChain))
    #expect(!k.tapOnly(plain))
}

@Test func aDisabledModifierMappingMakesNothingTapOnly() {
    let zrChain = mapping([.button("ZR")], .button("A"), key("F5"), enabled: false)
    let zrAlone = mapping([], .button("ZR"), key("F12"))
    #expect(!known([zrChain, zrAlone]).tapOnly(zrAlone))
}

@Test func layersAreOrderedByModifierCountThenCanonicalInputOrder() {
    let two = mapping([.button("ZR"), .button("R")], .button("A"), key("F1"))
    let rOnly = mapping([.button("R")], .button("A"), key("F2"))
    let zrOnly = mapping([.button("ZR")], .button("A"), key("F3"))
    let none = mapping([], .button("A"), key("F4"))
    let layers = known([two, rOnly, zrOnly, none]).layers
    #expect(layers.map(\.modifiers) == [[], [.button("ZR")], [.button("R")], [.button("ZR"), .button("R")]])
}

@Test func rowsInALayerFollowCanonicalInputOrderAndRowsWithoutInputComeLast() {
    let b = mapping([], .button("B"), key("F1"))
    let zr = mapping([], .button("ZR"), key("F2"))
    let up = mapping([], .stick(.up), key("F3"))
    let free = mapping([], .freeStick, Action(effect: .scroll, keys: nil))
    let blank = mapping([], nil, nil)
    let layers = known([blank, free, up, b, zr]).layers
    #expect(layers.count == 1)
    #expect(layers[0].rows.map(\.id) == [zr, b, up, free, blank].map(\.id))
}

@Test func aChainChangeMovesTheRowIntoAnotherLayer() {
    let row = mapping([], .button("A"), key("F1"))
    var k = known([row])
    #expect(k.layers.map(\.modifiers) == [[]])
    k.mappings[0].modifiers = [.button("ZR")]
    #expect(k.layers.map(\.modifiers) == [[.button("ZR")]])
}

@Test func aChainIsDescribedModifiersFirstInCanonicalOrder() {
    let row = mapping([.button("R"), .button("ZR")], .button("A"), key("F1"))
    #expect(known([row]).chainDescription(row) == "ZR + R + A")
    #expect(known([mapping([], nil, nil)]).chainDescription(mapping([], nil, nil)) == "No Input")
}

@Test func theDuplicatesOfARowAreTheOtherActiveRowsFiringWithIt() {
    let a = mapping([], .button("A"), key("F1"))
    let twin = mapping([], .button("A"), key("F2"))
    let off = mapping([], .button("A"), key("F3"), enabled: false)
    let other = mapping([], .button("B"), key("F4"))
    let k = known([a, twin, off, other])
    #expect(k.duplicates(of: a).map(\.id) == [twin.id])
    #expect(k.duplicates(of: other).isEmpty)
}

@Test func theModifierMappingsAnInputIsPartOfAreListed() {
    let zrChain = mapping([.button("ZR")], .button("A"), key("F5"))
    let zrAlone = mapping([], .button("ZR"), key("F12"))
    let k = known([zrChain, zrAlone])
    #expect(k.chainsUsingAsModifier(.button("ZR")).map(\.id) == [zrChain.id])
}

@Test func keycapsSplitModifiersAndKey() {
    let combo = KeyCombo(modifiers: [.command, .shift], key: "]")
    #expect(combo.caps == ["⇧", "⌘", "]"])
    #expect(KeyCombo(modifiers: [], key: "F12").caps == ["F12"])
}

@Test func theStickClickIsLabelledInTitleCaseButKeepsItsStoredName() {
    #expect(Input.button("Stick press").displayName == "Stick Press")
    #expect(Input.button("Stick press").name == "Stick press")
    #expect(Input.button("ZR").displayName == "ZR")
    #expect(known([mapping([.button("ZR")], .button("Stick press"), key("F1"))]).chainDescription(mapping([.button("ZR")], .button("Stick press"), nil)) == "ZR + Stick Press")
}
