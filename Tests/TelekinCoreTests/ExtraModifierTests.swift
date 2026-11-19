import Foundation
import Testing
@testable import TelekinCore

// Buttons that count as modifiers without a mapping (spec 1.4.0, DD-29).

private let wow = "com.blizzard.worldofwarcraft"
private let claude = "com.anthropic.claudefordesktop"

/// The right Joy-Con, connected, with both apps known, `front` in front and `extras` declared.
private func world(_ rows: [Mapping], extras: [ExtraModifier] = [], front: String? = nil) -> AppState {
    var state = connected(rows)
    state.apps = [KnownApp(bundleID: wow, name: "World of Warcraft"), KnownApp(bundleID: claude, name: "Claude")]
    state.devices[0].settings?.extraModifiers = extras
    state.frontAppID = front
    return state
}

private func forApp(_ app: String, _ row: Mapping) -> Mapping {
    var row = row
    row.forApp = app
    return row
}

private let zr = Modifier.button("ZR")

// MARK: the tests AddExtraModifier names

@Test func withAnExtraModifierHeldAMappingWithoutModifiersDoesntFire() {
    let a = mapping([], .button("A"), key("Return"))
    let (state, outputs) = run(world([a], extras: [ExtraModifier(zr)]), [(press("ZR"), t0), (press("A"), t0 + 0.5)])
    #expect(outputs.isEmpty)
    #expect(state.running.isEmpty)
    // Without the extra modifier the same presses fire it, so the list is what keeps it quiet.
    let (_, without) = run(world([a]), [(press("ZR"), t0), (press("A"), t0 + 0.5)])
    #expect(without == [.actionStarted(a)])
}

@Test func withAnExtraModifierHeldAMappingThatNamesItFires() {
    let a = mapping([], .button("A"), key("Return"))
    let zrA = mapping([zr], .button("A"), key("F5"))
    let (_, outputs) = run(world([a, zrA], extras: [ExtraModifier(zr)]), [(press("ZR"), t0), (press("A"), t0 + 0.5)])
    #expect(outputs == [.actionStarted(zrA)])
}

@Test func anAppsExtraModifierCountsOnlyWhileThatAppIsInFront() {
    // The spec's example: World of Warcraft reads "LT + Menu" itself; Telekin maps "Menu -> Esc" for it.
    let menu = forApp(wow, mapping([], .button("Plus"), key("Esc")))
    let extras = [ExtraModifier(forApp: wow, zr)]
    let (_, inWoW) = run(world([menu], extras: extras, front: wow), [(press("ZR"), t0), (press("Plus"), t0 + 0.5)])
    #expect(inWoW.isEmpty, "LT + Menu sends nothing")
    let (_, alone) = run(world([menu], extras: extras, front: wow), [(press("Plus"), t0)])
    #expect(alone == [.actionStarted(menu)], "Menu alone sends Esc")
    let general = mapping([], .button("Plus"), key("F1"))
    let (_, elsewhere) = run(world([general], extras: extras, front: claude), [(press("ZR"), t0), (press("Plus"), t0 + 0.5)])
    #expect(elsewhere == [.actionStarted(general)], "in another app ZR is no modifier")
}

@Test func theExtraModifiersOwnMappingFiresOnATapOnly() {
    let own = mapping([], .button("ZR"), key("Tab"))
    let start = world([own], extras: [ExtraModifier(zr)])
    let (_, pressed) = run(start, [(press("ZR"), t0)])
    #expect(pressed.isEmpty, "a press alone may still become a hold")
    let (_, tapped) = run(start, [(press("ZR"), t0), (release("ZR"), t0 + 0.1)])
    #expect(tapped == [.actionTapped(own)])
    let (_, held) = run(start, [(press("ZR"), t0), (release("ZR"), t0 + 2)])
    #expect(held.isEmpty)
    #expect(start.known(joyConR)!.settings!.tapOnly(own))
}

// MARK: adding and removing

@Test func anExtraModifierIsAddedOncePerScopeAndSetsTheTypeUp() {
    var start = world([])
    start.devices[0].settings = nil
    let (state, _) = run(start, [(.addExtraModifier(joyConR, forApp: nil, zr), t0),
                                 (.addExtraModifier(joyConR, forApp: nil, zr), t0),
                                 (.addExtraModifier(joyConR, forApp: wow, zr), t0)])
    #expect(state.known(joyConR)!.configured)
    #expect(state.known(joyConR)!.settings!.extraModifiers == [ExtraModifier(zr), ExtraModifier(forApp: wow, zr)])
}

