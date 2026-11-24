import Testing
@testable import TelekinCore

private let wow = "com.blizzard.wow"

private func settings(_ rows: [Mapping], extras: [ExtraModifier] = []) -> DeviceSettings {
    DeviceSettings(deviceType: joyConR, deadZonePercent: 15, mappings: rows, extraModifiers: extras)
}

private func forApp(_ app: String, _ row: Mapping) -> Mapping {
    Mapping(id: row.id, enabled: row.enabled, modifiers: row.modifiers, input: row.input, action: row.action, forApp: app)
}

/// Spec 1.5.0 example: "A -> Return" is general, "A -> Space" is World of Warcraft's.
@Test func theAppsMappingReplacesTheGeneralOneWithTheSameChainOnly() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(wow, mapping([], .button("A"), key("Space")))
    let s = settings([general, own])
    #expect(s.chainMeaning(of: general, scope: wow).replacedBy.map(\.id) == [own.id])
    #expect(!s.chainMeaning(of: general, scope: wow).applies)
    #expect(s.chainMeaning(of: general, scope: nil).applies)
    #expect(s.chainMeaning(of: own, scope: wow).applies)
    #expect(!s.chainMeaning(of: own, scope: nil).applies)
}

@Test func anAppsMappingThatIsOffReplacesNothing() {
    let general = mapping([], .button("A"), key("Return"))
    let off = forApp(wow, mapping([], .button("A"), key("Space"), enabled: false))
    #expect(settings([general, off]).chainMeaning(of: general, scope: wow).applies)
}

@Test func theFreeStickAndADirectionNeitherReplaceNorDuplicateEachOther() {
    let free = mapping([], .freeStick, Action(effect: .mouseMove, keys: nil))
    let up = forApp(wow, mapping([], .stick(.up), key("W")))
    let s = settings([free, up])
    #expect(s.chainMeaning(of: free, scope: wow).applies && s.chainMeaning(of: up, scope: wow).applies)
    #expect(s.chainMeaning(of: free, scope: wow).conflicts.isEmpty)
}

@Test func aMoveMeetsTheTargetsMappingsWithTheSameChainActiveOrNot() {
    let general = mapping([], .button("A"), key("Return"))
    let off = forApp(wow, mapping([], .button("A"), key("Space"), enabled: false))
    #expect(settings([general, off]).chainMeaning(of: general, scope: wow).conflicts.map(\.id) == [off.id])
}

@Test func aMappingWithAStickAmongItsModifiersNeverApplies() {
    let old = mapping([.stick(.up)], .button("A"), key("F5"))
    let s = settings([old])
    #expect(!s.chainMeaning(of: old, scope: nil).applies)
    #expect(s.status(of: old) == .invalid)
}

@Test func aStickDirectionAsAnExtraModifierIsKeptButNeverCounts() {
    let s = settings([], extras: [ExtraModifier(.stick(.up)), ExtraModifier(.button("ZR"))])
    #expect(s.applyingExtraModifiers(frontApp: nil) == [.button("ZR")])
    #expect(s.extraModifierChips(forApp: nil).count == 2)
    let (state, _) = reduce(AppState(settings: [s]), .addExtraModifier(joyConR, forApp: nil, .stick(.down)), now: t0)
    #expect(state.known(joyConR)!.settings!.extraModifiers.count == 2, "AddExtraModifier refuses a stick input")
}
