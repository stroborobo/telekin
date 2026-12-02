import Foundation
import Testing
@testable import TelekinCore

// Mappings for one app that lie over the general ones (spec 1.3.0).

private let mail = "com.apple.mail"
private let notes = "com.apple.Notes"
private let apps = [KnownApp(bundleID: mail, name: "Mail"), KnownApp(bundleID: notes, name: "Notes")]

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
    // The spec's example: "A -> Return" is general, "A -> Space" is Mail's.
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(mail, mapping([], .button("A"), key("Space")))
    #expect(applying(world([general, own], front: mail)) == [own.id])
    #expect(applying(world([general, own], front: notes)) == [general.id])
    #expect(applying(world([general, own], front: nil)) == [general.id])
    #expect(applying(world([general, own], front: "com.apple.finder")) == [general.id])
}

@Test func anAppsStickDirectionAndTheGeneralFreeStickAreDifferentChains() {
    let mouse = mapping([], .freeStick, Action(effect: .mouseMove, keys: nil))
    let up = forApp(mail, mapping([], .stick(.up), key("W")))
    let state = world([mouse, up], front: mail)
    #expect(Set(applying(state)) == [mouse.id, up.id], "both apply, as the spec says since 1.5.0")
    #expect(!state.known(joyConR)!.settings!.chainMeaning(of: mouse, scope: mail).isReplaced)
}

@Test func theGeneralMappingsApplyInAnAppWithMappingsOfItsOwnUnlessReplaced() {
    let general = mapping([], .button("B"), key("F1"))
    let own = forApp(mail, mapping([], .button("A"), key("Space")))
    #expect(applying(world([general, own], front: mail)) == [general.id, own.id])
}

@Test func anAppsMappingThatIsOffIncompleteOrInvalidReplacesNothing() {
    let general = mapping([], .button("A"), key("Return"))
    let off = forApp(mail, mapping([], .button("A"), key("Space"), enabled: false))
    let incomplete = forApp(mail, mapping([], .button("A"), nil))
    let invalid = forApp(mail, mapping([], .button("A"), Action(effect: .mouseMove, keys: nil)))
    for row in [off, incomplete, invalid] {
        #expect(applying(world([general, row], front: mail)) == [general.id])
    }
}

@Test func aDifferentModifierSetIsAnotherChain() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(mail, mapping([.button("ZR")], .button("A"), key("Space")))
    #expect(applying(world([general, own], front: mail)) == [general.id, own.id])
}

// MARK: what a row shows

@Test func duplicatesAreTwoActiveMappingsWithOneChainInTheSameScope() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(mail, mapping([], .button("A"), key("Space")))
    let ownToo = forApp(mail, mapping([], .button("A"), key("Tab")))
    let other = forApp(notes, mapping([], .button("A"), key("F12")))
    let settings = world([general, own, ownToo, other]).known(joyConR)!.settings!
    #expect(settings.chainMeaning(of: own, scope: own.forApp).duplicates.map(\.id) == [ownToo.id])
    #expect(settings.chainMeaning(of: general, scope: general.forApp).duplicates.isEmpty, "a general and an app's mapping with one chain are no duplicates")
    #expect(settings.chainMeaning(of: other, scope: other.forApp).duplicates.isEmpty)
    #expect(settings.status(of: general) == .ok)
    #expect(settings.status(of: own) == .duplicate)

    #expect(settings.chainMeaning(of: general, scope: mail).conflicts.map(\.id) == [own.id, ownToo.id])
    #expect(settings.chainMeaning(of: own, scope: nil).conflicts.map(\.id) == [general.id])
}

@Test func tapOnlyLooksAtTheGeneralMappingsAndTheRowsOwnAppNotAtTheAppInFront() {
    let zrChainForMail = forApp(mail, mapping([.button("ZR")], .button("A"), key("F5")))
    let generalZR = mapping([], .button("ZR"), key("F12"))
    let mailZR = forApp(mail, mapping([], .button("ZR"), key("F11")))
    let notesZR = forApp(notes, mapping([], .button("ZR"), key("F10")))
    let settings = world([zrChainForMail, generalZR, mailZR, notesZR], front: notes).known(joyConR)!.settings!
    #expect(!settings.tapOnly(generalZR), "a general row doesn't see an app's modifier")
    #expect(settings.tapOnly(mailZR))
    #expect(!settings.tapOnly(notesZR))
    #expect(settings.chainsUsingAsModifier(.button("ZR"), seenBy: mailZR).map(\.id) == [zrChainForMail.id])
    #expect(settings.tapOnly(generalZR, shownFor: mail), "a general row in Mail's view sees its modifier")
    #expect(!settings.tapOnly(generalZR, shownFor: notes))
}

@Test func theLayersOfAScopeHoldOnlyItsMappings() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(mail, mapping([.button("ZR")], .button("A"), key("Space")))
    let settings = world([general, own]).known(joyConR)!.settings!
    #expect(settings.layers.flatMap(\.rows).map(\.id) == [general.id])
    #expect(settings.layers(forApp: mail).flatMap(\.rows).map(\.id) == [own.id])
    #expect(settings.layers(forApp: notes).isEmpty)
}

