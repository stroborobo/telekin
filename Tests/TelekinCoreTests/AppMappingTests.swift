import Foundation
import Testing
@testable import TelekinCore

// Mappings for one app that lie over the general ones (spec 1.3.0, DD-25).

private let wow = "com.blizzard.worldofwarcraft"
private let claude = "com.anthropic.claudefordesktop"
private let apps = [KnownApp(bundleID: wow, name: "World of Warcraft"), KnownApp(bundleID: claude, name: "Claude")]

private func forApp(_ app: String?, _ row: Mapping) -> Mapping {
    var row = row
    row.forApp = app
    return row
}

/// The right Joy-Con, connected, with both apps known and `front` in front.
private func world(_ rows: [Mapping], front: String? = nil) -> AppState {
    var state = connected(rows)
    state.apps = apps
    state.frontAppID = front
    return state
}

private func applying(_ state: AppState) -> Set<UUID> { Set(state.applyingMappings(of: joyConR).map(\.id)) }

// MARK: which mappings apply

@Test func anAppsMappingWinsWithTheSameChainOnlyWhileItsAppIsInFront() {
    // The spec's example: "A -> Return" is general, "A -> Space" is World of Warcraft's.
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(wow, mapping([], .button("A"), key("Space")))
    #expect(applying(world([general, own], front: wow)) == [own.id])
    #expect(applying(world([general, own], front: claude)) == [general.id])
    #expect(applying(world([general, own], front: nil)) == [general.id])
    #expect(applying(world([general, own], front: "com.apple.finder")) == [general.id])
}

@Test func anAppsStickDirectionAndTheGeneralFreeStickAreDifferentChains() {
    let mouse = mapping([], .freeStick, Action(effect: .mouseMove, keys: nil))
    let up = forApp(wow, mapping([], .stick(.up), key("W")))
    let state = world([mouse, up], front: wow)
    #expect(Set(applying(state)) == [mouse.id, up.id], "both apply, as the spec says since 1.5.0")
    #expect(!state.known(joyConR)!.settings!.chainMeaning(of: mouse, scope: wow).isReplaced)
}

@Test func theGeneralMappingsApplyInAnAppWithMappingsOfItsOwnUnlessReplaced() {
    let general = mapping([], .button("B"), key("F1"))
    let own = forApp(wow, mapping([], .button("A"), key("Space")))
    #expect(applying(world([general, own], front: wow)) == [general.id, own.id])
}

@Test func anAppsMappingThatIsOffIncompleteOrInvalidReplacesNothing() {
    let general = mapping([], .button("A"), key("Return"))
    let off = forApp(wow, mapping([], .button("A"), key("Space"), enabled: false))
    let incomplete = forApp(wow, mapping([], .button("A"), nil))
    let invalid = forApp(wow, mapping([], .button("A"), Action(effect: .mouseMove, keys: nil)))
    for row in [off, incomplete, invalid] {
        #expect(applying(world([general, row], front: wow)) == [general.id])
    }
}

@Test func aDifferentModifierSetIsAnotherChain() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(wow, mapping([.button("ZR")], .button("A"), key("Space")))
    #expect(applying(world([general, own], front: wow)) == [general.id, own.id])
}

// MARK: what a row shows

@Test func duplicatesAreTwoActiveMappingsWithOneChainInTheSameScope() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(wow, mapping([], .button("A"), key("Space")))
    let ownToo = forApp(wow, mapping([], .button("A"), key("Tab")))
    let other = forApp(claude, mapping([], .button("A"), key("F12")))
    let settings = world([general, own, ownToo, other]).known(joyConR)!.settings!
    #expect(settings.chainMeaning(of: own, scope: own.forApp).duplicates.map(\.id) == [ownToo.id])
    #expect(settings.chainMeaning(of: general, scope: general.forApp).duplicates.isEmpty, "a general and an app's mapping with one chain are no duplicates")
    #expect(settings.chainMeaning(of: other, scope: other.forApp).duplicates.isEmpty)
    #expect(settings.status(of: general) == .ok)
    #expect(settings.status(of: own) == .duplicate)

    #expect(settings.chainMeaning(of: general, scope: wow).conflicts.map(\.id) == [own.id, ownToo.id])
    #expect(settings.chainMeaning(of: own, scope: nil).conflicts.map(\.id) == [general.id])
}

