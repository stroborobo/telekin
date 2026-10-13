import Foundation
import Testing
@testable import TelekinCore

func status(_ row: Mapping, among rows: [Mapping]) -> MappingStatus {
    var known = KnownDeviceType(deviceType: joyConR, deadZonePercent: 15)
    known.mappings = rows
    return known.status(of: row)
}

@Test func aRowWithoutInputOrActionIsIncomplete() {
    let row = mapping([], nil, key("F12"))
    #expect(status(row, among: [row]) == .incomplete)
}

@Test func aKeyComboWithoutKeysIsIncomplete() {
    let row = mapping([], .button("A"), Action(effect: .keyCombo, keys: nil))
    #expect(status(row, among: [row]) == .incomplete)
}

@Test func aContinuousActionOnAButtonIsInvalid() {
    let row = mapping([], .button("A"), Action(effect: .mouseMove, keys: nil))
    #expect(status(row, among: [row]) == .invalid)
}

@Test func aTriggerActionOnTheFreeStickIsInvalid() {
    let row = mapping([], .freeStick, key("F12"))
    #expect(status(row, among: [row]) == .invalid)
}

@Test func twoRowsWithTheSameChainAreDuplicates() {
    let first = mapping([], .button("A"), key("F12"))
    let second = mapping([], .button("A"), key("Return", 36))
    #expect(status(first, among: [first, second]) == .duplicate)
}

@Test func theFreeStickAndAStickDirectionAreDuplicates() {
    let free = mapping([], .freeStick, Action(effect: .scroll, keys: nil))
    let up = mapping([], .stick(.up), key("Up", 126))
    #expect(status(free, among: [free, up]) == .duplicate)
    #expect(status(up, among: [free, up]) == .duplicate)
}

@Test func differentModifiersAreNoDuplicates() {
    let first = mapping([], .button("A"), key("F12"))
    let second = mapping([.button("ZR")], .button("A"), key("F5", 96))
    #expect(status(first, among: [first, second]) == .ok)
}

@Test func aDisabledDuplicateIsNoDuplicate() {
    let first = mapping([], .button("A"), key("F12"))
    let second = mapping([], .button("A"), key("Return", 36), enabled: false)
    #expect(status(first, among: [first, second]) == .ok)
    #expect(status(second, among: [first, second]) == .ok)
}