// MARK: the app in front

@Test func anotherAppInFrontEndsWhatStopsApplyingAndStartsNothing() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(mail, mapping([], .button("A"), key("Space")))
    // A held in Mail holds Space; Notes comes to the front: Space is released, Return isn't pressed.
    let (state, outputs) = run(world([general, own], front: mail), [(press("A"), t0), (.frontAppChanged(notes), t0 + 1)])
    #expect(outputs == [.actionStarted(own), .actionEnded(own)])
    #expect(state.running.isEmpty)
    // Pressed again, the general one fires.
    let (_, again) = run(state, [(release("A"), t0 + 2), (press("A"), t0 + 3)])
    #expect(again == [.actionStarted(general)])
}

@Test func aGeneralActionEndsWhenTheAppInFrontReplacesIt() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(mail, mapping([], .button("A"), key("Space")))
    let (_, outputs) = run(world([general, own], front: notes), [(press("A"), t0), (.frontAppChanged(mail), t0 + 1)])
    #expect(outputs == [.actionStarted(general), .actionEnded(general)])
}

@Test func aTapThatBeganBeforeTheChangeDoesntCountAndAHeldModifierStaysHeld() {
    let (state, outputs) = run(world([zrA, zrAlone]), [(press("ZR"), t0), (.frontAppChanged(mail), t0 + 0.05),
                                                       (release("ZR"), t0 + 0.1)])
    #expect(outputs.isEmpty, "the tap was interrupted by the change")
    #expect(state.running.isEmpty)
    let (held, _) = run(world([zrA, zrAlone]), [(press("ZR"), t0), (.frontAppChanged(mail), t0 + 0.05)])
    #expect(held.heldModifiers(of: joyConR) == [.button("ZR")])
    let (_, chained) = run(held, [(press("A"), t0 + 0.1)])
    #expect(chained == [.actionStarted(zrA)])
}

// MARK: apps

@Test func anAppIsAddedOnceAndKeptWithoutMappings() {
    let (state, _) = run(AppState(), [(.addKnownApp(bundleID: mail, name: "Mail", isGame: false), t0),
                                      (.addKnownApp(bundleID: mail, name: "Other Name", isGame: false), t0)])
    #expect(state.apps == [KnownApp(bundleID: mail, name: "Mail")])
}

@Test func removingAnAppRemovesItsMappingsOnEveryDeviceTypeAndKeepsTheGeneralOnes() {
    let left = DeviceType(name: "Joy-Con (L)")
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(mail, mapping([], .button("A"), key("Space")))
    let ownLeft = forApp(mail, mapping([], .button("Up"), key("F1")))
    let other = forApp(notes, mapping([], .button("B"), key("F2")))
    var start = world([general, own, other], front: mail)
    start.devices.append(KnownDeviceType(settings: DeviceSettings(deviceType: left, deadZonePercent: 15, mappings: [ownLeft])))
    let (state, outputs) = run(start, [(press("A"), t0), (.removeKnownApp(mail), t0 + 1)])
    #expect(state.apps == [KnownApp(bundleID: notes, name: "Notes")])
    #expect(state.known(joyConR)!.mappings.map(\.id) == [general.id, other.id])
    #expect(state.known(left)!.mappings.isEmpty)
    #expect(state.known(left)!.configured, "the device type stays set up")
    #expect(outputs == [.actionStarted(own), .actionEnded(own)])
}

@Test func anAppIsNotRemovedWhileARecordingRuns() {
    let own = forApp(mail, mapping([], .button("A"), key("Space")))
    let (recording, _) = reduce(world([own]), .startInputRecording(own.id), now: t0)
    let (state, _) = reduce(recording, .removeKnownApp(mail), now: t0)
    #expect(state.apps == apps)
}

@Test func plusAndAddMappingCreateARowForTheShownApp() {
    let (state, _) = run(world([]), [(.addMapping(joyConR, id: UUID(), forApp: mail), t0)])
    #expect(state.known(joyConR)!.mappings.map(\.forApp) == [mail])
    let id = UUID()
    let (plussed, _) = reduce(world([]), .plusPressed(joyConR, id: id, forApp: notes), now: t0)
    #expect(plussed.mapping(id)?.forApp == notes)
    let (unknown, _) = reduce(world([]), .addMapping(joyConR, id: UUID(), forApp: "com.example.unknown"), now: t0)
    #expect(unknown.known(joyConR)!.mappings.isEmpty, "no mapping for an app that isn't known")
}