@Test func tapOnlyLooksAtTheGeneralMappingsAndTheRowsOwnAppNotAtTheAppInFront() {
    let zrChainForWow = forApp(wow, mapping([.button("ZR")], .button("A"), key("F5")))
    let generalZR = mapping([], .button("ZR"), key("F12"))
    let wowZR = forApp(wow, mapping([], .button("ZR"), key("F11")))
    let claudeZR = forApp(claude, mapping([], .button("ZR"), key("F10")))
    let settings = world([zrChainForWow, generalZR, wowZR, claudeZR], front: claude).known(joyConR)!.settings!
    #expect(!settings.tapOnly(generalZR), "a general row doesn't see an app's modifier")
    #expect(settings.tapOnly(wowZR))
    #expect(!settings.tapOnly(claudeZR))
    #expect(settings.chainsUsingAsModifier(.button("ZR"), seenBy: wowZR).map(\.id) == [zrChainForWow.id])
    #expect(settings.tapOnly(generalZR, shownFor: wow), "a general row in World of Warcraft's view sees its modifier")
    #expect(!settings.tapOnly(generalZR, shownFor: claude))
}

@Test func theLayersOfAScopeHoldOnlyItsMappings() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(wow, mapping([.button("ZR")], .button("A"), key("Space")))
    let settings = world([general, own]).known(joyConR)!.settings!
    #expect(settings.layers.flatMap(\.rows).map(\.id) == [general.id])
    #expect(settings.layers(forApp: wow).flatMap(\.rows).map(\.id) == [own.id])
    #expect(settings.layers(forApp: claude).isEmpty)
}

// MARK: the app in front

@Test func anotherAppInFrontEndsWhatStopsApplyingAndStartsNothing() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(wow, mapping([], .button("A"), key("Space")))
    // A held in World of Warcraft holds Space; Claude comes to the front: Space is released, Return isn't pressed.
    let (state, outputs) = run(world([general, own], front: wow), [(press("A"), t0), (.frontAppChanged(claude), t0 + 1)])
    #expect(outputs == [.actionStarted(own), .actionEnded(own)])
    #expect(state.running.isEmpty)
    // Pressed again, the general one fires.
    let (_, again) = run(state, [(release("A"), t0 + 2), (press("A"), t0 + 3)])
    #expect(again == [.actionStarted(general)])
}

@Test func aGeneralActionEndsWhenTheAppInFrontReplacesIt() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(wow, mapping([], .button("A"), key("Space")))
    let (_, outputs) = run(world([general, own], front: claude), [(press("A"), t0), (.frontAppChanged(wow), t0 + 1)])
    #expect(outputs == [.actionStarted(general), .actionEnded(general)])
}

@Test func aTapThatBeganBeforeTheChangeDoesntCountAndAHeldModifierStaysHeld() {
    let (state, outputs) = run(world([zrA, zrAlone]), [(press("ZR"), t0), (.frontAppChanged(wow), t0 + 0.05),
                                                       (release("ZR"), t0 + 0.1)])
    #expect(outputs.isEmpty, "the tap was interrupted by the change")
    #expect(state.running.isEmpty)
    let (held, _) = run(world([zrA, zrAlone]), [(press("ZR"), t0), (.frontAppChanged(wow), t0 + 0.05)])
    #expect(held.heldModifiers(of: joyConR) == [.button("ZR")])
    let (_, chained) = run(held, [(press("A"), t0 + 0.1)])
    #expect(chained == [.actionStarted(zrA)])
}

// MARK: apps

@Test func anAppIsAddedOnceAndKeptWithoutMappings() {
    let (state, _) = run(AppState(), [(.addKnownApp(bundleID: wow, name: "World of Warcraft"), t0),
                                      (.addKnownApp(bundleID: wow, name: "Other Name"), t0)])
    #expect(state.apps == [KnownApp(bundleID: wow, name: "World of Warcraft")])
}

@Test func removingAnAppRemovesItsMappingsOnEveryDeviceTypeAndKeepsTheGeneralOnes() {
    let left = DeviceType(name: "Joy-Con (L)")
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(wow, mapping([], .button("A"), key("Space")))
    let ownLeft = forApp(wow, mapping([], .button("Up"), key("F1")))
    let other = forApp(claude, mapping([], .button("B"), key("F2")))
    var start = world([general, own, other], front: wow)
    start.devices.append(KnownDeviceType(settings: DeviceSettings(deviceType: left, deadZonePercent: 15, mappings: [ownLeft])))
    let (state, outputs) = run(start, [(press("A"), t0), (.removeKnownApp(wow), t0 + 1)])
    #expect(state.apps == [KnownApp(bundleID: claude, name: "Claude")])
    #expect(state.known(joyConR)!.mappings.map(\.id) == [general.id, other.id])
    #expect(state.known(left)!.mappings.isEmpty)
    #expect(state.known(left)!.configured, "the device type stays set up")
    #expect(outputs == [.actionStarted(own), .actionEnded(own)])
}

