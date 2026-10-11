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
    #expect(outputs == [.actionStarted(a), .actionEnded(a)])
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