@Test func theAddableAppsAreTheRunningOnesByNameWithoutTelekinAndTheKnownOnes() {
    let running = [RunningApp(bundleID: "com.apple.Safari", name: "Safari"), RunningApp(bundleID: mail, name: "Mail"),
                   RunningApp(bundleID: "de.kbct.telekin", name: "Telekin"), RunningApp(bundleID: "com.apple.TextEdit", name: "TextEdit"),
                   RunningApp(bundleID: "com.apple.finder", name: "Finder"), RunningApp(bundleID: "com.apple.TextEdit", name: "TextEdit")]
    var state = world([])
    state.ownBundleID = "de.kbct.telekin"
    #expect(state.addableApps(from: running).map(\.name) == ["Finder", "Safari", "TextEdit"])
}

@Test func telekinItselfIsNeverAddedAsAnApp() {
    let start = AppState(settings: [], ownBundleID: "de.kbct.telekin")
    let (state, _) = run(start, [(.addKnownApp(bundleID: "de.kbct.telekin", name: "Telekin", isGame: false), t0)])
    #expect(state.apps.isEmpty)
}

// MARK: moving and copying

@Test func aGeneralMappingMovedToAnAppFiresOnlyThereKeepingEverythingElse() {
    // The spec's example: "A -> F12" moved to Notes fires only in Notes from then on.
    let row = mapping([.button("ZR")], .button("A"), key("F12"), enabled: false)
    let (state, outputs) = run(world([row]), [(.moveMapping(row.id, to: notes, replace: false), t0)])
    #expect(state.mapping(row.id) == forApp(notes, row))
    #expect(outputs.isEmpty)
    let (back, _) = run(state, [(.moveMapping(row.id, to: nil, replace: false), t0)])
    #expect(back.mapping(row.id) == row)
    let (other, _) = run(state, [(.moveMapping(row.id, to: mail, replace: false), t0)])
    #expect(other.mapping(row.id)?.forApp == mail)
}

@Test func aRunningActionEndsWhenItsMappingIsMovedAway() {
    let row = mapping([], .button("A"), key("F12"))
    let (state, outputs) = run(world([row], front: mail), [(press("A"), t0), (.moveMapping(row.id, to: notes, replace: false), t0)])
    #expect(outputs == [.actionStarted(row), .actionEnded(row)])
    #expect(state.running.isEmpty)
}

@Test func aMoveOrCopyIsRefusedToWhereItIsToAnUnknownAppAndWhileRecording() {
    let row = forApp(mail, mapping([], .button("A"), key("F12")))
    let start = world([row])
    #expect(reduce(start, .moveMapping(row.id, to: mail, replace: false), now: t0).0 == start)
    #expect(reduce(start, .copyMapping(row.id, to: mail, replace: false, newID: UUID()), now: t0).0 == start)
    #expect(reduce(start, .moveMapping(row.id, to: "com.example.unknown", replace: false), now: t0).0 == start)
    let (recording, _) = reduce(start, .startInputRecording(row.id), now: t0)
    #expect(reduce(recording, .moveMapping(row.id, to: nil, replace: false), now: t0).0 == recording)
    #expect(reduce(recording, .copyMapping(row.id, to: nil, replace: false, newID: UUID()), now: t0).0 == recording)
}

@Test func aCopyIsANewMappingOfTheSameTypeTheOriginalStaysAndIsReplacedInTheApp() {
    let general = mapping([.button("ZR")], .button("A"), key("Return"))
    let id = UUID()
    let (state, outputs) = run(world([general], front: mail), [(.copyMapping(general.id, to: mail, replace: false, newID: id), t0)])
    #expect(state.known(joyConR)!.mappings == [general, Mapping(id: id, enabled: true, modifiers: [.button("ZR")],
                                                                     input: .button("A"), action: key("Return"), forApp: mail)])
    #expect(outputs == [.followRow(id, focusAction: false)])
    #expect(applying(state) == [id], "the general one is replaced in the app")
    #expect(state.known(joyConR)!.settings!.chainMeaning(of: general, scope: mail).isReplaced)
}

@Test func aModifierOnlyTheLeftAppUsesStaysHeldThroughAChangeAwayAndBack() {
    // ZL is a modifier only in Mail ("ZL+A"); Notes has no mapping that uses it.
    let zlA = forApp(mail, mapping([.button("ZL")], .button("A"), key("F5")))
    let (state, outputs) = run(world([zlA], front: mail), [(press("ZL"), t0), (.frontAppChanged(notes), t0 + 1),
                                                          (.frontAppChanged(mail), t0 + 2), (press("A"), t0 + 3)])
    #expect(outputs == [.actionStarted(zlA)])
    #expect(state.running == [zlA.id])
}

@Test func aRunningFreeStickActionEndsWhenTheAppComingToTheFrontReplacesIt() {
    let mouse = mapping([], .freeStick, Action(effect: .mouseMove, keys: nil))
    let ownScroll = forApp(mail, mapping([], .freeStick, Action(effect: .scroll, keys: nil)))
    let (state, outputs) = run(world([mouse, ownScroll], front: notes), [(.inputPressed(joyConR, .freeStick), t0),
                                                                    (.frontAppChanged(mail), t0 + 1)])
    #expect(outputs == [.actionStarted(mouse), .actionEnded(mouse)])
    #expect(state.running.isEmpty)
}