@Test func anAppIsNotRemovedWhileARecordingRuns() {
    let own = forApp(wow, mapping([], .button("A"), key("Space")))
    let (recording, _) = reduce(world([own]), .startInputRecording(own.id), now: t0)
    let (state, _) = reduce(recording, .removeKnownApp(wow), now: t0)
    #expect(state.apps == apps)
}

@Test func plusAndAddMappingCreateARowForTheShownApp() {
    let (state, _) = run(world([]), [(.addMapping(joyConR, id: UUID(), forApp: wow), t0)])
    #expect(state.known(joyConR)!.mappings.map(\.forApp) == [wow])
    let id = UUID()
    let (plussed, _) = reduce(world([]), .plusPressed(joyConR, id: id, forApp: claude), now: t0)
    #expect(plussed.mapping(id)?.forApp == claude)
    let (unknown, _) = reduce(world([]), .addMapping(joyConR, id: UUID(), forApp: "com.example.unknown"), now: t0)
    #expect(unknown.known(joyConR)!.mappings.isEmpty, "no mapping for an app that isn't known")
}

@Test func theAddableAppsAreTheRunningOnesByNameWithoutTelekinAndTheKnownOnes() {
    let running = [RunningApp(bundleID: "com.apple.Safari", name: "Safari"), RunningApp(bundleID: wow, name: "World of Warcraft"),
                   RunningApp(bundleID: "de.kbct.telekin", name: "Telekin"), RunningApp(bundleID: "md.obsidian", name: "Obsidian"),
                   RunningApp(bundleID: "com.apple.finder", name: "Finder"), RunningApp(bundleID: "md.obsidian", name: "Obsidian")]
    var state = world([])
    state.ownBundleID = "de.kbct.telekin"
    #expect(state.addableApps(from: running).map(\.name) == ["Finder", "Obsidian", "Safari"])
}

@Test func telekinItselfIsNeverAddedAsAnApp() {
    let start = AppState(settings: [], ownBundleID: "de.kbct.telekin")
    let (state, _) = run(start, [(.addKnownApp(bundleID: "de.kbct.telekin", name: "Telekin"), t0)])
    #expect(state.apps.isEmpty)
}

// MARK: moving and copying

@Test func aGeneralMappingMovedToAnAppFiresOnlyThereKeepingEverythingElse() {
    // The spec's example: "A -> F12" moved to Claude fires only in Claude from then on.
    let row = mapping([.button("ZR")], .button("A"), key("F12"), enabled: false)
    let (state, outputs) = run(world([row]), [(.moveMapping(row.id, to: claude, replace: false), t0)])
    #expect(state.mapping(row.id) == forApp(claude, row))
    #expect(outputs.isEmpty)
    let (back, _) = run(state, [(.moveMapping(row.id, to: nil, replace: false), t0)])
    #expect(back.mapping(row.id) == row)
    let (other, _) = run(state, [(.moveMapping(row.id, to: wow, replace: false), t0)])
    #expect(other.mapping(row.id)?.forApp == wow)
}

@Test func aRunningActionEndsWhenItsMappingIsMovedAway() {
    let row = mapping([], .button("A"), key("F12"))
    let (state, outputs) = run(world([row], front: wow), [(press("A"), t0), (.moveMapping(row.id, to: claude, replace: false), t0)])
    #expect(outputs == [.actionStarted(row), .actionEnded(row)])
    #expect(state.running.isEmpty)
}

@Test func aMoveOrCopyIsRefusedToWhereItIsToAnUnknownAppAndWhileRecording() {
    let row = forApp(wow, mapping([], .button("A"), key("F12")))
    let start = world([row])
    #expect(reduce(start, .moveMapping(row.id, to: wow, replace: false), now: t0).0 == start)
    #expect(reduce(start, .copyMapping(row.id, to: wow, replace: false, newID: UUID()), now: t0).0 == start)
    #expect(reduce(start, .moveMapping(row.id, to: "com.example.unknown", replace: false), now: t0).0 == start)
    let (recording, _) = reduce(start, .startInputRecording(row.id), now: t0)
    #expect(reduce(recording, .moveMapping(row.id, to: nil, replace: false), now: t0).0 == recording)
    #expect(reduce(recording, .copyMapping(row.id, to: nil, replace: false, newID: UUID()), now: t0).0 == recording)
}

