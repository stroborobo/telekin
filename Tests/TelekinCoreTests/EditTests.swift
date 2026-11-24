import Foundation
import Testing
@testable import TelekinCore

@Test func addingAMappingConfiguresTheDeviceTypeWithAnEmptyEnabledRow() {
    let (detected, _) = reduce(AppState(), .deviceConnected(joyConR), now: t0)
    let id = UUID()
    let (state, _) = reduce(detected, .addMapping(joyConR, id: id), now: t0)
    #expect(state.devices.first?.configured == true)
    #expect(state.devices.first?.mappings == [Mapping(id: id, enabled: true, modifiers: [], input: nil, action: nil)])
}

@Test func disablingARunningMappingEndsIt() {
    let a = mapping([], .button("A"), key("F12"))
    let (_, outputs) = run(connected([a]), [(press("A"), t0), (.setMappingEnabled(a.id, false), t0 + 1)])
    #expect(outputs == [.actionStarted(a), .actionEnded(a)])
}

@Test func removingARunningMappingEndsIt() {
    let a = mapping([], .button("A"), key("F12"))
    let (state, outputs) = run(connected([a]), [(press("A"), t0), (.removeMapping(a.id), t0 + 1)])
    #expect(outputs == [.actionStarted(a), .actionEnded(a)])
    #expect(state.devices.first?.mappings == [])
}

@Test func aModifierThatStopsBeingOneNoLongerWaitsForATap() {
    // Without "ZR + A", ZR is a plain trigger again and holds its own key.
    let (state, _) = run(connected([zrA, zrAlone]), [(.removeMapping(zrA.id), t0)])
    let (_, outputs) = run(state, [(press("ZR"), t0), (release("ZR"), t0 + 1)])
    #expect(outputs == [.actionStarted(zrAlone), .actionEnded(zrAlone)])
}

@Test func settingTheChainReplacesItAndEndsTheRunningAction() {
    let a = mapping([], .button("A"), key("F12"))
    let (state, outputs) = run(connected([a]), [
        (press("A"), t0), (.setChain(a.id, modifiers: [.button("ZR")], input: .button("B")), t0 + 1),
    ])
    // The row moved into another layer, so the list follows it (without the focus on "Choose Action").
    #expect(outputs == [.actionStarted(a), .actionEnded(a), .followRow(a.id, focusAction: false)])
    #expect(state.mapping(a.id)?.chain == [.button("ZR"), .button("B")])
}

@Test func assigningAnActionEndsTheRunningAction() {
    let a = mapping([], .button("A"), key("F12"))
    let (state, outputs) = run(connected([a]), [(press("A"), t0), (.assignAction(a.id, key("Return", 36)), t0 + 1)])
    #expect(outputs == [.actionStarted(a), .actionEnded(a)])
    #expect(state.mapping(a.id)?.action == key("Return", 36))
}

@Test func aChangedMappingFiresOnTheNextPress() {
    let a = mapping([], .button("A"), key("F12"))
    let (state, _) = run(connected([a]), [(.setChain(a.id, modifiers: [], input: .button("B")), t0)])
    let (_, outputs) = run(state, [(press("A"), t0 + 1), (press("B"), t0 + 2)])
    #expect(outputs.count == 1)
    #expect(outputs.first == .actionStarted(state.mapping(a.id)!))
}

@Test func theDeadZoneIsSetWithinZeroToTheCap() {
    let (state, _) = run(connected([]), [(.setDeadZone(joyConR, 30), t0)])
    #expect(state.devices[0].settings?.deadZonePercent == 30)
    let (outOfRange, _) = run(state, [(.setDeadZone(joyConR, 91), t0), (.setDeadZone(joyConR, 100), t0),
                                      (.setDeadZone(joyConR, -1), t0)])
    #expect(outOfRange.devices[0].settings?.deadZonePercent == 30)
    let (edges, _) = run(state, [(.setDeadZone(joyConR, 90), t0)])
    #expect(edges.devices[0].settings?.deadZonePercent == 90)
    let (zero, _) = run(state, [(.setDeadZone(joyConR, 0), t0)])
    #expect(zero.devices[0].settings?.deadZonePercent == 0)
}

@Test func theDeadZoneOfAnUnconfiguredTypeCantBeSet() {
    let (detected, _) = reduce(AppState(), .deviceConnected(joyConR), now: t0)
    let (state, _) = reduce(detected, .setDeadZone(joyConR, 30), now: t0)
    #expect(state == detected)
    #expect(state.devices[0].settings == nil)
    #expect(state.devices[0].shownSettings.deadZonePercent == 15)
}

@Test func removingAConnectedDeviceTypeDeletesItsRowsAndKeepsItDetected() {
    let a = mapping([], .button("A"), key("F12"))
    let (state, outputs) = run(connected([a]), [(press("A"), t0), (.removeDeviceType(joyConR), t0 + 1)])
    #expect(outputs == [.actionStarted(a), .actionEnded(a)])
    #expect(state.devices.first?.mappings == [])
    #expect(state.devices.first?.detected == true)
}

@Test func removingADisconnectedDeviceTypeForgetsIt() {
    var state = connected([mapping([], .button("A"), key("F12"))])
    state.devices[0].runtime.connectedCount = 0
    let (next, _) = reduce(state, .removeDeviceType(joyConR), now: t0)
    #expect(next.devices.isEmpty)
}

@Test func openAtLoginIsRecorded() {
    let (state, _) = reduce(AppState(), .openAtLoginReported(true), now: t0)
    #expect(state.openAtLogin)
}

@Test func theFreeStickCantBeSetAsAModifier() {
    // `setChain` takes `Modifier`s, which have no case for it: it can't be written down.
    #expect(Input.freeStick.asModifier == nil)
    #expect(Input.free(.left).asModifier == nil)
    #expect(Input.stick(.up).asModifier == .stick(.up))
}

@Test func aStickDirectionCanNotBeSetAsAModifier() {
    let a = mapping([], .button("A"), key("F12"))
    let (state, _) = run(connected([a]), [(.setChain(a.id, modifiers: [.stick(.up)], input: .button("A")), t0)])
    #expect(state.mapping(a.id) == a, "SetChain requires no stick input among the modifiers")
}

@Test func aNewDeviceTypeStartsInPreciseStickMode() {
    let (state, _) = reduce(AppState(), .deviceConnected(joyConR), now: t0)
    #expect(state.devices[0].shownSettings.stickMode == .precise)
}

@Test func theStickModeCanBeSetOnConfiguredTypesOnly() {
    let (detected, _) = reduce(AppState(), .deviceConnected(joyConR), now: t0)
    let (unchanged, _) = reduce(detected, .setStickMode(joyConR, .simple), now: t0)
    #expect(unchanged == detected)
    #expect(unchanged.devices[0].shownSettings.stickMode == .precise)

    let (state, _) = run(connected([]), [(.setStickMode(joyConR, .simple), t0)])
    #expect(state.devices[0].settings?.stickMode == .simple)
}

@Test func aSetStickModeKeepsTheMappings() {
    let (state, _) = run(connected([zrA]), [(.setStickMode(joyConR, .simple), t0)])
    #expect(state.devices[0].mappings == [zrA])
}