@Test func keepBothLeavesTwoActiveMappingsThatBothShowTheDuplicateStatus() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(mail, mapping([], .button("A"), key("Space")))
    let (kept, _) = run(world([general, own]), [(.moveMapping(general.id, to: mail, replace: false), t0)])
    let settings = kept.known(joyConR)!.settings!
    #expect(settings.status(of: kept.mapping(general.id)!) == .duplicate)
    #expect(settings.status(of: kept.mapping(own.id)!) == .duplicate)
}

@Test func replaceRemovesTheTargetsMappingsWithTheSameChainKeepBothLeavesDuplicates() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(mail, mapping([], .button("A"), key("Space"), enabled: false))
    let elsewhere = forApp(notes, mapping([], .button("A"), key("Tab")))
    let start = world([general, own, elsewhere])

    let (replaced, _) = run(start, [(.moveMapping(general.id, to: mail, replace: true), t0)])
    #expect(replaced.known(joyConR)!.mappings.map(\.id) == [general.id, elsewhere.id])

    let (kept, _) = run(start, [(.moveMapping(general.id, to: mail, replace: false), t0)])
    #expect(kept.known(joyConR)!.mappings.count == 3)
    #expect(kept.known(joyConR)!.settings!.status(of: kept.mapping(general.id)!) == .ok, "the other one is off")

    let id = UUID()
    let (copied, _) = run(start, [(.copyMapping(own.id, to: nil, replace: true, newID: id), t0)])
    #expect(copied.known(joyConR)!.mappings.map(\.id) == [own.id, elsewhere.id, id])
}

@Test func aDropCopiesOntoAnAppAndMovesOntoAllAppsUnlessOptionOrCommandSaysOtherwise() {
    #expect(dropCopies(to: mail, option: false, command: false))
    #expect(!dropCopies(to: nil, option: false, command: false))
    #expect(!dropCopies(to: mail, option: false, command: true))
    #expect(dropCopies(to: nil, option: true, command: false))
}

@Test func anAppsIgnoreReplacesTheGeneralMappingWithItsChain() {
    let general = mapping([], .button("A"), key("Return", 36))
    var ignored = mapping([], .button("A"), Action(effect: .ignore, keys: nil))
    ignored.forApp = "com.example.teams"
    let settings = DeviceSettings(deviceType: joyConR, deadZonePercent: 15, mappings: [general, ignored])
    #expect(settings.applying(frontApp: "com.example.teams").map(\.id) == [ignored.id])
    #expect(settings.applying(frontApp: nil).map(\.id) == [general.id])
}

// MARK: include_general (spec 1.6.0), per device type since 1.9.0

private func without(_ app: String, in state: AppState) -> AppState {
    var state = state
    state.apps = state.apps.map { $0.bundleID == app ? KnownApp(bundleID: $0.bundleID, name: $0.name, includeGeneralDefault: false) : $0 }
    return state
}

@Test func anAppThatLeavesOutTheGeneralOnesAppliesOnlyItsOwn() {
    let general = mapping([], .button("A"), key("Return"))
    let other = mapping([], .button("B"), key("Space"))
    let own = forApp(mail, mapping([], .button("X"), key("F5")))
    let state = without(mail, in: world([general, other, own], front: mail))
    #expect(applying(state) == [own.id])
    // In another app, and with none in front, the general ones still apply.
    var notesFront = state; notesFront.frontAppID = notes
    #expect(applying(notesFront) == [general.id, other.id])
    var noneFront = state; noneFront.frontAppID = nil
    #expect(applying(noneFront) == [general.id, other.id])
}

@Test func aNewAppIncludesTheGeneralOnesAndANewGameDoesNot() {
    let (state, _) = run(AppState(), [(.addKnownApp(bundleID: mail, name: "Mail", isGame: false), t0),
                                      (.addKnownApp(bundleID: notes, name: "Notes", isGame: true), t0)])
    #expect(state.includesGeneral(mail, on: joyConR))
    #expect(!state.includesGeneral(notes, on: joyConR))
}

@Test func theSwitchChangesOnlyItsApp() {
    let (state, _) = run(world([]), [(.setIncludeGeneral(joyConR, bundleID: mail, include: false), t0)])
    #expect(!state.includesGeneral(mail, on: joyConR))
    #expect(state.includesGeneral(notes, on: joyConR))
    let (back, _) = run(state, [(.setIncludeGeneral(joyConR, bundleID: mail, include: true), t0)])
    #expect(back.includesGeneral(mail, on: joyConR))
}

@Test func theSwitchDoesNothingWhileRecording() {
    var state = world([mapping([], nil, nil)])
    state.recording = InputRecording(id: RecordingID(number: 1), mappingID: state.devices[0].mappings[0].id, deviceType: joyConR, startedAt: t0, startedFromAdd: false)
    let (after, _) = run(state, [(.setIncludeGeneral(joyConR, bundleID: mail, include: false), t0)])
    #expect(after.includesGeneral(mail, on: joyConR))
}