@Test func aCopyIsANewMappingOfTheSameTypeTheOriginalStaysAndIsReplacedInTheApp() {
    let general = mapping([.button("ZR")], .button("A"), key("Return"))
    let id = UUID()
    let (state, outputs) = run(world([general], front: wow), [(.copyMapping(general.id, to: wow, replace: false, newID: id), t0)])
    #expect(state.known(joyConR)!.mappings == [general, Mapping(id: id, enabled: true, modifiers: [.button("ZR")],
                                                                     input: .button("A"), action: key("Return"), forApp: wow)])
    #expect(outputs == [.followRow(id, focusAction: false)])
    #expect(applying(state) == [id], "the general one is replaced in the app")
    #expect(state.known(joyConR)!.settings!.chainMeaning(of: general, scope: wow).isReplaced)
}

@Test func aModifierOnlyTheLeftAppUsesStaysHeldThroughAChangeAwayAndBack() {
    // ZL is a modifier only in World of Warcraft ("ZL+A"); Claude has no mapping that uses it.
    let zlA = forApp(wow, mapping([.button("ZL")], .button("A"), key("F5")))
    let (state, outputs) = run(world([zlA], front: wow), [(press("ZL"), t0), (.frontAppChanged(claude), t0 + 1),
                                                          (.frontAppChanged(wow), t0 + 2), (press("A"), t0 + 3)])
    #expect(outputs == [.actionStarted(zlA)])
    #expect(state.running == [zlA.id])
}

@Test func aRunningFreeStickActionEndsWhenTheAppComingToTheFrontReplacesIt() {
    let mouse = mapping([], .freeStick, Action(effect: .mouseMove, keys: nil))
    let ownScroll = forApp(wow, mapping([], .freeStick, Action(effect: .scroll, keys: nil)))
    let (state, outputs) = run(world([mouse, ownScroll], front: claude), [(.inputPressed(joyConR, .freeStick), t0),
                                                                    (.frontAppChanged(wow), t0 + 1)])
    #expect(outputs == [.actionStarted(mouse), .actionEnded(mouse)])
    #expect(state.running.isEmpty)
}

@Test func keepBothLeavesTwoActiveMappingsThatBothShowTheDuplicateStatus() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(wow, mapping([], .button("A"), key("Space")))
    let (kept, _) = run(world([general, own]), [(.moveMapping(general.id, to: wow, replace: false), t0)])
    let settings = kept.known(joyConR)!.settings!
    #expect(settings.status(of: kept.mapping(general.id)!) == .duplicate)
    #expect(settings.status(of: kept.mapping(own.id)!) == .duplicate)
}

@Test func replaceRemovesTheTargetsMappingsWithTheSameChainKeepBothLeavesDuplicates() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(wow, mapping([], .button("A"), key("Space"), enabled: false))
    let elsewhere = forApp(claude, mapping([], .button("A"), key("Tab")))
    let start = world([general, own, elsewhere])

    let (replaced, _) = run(start, [(.moveMapping(general.id, to: wow, replace: true), t0)])
    #expect(replaced.known(joyConR)!.mappings.map(\.id) == [general.id, elsewhere.id])

    let (kept, _) = run(start, [(.moveMapping(general.id, to: wow, replace: false), t0)])
    #expect(kept.known(joyConR)!.mappings.count == 3)
    #expect(kept.known(joyConR)!.settings!.status(of: kept.mapping(general.id)!) == .ok, "the other one is off")

    let id = UUID()
    let (copied, _) = run(start, [(.copyMapping(own.id, to: nil, replace: true, newID: id), t0)])
    #expect(copied.known(joyConR)!.mappings.map(\.id) == [own.id, elsewhere.id, id])
}

@Test func aDropCopiesOntoAnAppAndMovesOntoAllAppsUnlessOptionOrCommandSaysOtherwise() {
    #expect(dropCopies(to: wow, option: false, command: false))
    #expect(!dropCopies(to: nil, option: false, command: false))
    #expect(!dropCopies(to: wow, option: false, command: true))
    #expect(dropCopies(to: nil, option: true, command: false))
}