@Test func anExtraModifierIsRefusedForAnUnknownAppAndWhileARecordingRuns() {
    let (unknown, _) = reduce(world([]), .addExtraModifier(joyConR, forApp: "com.example.unknown", zr), now: t0)
    #expect(unknown.known(joyConR)!.settings!.extraModifiers.isEmpty)
    let row = mapping([], .button("A"), key("Return"))
    let (recording, _) = reduce(world([row], extras: [ExtraModifier(.button("R"))]), .startInputRecording(row.id), now: t0)
    let (added, _) = reduce(recording, .addExtraModifier(joyConR, forApp: nil, zr), now: t0)
    #expect(added.known(joyConR)!.settings!.extraModifiers == [ExtraModifier(.button("R"))])
    let (removed, _) = reduce(recording, .removeExtraModifier(joyConR, forApp: nil, .button("R")), now: t0)
    #expect(removed.known(joyConR)!.settings!.extraModifiers == [ExtraModifier(.button("R"))])
}

@Test func removingAnExtraModifierRemovesOnlyThatScopesEntry() {
    let start = world([], extras: [ExtraModifier(zr), ExtraModifier(forApp: wow, zr)])
    let (state, _) = reduce(start, .removeExtraModifier(joyConR, forApp: wow, zr), now: t0)
    #expect(state.known(joyConR)!.settings!.extraModifiers == [ExtraModifier(zr)])
}

@Test func removingAnAppOrTheDeviceTypeRemovesItsExtraModifiers() {
    let start = world([], extras: [ExtraModifier(zr), ExtraModifier(forApp: wow, .button("R"))])
    let (noApp, _) = reduce(start, .removeKnownApp(wow), now: t0)
    #expect(noApp.known(joyConR)!.settings!.extraModifiers == [ExtraModifier(zr)])
    let (noType, _) = reduce(start, .removeDeviceType(joyConR), now: t0)
    #expect(noType.known(joyConR)?.settings == nil)
}

// MARK: what the page shows

@Test func tapOnlyCountsTheExtraModifiersTheRowSees() {
    let generalZR = mapping([], .button("ZR"), key("Tab"))
    let ownZR = forApp(wow, mapping([], .button("ZR"), key("F2")))
    let settings = world([generalZR, ownZR], extras: [ExtraModifier(forApp: wow, zr)]).known(joyConR)!.settings!
    #expect(settings.tapOnly(ownZR))
    #expect(!settings.tapOnly(generalZR), "under All Apps the app's extra modifier isn't seen")
    #expect(settings.tapOnly(generalZR, shownFor: wow), "in the app's view it is")
    #expect(!settings.tapOnly(generalZR, shownFor: claude))
}

@Test func anExtraModifierWithoutALayerOfItsOwnGetsAnEmptyOne() {
    let a = forApp(wow, mapping([], .button("A"), key("Return")))
    let zrB = forApp(wow, mapping([.button("R")], .button("B"), key("F3")))
    let extras = [ExtraModifier(forApp: wow, zr), ExtraModifier(forApp: wow, .button("R")), ExtraModifier(.button("Y"))]
    let settings = world([a, zrB], extras: extras).known(joyConR)!.settings!
    let layers = settings.layers(forApp: wow)
    #expect(Set(layers.map(\.modifiers)) == [[], [.button("R")], [zr]])
    #expect(layers.first?.modifiers == [], "fewest modifiers first")
    #expect(layers.first { $0.modifiers == [zr] }?.rows == [])
    #expect(layers.first { $0.modifiers == [.button("R")] }?.rows == [zrB], "R has a layer: no empty one")
    #expect(settings.layers.map(\.modifiers) == [[.button("Y")]], "the general one among the general layers")
}

@Test func theModifiersBlockShowsTheGeneralOnesFirstInAnAppsViewEachInCanonicalOrder() {
    let extras = [ExtraModifier(forApp: wow, .button("R")), ExtraModifier(zr), ExtraModifier(.button("A")),
                  ExtraModifier(forApp: claude, .button("B"))]
    let settings = world([], extras: extras).known(joyConR)!.settings!
    let order = settings.extraModifierChips(forApp: nil).map(\.modifier)
    #expect(Set(order) == [zr, .button("A")])
    let inWoW = settings.extraModifierChips(forApp: wow)
    #expect(inWoW.map(\.forApp) == [nil, nil, wow])
    #expect(Array(inWoW.prefix(2)) == settings.extraModifierChips(forApp: nil), "the same order in both views")
}
