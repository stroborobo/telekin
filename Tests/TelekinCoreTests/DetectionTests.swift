import Foundation
import Testing
@testable import TelekinCore

let empty = mapping([], nil, key("F12"))

func detecting(_ rows: [Mapping] = [empty]) -> AppState {
    let (state, _) = reduce(connected(rows), .startDetection(rows[0].id), now: t0)
    return state
}

func stick(_ direction: StickDirection, pressed: Bool) -> Event {
    pressed ? .inputPressed(joyConR, .stick(direction)) : .inputReleased(joyConR, .stick(direction))
}

func freeStick(pressed: Bool) -> Event {
    pressed ? .inputPressed(joyConR, .freeStick) : .inputReleased(joyConR, .freeStick)
}

@Test func startingDetectionCreatesARunningDetection() {
    let state = detecting()
    #expect(state.detection == Detection(mappingID: empty.id, deviceType: joyConR, startedAt: t0))
}

@Test func detectionNeedsAConnectedDevice() {
    var state = connected([empty])
    state.devices[0].connectedCount = 0
    let (next, _) = reduce(state, .startDetection(empty.id), now: t0)
    #expect(next.detection == nil)
}

@Test func onlyOneDetectionRunsAtATime() {
    let other = mapping([], .button("B"), key("F5", 96))
    let (state, _) = run(connected([empty, other]), [(.startDetection(empty.id), t0), (.startDetection(other.id), t0)])
    #expect(state.detection?.mappingID == empty.id)
}

@Test func startingDetectionEndsRunningActionsAndForgetsHeldInputs() {
    let a = mapping([], .button("A"), key("F12"))
    let (state, outputs) = run(connected([a, empty]), [(press("A"), t0), (.startDetection(empty.id), t0 + 1)])
    #expect(outputs == [.actionStarted(a), .actionEnded(a)])
    #expect(state.devices[0].held.isEmpty)
}

@Test func earlierInputsBecomeModifiersTheLastTheInput() {
    let (state, outputs) = run(detecting(), [
        (press("ZR"), t0 + 1), (press("A"), t0 + 2), (release("A"), t0 + 3), (release("ZR"), t0 + 4),
    ])
    #expect(outputs == [])
    #expect(state.detection == nil)
    #expect(state.mapping(empty.id)?.modifiers == [.button("ZR")])
    #expect(state.mapping(empty.id)?.input == .button("A"))
}

@Test func theChainCompletesOnlyWhenEverythingIsReleased() {
    let (state, _) = run(detecting(), [(press("ZR"), t0 + 1), (press("A"), t0 + 2), (release("A"), t0 + 3)])
    #expect(state.detection != nil)
}

@Test func aSingleButtonIsTheInputWithoutModifiers() {
    let (state, _) = run(detecting(), [(press("Y"), t0 + 1), (release("Y"), t0 + 2)])
    #expect(state.mapping(empty.id)?.chain == [.button("Y")])
    #expect(state.mapping(empty.id)?.modifiers == [])
}

@Test func aStickMovedInOneDirectionGivesThatDirection() {
    let (state, _) = run(detecting(), [
        (stick(.up, pressed: true), t0 + 1), (freeStick(pressed: true), t0 + 1),
        (stick(.up, pressed: false), t0 + 2), (freeStick(pressed: false), t0 + 2),
    ])
    #expect(state.mapping(empty.id)?.input == .stick(.up))
}

@Test func aStickMovedInSeveralDirectionsGivesTheFreeStick() {
    let (state, _) = run(detecting(), [
        (stick(.up, pressed: true), t0 + 1), (freeStick(pressed: true), t0 + 1),
        (stick(.up, pressed: false), t0 + 2), (stick(.left, pressed: true), t0 + 2),
        (stick(.left, pressed: false), t0 + 3), (freeStick(pressed: false), t0 + 3),
    ])
    #expect(state.mapping(empty.id)?.input == .freeStick)
}

@Test func aButtonHeldWhileTheStickMovesIsAModifier() {
    let (state, _) = run(detecting(), [
        (press("ZR"), t0 + 1),
        (stick(.down, pressed: true), t0 + 2), (freeStick(pressed: true), t0 + 2),
        (stick(.down, pressed: false), t0 + 3), (freeStick(pressed: false), t0 + 3),
        (release("ZR"), t0 + 4),
    ])
    #expect(state.mapping(empty.id)?.modifiers == [.button("ZR")])
    #expect(state.mapping(empty.id)?.input == .stick(.down))
}

@Test func detectionTimesOutAfterTenSeconds() {
    let (early, _) = reduce(detecting(), .tick, now: t0 + 9.9)
    #expect(early.detection != nil)
    let (state, _) = reduce(detecting(), .tick, now: t0 + 10)
    #expect(state.detection == nil)
    #expect(state.mapping(empty.id) == empty)
}

@Test func cancellingLeavesTheRowUnchanged() {
    let (state, _) = run(detecting(), [(press("ZR"), t0 + 1), (.cancelDetection(.escape), t0 + 2)])
    #expect(state.detection == nil)
    #expect(state.mapping(empty.id) == empty)
}

@Test func disconnectingCancelsDetection() {
    let (state, _) = run(detecting(), [(.deviceDisconnected(joyConR), t0 + 1)])
    #expect(state.detection == nil)
    #expect(state.mapping(empty.id) == empty)
}

@Test func noActionFiresWhileDetecting() {
    let a = mapping([], .button("A"), key("F12"))
    let (_, outputs) = run(detecting([empty, a]), [(press("A"), t0 + 1)])
    #expect(outputs == [])
}

@Test func editsWaitUntilDetectionEnds() {
    let a = mapping([], .button("A"), key("F12"))
    let (state, _) = run(detecting([empty, a]), [
        (.removeMapping(a.id), t0), (.setMappingEnabled(a.id, false), t0),
        (.setChain(a.id, modifiers: [], input: .button("B")), t0), (.assignAction(a.id, nil), t0),
    ])
    #expect(state.mapping(a.id) == a)
}

@Test func aFreeStickBeforeTheLastInputIsLeftOutAndWarned() {
    let (holding, _) = run(detecting(), [
        (stick(.up, pressed: true), t0 + 1), (freeStick(pressed: true), t0 + 1),
        (stick(.up, pressed: false), t0 + 1.5), (stick(.left, pressed: true), t0 + 1.5),
        (press("A"), t0 + 2),
    ])
    #expect(holding.detectionDropsFreeStick)
    let (state, _) = run(holding, [
        (release("A"), t0 + 3), (stick(.left, pressed: false), t0 + 3), (freeStick(pressed: false), t0 + 3),
    ])
    #expect(state.detection == nil)
    #expect(state.mapping(empty.id)?.modifiers == [])
    #expect(state.mapping(empty.id)?.input == .button("A"))
}

@Test func aStickDirectionBeforeTheLastInputStaysAModifier() {
    let (holding, _) = run(detecting(), [
        (stick(.up, pressed: true), t0 + 1), (freeStick(pressed: true), t0 + 1), (press("A"), t0 + 2),
    ])
    #expect(!holding.detectionDropsFreeStick)
    let (state, _) = run(holding, [
        (release("A"), t0 + 3), (stick(.up, pressed: false), t0 + 3), (freeStick(pressed: false), t0 + 3),
    ])
    #expect(state.mapping(empty.id)?.modifiers == [.stick(.up)])
    #expect(state.mapping(empty.id)?.input == .button("A"))
}
