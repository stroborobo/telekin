import Foundation
import Testing
@testable import TelekinCore

let joyConR = DeviceType(name: "Joy-Con (R)")
let t0 = Date(timeIntervalSince1970: 1_000)

func key(_ label: String, _ code: Int = 111) -> Action {
    // The key code is no longer part of a combination; the parameter stays for the existing call sites.
    Action(effect: .keyCombo, keys: KeyCombo(modifiers: [], key: label))
}

func mapping(_ modifiers: Set<Modifier> = [], _ input: Input?, _ action: Action?, enabled: Bool = true) -> Mapping {
    Mapping(id: UUID(), enabled: enabled, modifiers: modifiers, input: input, action: action)
}

/// One connected, configured right Joy-Con with the given rows.
func connected(_ mappings: [Mapping]) -> AppState {
    var known = KnownDeviceType(settings: DeviceSettings(deviceType: joyConR, deadZonePercent: 15, mappings: mappings))
    known.runtime.connectedCount = 1
    return AppState(devices: [known])
}

/// The spec's invariants, checked after every step.
func expectInvariants(_ state: AppState) {
    for known in state.devices {
        #expect(known.runtime.connectedCount >= 0)
        #expect(known.configured || known.runtime.connectedCount > 0, "known means listed")
        for row in known.mappings {
            #expect(row.modifierInputs.allSatisfy { $0.kind == .trigger }, "free stick never a modifier")
        }
    }
    for id in state.running {
        #expect(state.devices.contains { state.applyingMappings(of: $0.deviceType).contains { $0.id == id } },
                "running actions apply")
    }
    let appIDs = state.apps.map(\.bundleID)
    #expect(Set(appIDs).count == appIDs.count, "known apps are distinct")
}

/// Runs the events in order and collects every output.
func run(_ state: AppState, _ steps: [(Event, Date)]) -> (AppState, [Output]) {
    steps.reduce((state, [Output]())) { acc, step in
        let (next, outputs) = reduce(acc.0, step.0, now: step.1)
        expectInvariants(next)
        return (next, acc.1 + outputs)
    }
}