@Test func aRunningGeneralActionEndsWhenTheSwitchTurnsOff() {
    let general = mapping([], .button("A"), key("Return"))
    let (_, outputs) = run(world([general], front: mail), [(press("A"), t0), (.setIncludeGeneral(joyConR, bundleID: mail, include: false), t0 + 1)])
    #expect(outputs == [.actionStarted(general), .actionEnded(general)])
}

@Test func aGeneralModifierDoesNotHoldInAnAppThatLeavesItOut() {
    // General "ZR + A" and "ZR alone": in Mail without general, ZR is no modifier, and A fires nothing.
    let zrA = mapping([.button("ZR")], .button("A"), key("F5"))
    let state = without(mail, in: world([zrA], front: mail))
    #expect(state.modifierInputs(of: joyConR).isEmpty)
    let (_, outputs) = run(state, [(press("ZR"), t0), (press("A"), t0 + 0.1), (release("A"), t0 + 0.2), (release("ZR"), t0 + 0.3)])
    #expect(outputs.isEmpty)
}

@Test func aGeneralExtraModifierDoesNotCountInAnAppThatLeavesItOut() {
    let a = mapping([], .button("A"), key("Return"))
    var state = world([a], front: mail)
    state.devices[0].settings?.extraModifiers = [ExtraModifier(.button("ZR"))]
    #expect(state.modifierInputs(of: joyConR) == [.button("ZR")])
    #expect(without(mail, in: state).modifierInputs(of: joyConR).isEmpty)
}

@Test func tapOnlyIgnoresGeneralModifiersWhereTheAppLeavesThemOut() {
    let zrA = mapping([.button("ZR")], .button("A"), key("F5"))
    let own = forApp(mail, mapping([], .button("ZR"), key("F6")))
    let settings = DeviceSettings(deviceType: joyConR, deadZonePercent: 15, mappings: [zrA, own])
    #expect(settings.tapOnly(own))
    #expect(!settings.tapOnly(own, generalCounts: false))
}

// MARK: shown name and order (spec 1.6.0)

@Test func aVendorPrefixIsCutFromTheShownName() {
    #expect(KnownApp(bundleID: "a", name: "Microsoft Teams").shownName() == "Teams")
    #expect(KnownApp(bundleID: "a", name: "Adobe Photoshop 2026").shownName() == "Photoshop 2026")
    #expect(KnownApp(bundleID: "a", name: "Google Chrome").shownName() == "Chrome")
}

@Test func theShownNameStaysWholeWhenNothingOrNoPrefixMatches() {
    #expect(KnownApp(bundleID: "a", name: "Microsoft ").shownName() == "Microsoft ")
    #expect(KnownApp(bundleID: "a", name: "Microsoft").shownName() == "Microsoft")
    #expect(KnownApp(bundleID: "a", name: "MicrosoftTeams").shownName() == "MicrosoftTeams")
    #expect(KnownApp(bundleID: "a", name: "microsoft Teams").shownName() == "microsoft Teams")
    #expect(KnownApp(bundleID: "a", name: "Microsoft Adobe Reader").shownName() == "Adobe Reader")
}

@Test func theStoredNameIsNotChangedByTheShownName() {
    let app = KnownApp(bundleID: "a", name: "Microsoft Teams")
    #expect(app.name == "Microsoft Teams")
}

@Test func theAppsAreListedByShownNameLikeFinderSortsNames() {
    var state = AppState()
    state.apps = [KnownApp(bundleID: "1", name: "Wow"), KnownApp(bundleID: "2", name: "Microsoft Teams"),
                  KnownApp(bundleID: "3", name: "app 10"), KnownApp(bundleID: "4", name: "App 9"),
                  KnownApp(bundleID: "5", name: "Teams")]
    // "App 9" before "app 10" (numbers by value); equal shown names keep the order they were added.
    #expect(state.appsByName.map(\.bundleID) == ["4", "3", "2", "5", "1"])
}

@Test func aShownNameIsTrimmedAfterThePrefix() {
    #expect(KnownApp(bundleID: "a", name: "Microsoft  Teams").shownName() == "Teams")
    #expect(KnownApp(bundleID: "a", name: "Microsoft  ").shownName() == "Microsoft  ")
}

// MARK: Ignore at the reducer (spec 1.6.0)

private let ignore = Action(effect: .ignore, keys: nil)

@Test func anIgnoreRowStartsAndEndsButReplacesTheGeneralRow() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(mail, mapping([], .button("A"), ignore))
    let (state, outputs) = run(world([general, own], front: mail), [(press("A"), t0), (release("A"), t0 + 0.1)])
    #expect(outputs == [.actionStarted(own), .actionEnded(own)])
    #expect(state.running.isEmpty)
    // In another app the general one fires.
    let (_, elsewhere) = run(world([general, own], front: notes), [(press("A"), t0)])
    #expect(elsewhere == [.actionStarted(general)])
}

