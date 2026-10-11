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