/// The input the settings file calls `name`, as a button or a stick's press.
func inputNamed(_ name: String) -> Input {
    try! JSONDecoder().decode(Input.self, from: Data(#"{"name":"\#(name)","stick":"none"}"#.utf8))
}

func press(_ name: String) -> Event { .inputPressed(joyConR, .button(name)) }
func release(_ name: String) -> Event { .inputReleased(joyConR, .button(name)) }

// The spec's example: ZR is a modifier in "ZR + A -> F5" and has its own row "ZR -> F12".
let zrA = mapping([.button("ZR")], .button("A"), key("F5", 96))
let zrAlone = mapping([], .button("ZR"), key("F12"))

@Test func holdingTheModifierAndPressingTheInputHoldsTheKey() {
    let (_, outputs) = run(connected([zrA, zrAlone]), [
        (press("ZR"), t0), (press("A"), t0 + 0.5), (release("A"), t0 + 0.8), (release("ZR"), t0 + 1),
    ])
    #expect(outputs == [.actionStarted(zrA), .actionEnded(zrA)])
}

@Test func releasingTheModifierFirstEndsTheHeldKey() {
    let (_, outputs) = run(connected([zrA, zrAlone]), [
        (press("ZR"), t0), (press("A"), t0 + 0.5), (release("ZR"), t0 + 0.8),
    ])
    #expect(outputs == [.actionStarted(zrA), .actionEnded(zrA)])
}

@Test func tappingTheModifierAloneTapsItsOwnRow() {
    let (_, outputs) = run(connected([zrA, zrAlone]), [(press("ZR"), t0), (release("ZR"), t0 + 0.2)])
    #expect(outputs == [.actionTapped(zrAlone)])
}

@Test func holdingTheModifierAloneSendsNothing() {
    let (_, outputs) = run(connected([zrA, zrAlone]), [(press("ZR"), t0), (release("ZR"), t0 + 0.5)])
    #expect(outputs == [])
}

@Test func aTapInterruptedByAnotherPressSendsNothing() {
    let (_, outputs) = run(connected([zrA, zrAlone]), [
        (press("ZR"), t0), (press("B"), t0 + 0.05), (release("B"), t0 + 0.1), (release("ZR"), t0 + 0.15),
    ])
    #expect(outputs == [])
}

@Test func aPlainButtonHoldsItsKeyWhileHeld() {
    let a = mapping([], .button("A"), key("F12"))
    let (_, outputs) = run(connected([a]), [(press("A"), t0), (release("A"), t0 + 2)])
    #expect(outputs == [.actionStarted(a), .actionEnded(a)])
}

@Test func theModifierSetMustMatchExactly() {
    // A with ZR held must not fire the plain "A" row.
    let a = mapping([], .button("A"), key("F12"))
    let (_, outputs) = run(connected([a, zrA]), [(press("ZR"), t0), (press("A"), t0 + 0.5)])
    #expect(outputs == [.actionStarted(zrA)])
}

@Test func duplicatesFireTogether() {
    let first = mapping([], .button("A"), key("F12"))
    let second = mapping([], .button("A"), key("Return", 36))
    let (_, outputs) = run(connected([first, second]), [(press("A"), t0)])
    #expect(outputs == [.actionStarted(first), .actionStarted(second)])
}

@Test func disabledAndIncompleteRowsNeverFire() {
    let disabled = mapping([], .button("A"), key("F12"), enabled: false)
    let noKeys = mapping([], .button("A"), Action(effect: .keyCombo, keys: nil))
    let (_, outputs) = run(connected([disabled, noKeys]), [(press("A"), t0)])
    #expect(outputs == [])
}

@Test func aPressOfAnAlreadyHeldInputIsIgnored() {
    let a = mapping([], .button("A"), key("F12"))
    let (_, outputs) = run(connected([a]), [(press("A"), t0), (press("A"), t0 + 0.1)])
    #expect(outputs == [.actionStarted(a)])
}

@Test func theFreeStickStartsAContinuousAction() {
    let scroll = mapping([], .freeStick, Action(effect: .scroll, keys: nil))
    let (state, outputs) = run(connected([scroll]), [(.inputPressed(joyConR, .freeStick), t0)])
    #expect(outputs == [.actionStarted(scroll)])
    #expect(state.running == [scroll.id])
}

@Test func disconnectingTheLastDeviceEndsEverythingAndForgetsHeldInputs() {
    let a = mapping([], .button("A"), key("F12"))
    let (state, outputs) = run(connected([a]), [(press("A"), t0), (.deviceDisconnected(joyConR), t0 + 1)])
    #expect(outputs == [.actionStarted(a), .actionEnded(a)])
    #expect(state.running.isEmpty)
    #expect(state.devices.first?.runtime.held.isEmpty == true)
    #expect(state.devices.first?.connected == false)
}

@Test func aDisconnectReleasesNothingSoAFreshModifierFiresNoTap() {
    // ZR is a modifier ("ZR + A") and has its own tap row; pressed 0.1 s before the disconnect it is not tapped.
    let (state, outputs) = run(connected([zrA, zrAlone]), [(press("ZR"), t0), (.deviceDisconnected(joyConR), t0 + 0.1)])
    #expect(outputs == [])
    #expect(state.devices.first?.runtime.held.isEmpty == true)
    #expect(state.devices.first?.runtime.taps.isEmpty == true)
}

@Test func aDisconnectWhileAnotherDeviceOfTheTypeStaysDropsNothingAndReleasesNothing() {
    let a = mapping([], .button("A"), key("F12"))
    let (state, outputs) = run(connected([a]), [
        (.deviceConnected(joyConR), t0), (press("A"), t0), (.deviceDisconnected(joyConR), t0 + 1),
    ])
    #expect(outputs == [.actionStarted(a)])
    #expect(state.devices.first?.runtime.held == [.button("A")], "held inputs stay as they are")
    #expect(state.devices.first?.connected == true)
    let (last, lastOutputs) = run(state, [(.deviceDisconnected(joyConR), t0 + 2)])
    #expect(lastOutputs == [.actionEnded(a)])
    #expect(last.devices.first?.runtime.held.isEmpty == true)
}

@Test func anUnconfiguredDeviceIsForgottenOnDisconnect() {
    let (connectedOnce, _) = reduce(AppState(), .deviceConnected(joyConR), now: t0)
    #expect(connectedOnce.devices.map(\.detected) == [true])
    #expect(connectedOnce.devices.first?.shownSettings.deadZonePercent == 15)
    let (state, _) = reduce(connectedOnce, .deviceDisconnected(joyConR), now: t0)
    #expect(state.devices.isEmpty)
}

@Test func twoDevicesOfOneTypeCountUp() {
    let (state, _) = run(AppState(), [(.deviceConnected(joyConR), t0), (.deviceConnected(joyConR), t0),
                                      (.deviceDisconnected(joyConR), t0)])
    #expect(state.devices.first?.runtime.connectedCount == 1)
}

@Test func aDisconnectWithoutConnectChangesNothing() {
    let (state, outputs) = reduce(AppState(), .deviceDisconnected(joyConR), now: t0)
    #expect(state == AppState())
    #expect(outputs == [])
}

@Test func quittingEndsEveryRunningAction() {
    let a = mapping([], .button("A"), key("F12"))
    let (_, outputs) = run(connected([a]), [(press("A"), t0), (.quit, t0 + 1)])
    #expect(outputs == [.actionStarted(a), .actionEnded(a)])
}