@Test func anIgnoreRowOnTheFreeStickReplacesTheGeneralMouse() {
    let mouse = mapping([], .freeStick, Action(effect: .mouseMove, keys: nil))
    let own = forApp(mail, mapping([], .freeStick, ignore))
    let (_, outputs) = run(world([mouse, own], front: mail), [(.inputPressed(joyConR, .freeStick), t0)])
    #expect(outputs == [.actionStarted(own)])
    var state = world([mouse, own], front: mail)
    state.devices[0].runtime.connectedCount = 1
    var events = ActionEventState()
    #expect(events.perform(.actionStarted(own), env: ActionEnvironment(now: t0, cursor: { Point(x: 0, y: 0) }, doubleClickInterval: 0.5, character: { _, _ in nil })).events.isEmpty)
}

@Test func anIgnoreRowsModifiersStillCountAndMakeTheirInputTapOnly() {
    let zrA = forApp(mail, mapping([.button("ZR")], .button("A"), ignore))
    let zrAlone = forApp(mail, mapping([], .button("ZR"), key("F12")))
    let state = world([zrA, zrAlone], front: mail)
    #expect(state.modifierInputs(of: joyConR) == [.button("ZR")])
    #expect(state.devices[0].settings?.tapOnly(zrAlone) == true)
    // ZR held, A pressed: the ignore row starts, nothing else.
    let (_, outputs) = run(state, [(press("ZR"), t0), (press("A"), t0 + 0.1)])
    #expect(outputs == [.actionStarted(zrA)])
}

@Test func aGeneralExtraModifierDoesNotMakeAnInputTapOnlyWhereTheAppLeavesItOut() {
    let own = forApp(mail, mapping([], .button("ZR"), key("F6")))
    var settings = DeviceSettings(deviceType: joyConR, deadZonePercent: 15, mappings: [own])
    settings.extraModifiers = [ExtraModifier(.button("ZR"))]
    #expect(settings.tapOnly(own))
    #expect(!settings.tapOnly(own, generalCounts: false))
}

@Test func switchingTheGeneralOnesOnStartsNothingForAHeldInput() {
    let general = mapping([], .button("A"), key("Return"))
    let off = without(mail, in: world([general], front: mail))
    let (_, outputs) = run(off, [(press("A"), t0), (.setIncludeGeneral(joyConR, bundleID: mail, include: true), t0 + 1)])
    #expect(outputs.isEmpty)
}

@Test func theEffectMenuOffersIgnoreInAnAppAndUnderAllAppsOnlyOnARowThatHasIt() {
    #expect(offersIgnore(inApp: true, current: nil))
    #expect(offersIgnore(inApp: true, current: .keyCombo))
    #expect(!offersIgnore(inApp: false, current: nil))
    #expect(!offersIgnore(inApp: false, current: .keyCombo))
    #expect(offersIgnore(inApp: false, current: .ignore))
}

// MARK: the scope bar keeps its order

@Test func aSelectedAppFromTheOverflowKeepsItsSortedPlace() {
    let apps = ["A", "B", "C", "D"].map { KnownApp(bundleID: $0, name: $0) }
    // Room for two apps; C selected: A, C in the bar (sorted), B and D in the menu.
    let split = splitApps(apps, selected: "C") { shown, _ in shown.count <= 2 }
    #expect(split.shown.map(\.bundleID) == ["A", "C"])
    #expect(split.hidden.map(\.bundleID) == ["B", "D"])
}

@Test func withoutRoomProblemsEveryAppStaysInTheBar() {
    let apps = ["A", "B"].map { KnownApp(bundleID: $0, name: $0) }
    let split = splitApps(apps, selected: nil) { _, _ in true }
    #expect(split.shown.count == 2 && split.hidden.isEmpty)
}

// MARK: list drop areas (spec 1.7.0, row.drag.list_targets)

@Test func theTwoListAreasStandForTheAppAndForAllApps() {
    #expect(ListArea.app.target(inScope: mail) == mail)
    #expect(ListArea.allApps.target(inScope: mail) == nil)
}

@Test func theAllAppsAreaTakesRowsOnlyWhileTheAppIncludesTheGeneralOnes() {
    #expect(ListArea.app.takesDrops(includesGeneral: true))
    #expect(ListArea.app.takesDrops(includesGeneral: false))
    #expect(ListArea.allApps.takesDrops(includesGeneral: true))
    #expect(!ListArea.allApps.takesDrops(includesGeneral: false))
}

@Test func theDropDefaultsMatchTheScopeBar() {
    // A general row dropped on the app area copies, an app's row on the All Apps area moves.
    #expect(dropCopies(to: ListArea.app.target(inScope: mail), option: false, command: false))
    #expect(!dropCopies(to: ListArea.allApps.target(inScope: mail), option: false, command: false))
}

// MARK: one drop rule (1.7.1)

@Test func aRowCanBeDroppedOnEveryScopeButItsOwn() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(mail, mapping([], .button("B"), key("Space")))
    #expect(canDrop(general, onto: mail))
    #expect(!canDrop(general, onto: nil))
    #expect(canDrop(own, onto: nil))
    #expect(canDrop(own, onto: notes))
    #expect(!canDrop(own, onto: mail))
}

@Test func theAreasAcceptARowByTheSameRuleAndNothingForAllAppsWhileItIsLeftOut() {
    let general = mapping([], .button("A"), key("Return"))
    let own = forApp(mail, mapping([], .button("B"), key("Space")))
    #expect(ListArea.app.accepts(general, inScope: mail, includesGeneral: true))
    #expect(ListArea.app.accepts(general, inScope: mail, includesGeneral: false))
    #expect(!ListArea.app.accepts(own, inScope: mail, includesGeneral: true))
    #expect(ListArea.allApps.accepts(own, inScope: mail, includesGeneral: true))
    #expect(!ListArea.allApps.accepts(own, inScope: mail, includesGeneral: false))
    #expect(!ListArea.allApps.accepts(general, inScope: mail, includesGeneral: true))
}

@Test func aDropActsOnlyOnTheRowThisDragCarriesWhileItStillExists() {
    let one = mapping([], .button("A"), key("Return"))
    let two = mapping([], .button("B"), key("Space"))
    #expect(droppedRow(payload: one.id, dragged: one, among: [one, two]) == one)
    // The payload of another row, none, or no drag at all: nothing.
    #expect(droppedRow(payload: two.id, dragged: one, among: [one, two]) == nil)
    #expect(droppedRow(payload: nil, dragged: one, among: [one, two]) == nil)
    #expect(droppedRow(payload: one.id, dragged: nil, among: [one, two]) == nil)
    // The row is gone meanwhile.
    #expect(droppedRow(payload: one.id, dragged: one, among: [two]) == nil)
}

@Test func aDuplicateIsAnExactCopyInTheSamePlaceSwitchedOffAndTheOriginalStays() {
    let general = mapping([.button("ZR")], .button("A"), key("Return"))
    let inMail = forApp(mail, mapping([.button("ZR")], .button("A"), key("F5")))
    for original in [general, inMail] {
        let id = UUID()
        let (state, outputs) = run(world([original], front: mail), [(.duplicateMapping(original.id, newID: id), t0)])
        #expect(state.known(joyConR)!.mappings == [original, Mapping(id: id, enabled: false, modifiers: original.modifiers,
                                                                      input: original.input, action: original.action,
                                                                      forApp: original.forApp)])
        #expect(outputs == [.followRow(id, focusAction: false)])
        #expect(applying(state) == [original.id], "the copy is off: it applies nowhere and fires with nothing")
    }
}

@Test func aDuplicateOfADisabledOrIncompleteRowIsStillAnExactCopy() {
    let off = mapping([], .button("A"), key("F12"), enabled: false)
    let empty = mapping([], nil, nil)
    for original in [off, empty] {
        let id = UUID()
        let (state, _) = reduce(world([original]), .duplicateMapping(original.id, newID: id), now: t0)
        #expect(state.mapping(id) == Mapping(id: id, enabled: false, modifiers: original.modifiers, input: original.input,
                                             action: original.action, forApp: original.forApp))
    }
}

@Test func aDuplicateIsRefusedWhileRecordingForAnUnknownRowAndForAUsedID() {
    let row = mapping([], .button("A"), key("F12"))
    let start = world([row])
    #expect(reduce(start, .duplicateMapping(UUID(), newID: UUID()), now: t0).0 == start)
    #expect(reduce(start, .duplicateMapping(row.id, newID: row.id), now: t0).0 == start)
    let (recording, _) = reduce(start, .startInputRecording(row.id), now: t0)
    #expect(reduce(recording, .duplicateMapping(row.id, newID: UUID()), now: t0).0 == recording)
}

// MARK: the switch per device type (spec 1.9.0)

private let joyConL = DeviceType(name: "Joy-Con (L)")

/// Two configured, connected device types, the right one with `rows`; Mail and Notes known, `front` in front.
private func twoTypes(_ rows: [Mapping] = [], front: String? = nil) -> AppState {
    var right = KnownDeviceType(settings: DeviceSettings(deviceType: joyConR, deadZonePercent: 15, mappings: rows))
    right.runtime.connectedCount = 1
    var left = KnownDeviceType(settings: DeviceSettings(deviceType: joyConL, deadZonePercent: 15))
    left.runtime.connectedCount = 1
    var state = AppState(devices: [right, left])
    state.apps = apps
    state.frontAppID = front
    return state
}

@Test func theSwitchOfOneDeviceTypeLeavesTheOtherTypesAndTheDefaultAlone() {
    let (state, _) = run(twoTypes(), [(.setIncludeGeneral(joyConR, bundleID: mail, include: false), t0)])
    #expect(!state.includesGeneral(mail, on: joyConR))
    #expect(state.includesGeneral(mail, on: joyConL), "the other type keeps the default")
    #expect(state.apps.first { $0.bundleID == mail }?.includeGeneralDefault == true, "the app's default stays")
    #expect(state.known(joyConR)?.settings?.generalChoices == [GeneralChoice(app: mail, include: false)])
    #expect(state.known(joyConL)?.settings?.generalChoices == [])
}

@Test func theUsersChoiceWinsOverTheDefaultInBothDirections() {
    var gameLike = twoTypes()
    gameLike.apps = [KnownApp(bundleID: mail, name: "Mail", includeGeneralDefault: false)]
    #expect(!gameLike.includesGeneral(mail, on: joyConR))
    let (on, _) = run(gameLike, [(.setIncludeGeneral(joyConR, bundleID: mail, include: true), t0)])
    #expect(on.includesGeneral(mail, on: joyConR))
    #expect(!on.includesGeneral(mail, on: joyConL), "no choice there: the default off")
    let (off, _) = run(twoTypes(), [(.setIncludeGeneral(joyConL, bundleID: mail, include: false), t0)])
    #expect(!off.includesGeneral(mail, on: joyConL))
    #expect(off.includesGeneral(mail, on: joyConR))
}

@Test func aDeviceTypeWithoutAChoiceAndOneSetUpLaterUseTheAppsDefault() {
    let (state, _) = run(AppState(), [(.addKnownApp(bundleID: notes, name: "Notes", isGame: true), t0)])
    #expect(!state.includesGeneral(notes, on: joyConR), "a type nobody lists yet")
    #expect(!twoTypes().with(apps: state.apps).includesGeneral(notes, on: joyConL))
}

private extension AppState {
    func with(apps: [KnownApp]) -> AppState { var copy = self; copy.apps = apps; return copy }
}

@Test func aNewChoiceReplacesTheOldOneOfTheSameApp() {
    let (state, _) = run(twoTypes(), [(.setIncludeGeneral(joyConR, bundleID: mail, include: false), t0),
                                      (.setIncludeGeneral(joyConR, bundleID: mail, include: true), t0),
                                      (.setIncludeGeneral(joyConR, bundleID: notes, include: false), t0)])
    #expect(state.known(joyConR)?.settings?.generalChoices == [GeneralChoice(app: mail, include: true), GeneralChoice(app: notes, include: false)])
}

@Test func theSwitchOnADetectedTypeSetsItUpSoTheChoiceCanBeStored() {
    var detected = KnownDeviceType(detected: joyConL)
    detected.runtime.connectedCount = 1
    var state = AppState(devices: [detected])
    state.apps = apps
    let (after, _) = run(state, [(.setIncludeGeneral(joyConL, bundleID: mail, include: false), t0)])
    #expect(after.known(joyConL)?.configured == true)
    #expect(!after.includesGeneral(mail, on: joyConL))
}

@Test func theSwitchIsRefusedForAnUnknownAppAndAnUnlistedType() {
    let start = twoTypes()
    #expect(reduce(start, .setIncludeGeneral(joyConR, bundleID: "com.example.unknown", include: false), now: t0).0 == start)
    #expect(reduce(start, .setIncludeGeneral(DeviceType(name: "Nobody"), bundleID: mail, include: false), now: t0).0 == start)
}

@Test func aRunningGeneralActionEndsOnlyOnTheTypeWhoseSwitchTurnsOff() {
    let general = mapping([], .button("A"), key("Return"))
    let (_, outputs) = run(twoTypes([general], front: mail), [(press("A"), t0), (.setIncludeGeneral(joyConL, bundleID: mail, include: false), t0 + 1)])
    #expect(outputs == [.actionStarted(general)], "the left type's switch does not touch the right type")
    let (_, ended) = run(twoTypes([general], front: mail), [(press("A"), t0), (.setIncludeGeneral(joyConR, bundleID: mail, include: false), t0 + 1)])
    #expect(ended == [.actionStarted(general), .actionEnded(general)])
}

@Test func removingTheAppOrTheDeviceTypeRemovesItsChoices() {
    let (state, _) = run(twoTypes(), [(.setIncludeGeneral(joyConR, bundleID: mail, include: false), t0),
                                      (.setIncludeGeneral(joyConL, bundleID: mail, include: false), t0),
                                      (.setIncludeGeneral(joyConL, bundleID: notes, include: false), t0)])
    let (noMail, _) = run(state, [(.removeKnownApp(mail), t0)])
    #expect(noMail.known(joyConR)?.settings?.generalChoices == [])
    #expect(noMail.known(joyConL)?.settings?.generalChoices == [GeneralChoice(app: notes, include: false)])
    let (noType, _) = run(state, [(.removeDeviceType(joyConL), t0)])
    #expect(noType.known(joyConL)?.settings == nil)
    #expect(noType.includesGeneral(notes, on: joyConL), "back to the app's default")
}
