import Foundation
import Testing
@testable import TelekinCore

let empty = mapping([], nil, key("F12"))

func recording(_ rows: [Mapping] = [empty]) -> AppState {
    let (state, _) = reduce(connected(rows), .startInputRecording(rows[0].id), now: t0)
    return state
}

func stick(_ direction: StickDirection, pressed: Bool) -> Event {
    pressed ? .inputPressed(joyConR, .stick(direction)) : .inputReleased(joyConR, .stick(direction))
}

func freeStick(pressed: Bool) -> Event {
    pressed ? .inputPressed(joyConR, .freeStick) : .inputReleased(joyConR, .freeStick)
}

@Test func startingInputRecordingCreatesARunningInputRecording() {
    let state = recording()
    #expect(state.recording == InputRecording(id: RecordingID(number: 1), mappingID: empty.id, deviceType: joyConR,
                                              startedAt: t0, startedFromAdd: false))
}

@Test func inputRecordingNeedsAConnectedDevice() {
    var state = connected([empty])
    state.devices[0].runtime.connectedCount = 0
    let (next, _) = reduce(state, .startInputRecording(empty.id), now: t0)
    #expect(next.recording == nil)
}

@Test func onlyOneInputRecordingRunsAtATime() {
    let other = mapping([], .button("B"), key("F5", 96))
    let (state, _) = run(connected([empty, other]), [(.startInputRecording(empty.id), t0), (.startInputRecording(other.id), t0)])
    #expect(state.recording?.mappingID == empty.id)
}

@Test func startingInputRecordingEndsRunningActionsAndForgetsHeldInputs() {
    let a = mapping([], .button("A"), key("F12"))
    let (state, outputs) = run(connected([a, empty]), [(press("A"), t0), (.startInputRecording(empty.id), t0 + 1)])
    #expect(outputs == [.actionStarted(a), .actionEnded(a), .startRecordingTimeout(RecordingID(number: 1), after: 10)])
    #expect(state.devices[0].runtime.held.isEmpty)
}

@Test func earlierInputsBecomeModifiersTheLastTheInput() {
    let (state, outputs) = run(recording(), [
        (press("ZR"), t0 + 1), (press("A"), t0 + 2), (release("A"), t0 + 3), (release("ZR"), t0 + 4),
    ])
    #expect(outputs == [.followRow(empty.id, focusAction: false)])
    #expect(state.recording == nil)
    #expect(state.mapping(empty.id)?.modifiers == [.button("ZR")])
    #expect(state.mapping(empty.id)?.input == .button("A"))
}

@Test func theChainCompletesOnlyWhenEverythingIsReleased() {
    let (state, _) = run(recording(), [(press("ZR"), t0 + 1), (press("A"), t0 + 2), (release("A"), t0 + 3)])
    #expect(state.recording != nil)
}

@Test func aSingleButtonIsTheInputWithoutModifiers() {
    let (state, _) = run(recording(), [(press("Y"), t0 + 1), (release("Y"), t0 + 2)])
    #expect(state.mapping(empty.id)?.chain == [.button("Y")])
    #expect(state.mapping(empty.id)?.modifiers == [])
}

@Test func aStickMovedInOneDirectionGivesThatDirection() {
    let (state, _) = run(recording(), [
        (stick(.up, pressed: true), t0 + 1), (freeStick(pressed: true), t0 + 1),
        (stick(.up, pressed: false), t0 + 2), (freeStick(pressed: false), t0 + 2),
    ])
    #expect(state.mapping(empty.id)?.input == .stick(.up))
}

@Test func aStickMovedInSeveralDirectionsGivesTheFreeStick() {
    let (state, _) = run(recording(), [
        (stick(.up, pressed: true), t0 + 1), (freeStick(pressed: true), t0 + 1),
        (stick(.up, pressed: false), t0 + 2), (stick(.left, pressed: true), t0 + 2),
        (stick(.left, pressed: false), t0 + 3), (freeStick(pressed: false), t0 + 3),
    ])
    #expect(state.mapping(empty.id)?.input == .freeStick)
}

@Test func aButtonHeldWhileTheStickMovesIsAModifier() {
    let (state, _) = run(recording(), [
        (press("ZR"), t0 + 1),
        (stick(.down, pressed: true), t0 + 2), (freeStick(pressed: true), t0 + 2),
        (stick(.down, pressed: false), t0 + 3), (freeStick(pressed: false), t0 + 3),
        (release("ZR"), t0 + 4),
    ])
    #expect(state.mapping(empty.id)?.modifiers == [.button("ZR")])
    #expect(state.mapping(empty.id)?.input == .stick(.down))
}

@Test func inputRecordingTimesOutWhenTheShellReportsItsTimeout() {
    let (state, _) = reduce(recording(), .recordingTimedOut(RecordingID(number: 1)), now: t0 + 10)
    #expect(state.recording == nil)
    #expect(state.mapping(empty.id) == empty)
}

@Test func cancellingLeavesTheRowUnchanged() {
    let (state, _) = run(recording(), [(press("ZR"), t0 + 1), (.cancelInputRecording(.escape), t0 + 2)])
    #expect(state.recording == nil)
    #expect(state.mapping(empty.id) == empty)
}

@Test func disconnectingCancelsInputRecording() {
    let (state, _) = run(recording(), [(.deviceDisconnected(joyConR), t0 + 1)])
    #expect(state.recording == nil)
    #expect(state.mapping(empty.id) == empty)
}

@Test func noActionFiresWhileRecording() {
    let a = mapping([], .button("A"), key("F12"))
    let (_, outputs) = run(recording([empty, a]), [(press("A"), t0 + 1)])
    #expect(outputs == [])
}

@Test func editsWaitUntilInputRecordingEnds() {
    let a = mapping([], .button("A"), key("F12"))
    let (state, _) = run(recording([empty, a]), [
        (.removeMapping(a.id), t0), (.setMappingEnabled(a.id, false), t0),
        (.setChain(a.id, modifiers: [], input: .button("B")), t0), (.assignAction(a.id, nil), t0),
    ])
    #expect(state.mapping(a.id) == a)
}

@Test func aFreeStickBeforeTheLastInputIsLeftOutAndWarned() {
    let (holding, _) = run(recording(), [
        (stick(.up, pressed: true), t0 + 1), (freeStick(pressed: true), t0 + 1),
        (stick(.up, pressed: false), t0 + 1.5), (stick(.left, pressed: true), t0 + 1.5),
        (press("A"), t0 + 2),
    ])
    #expect(holding.recordingDropsFreeStick)
    let (state, _) = run(holding, [
        (release("A"), t0 + 3), (stick(.left, pressed: false), t0 + 3), (freeStick(pressed: false), t0 + 3),
    ])
    #expect(state.recording == nil)
    #expect(state.mapping(empty.id)?.modifiers == [])
    #expect(state.mapping(empty.id)?.input == .button("A"))
}

@Test func aStickDirectionBeforeTheLastInputStaysAModifier() {
    let (holding, _) = run(recording(), [
        (stick(.up, pressed: true), t0 + 1), (freeStick(pressed: true), t0 + 1), (press("A"), t0 + 2),
    ])
    #expect(!holding.recordingDropsFreeStick)
    let (state, _) = run(holding, [
        (release("A"), t0 + 3), (stick(.up, pressed: false), t0 + 3), (freeStick(pressed: false), t0 + 3),
    ])
    #expect(state.mapping(empty.id)?.modifiers == [.stick(.up)])
    #expect(state.mapping(empty.id)?.input == .button("A"))
}

@Test func aFinishedRecordingReportsHowItEnded() {
    let (completed, _) = run(recording(), [(press("Y"), t0 + 1), (release("Y"), t0 + 2)])
    #expect(completed.lastRecordingEnd == RecordingEnd(mappingID: empty.id, outcome: .completed))

    let (escaped, _) = reduce(recording(), .cancelInputRecording(.escape), now: t0 + 1)
    #expect(escaped.lastRecordingEnd == RecordingEnd(mappingID: empty.id, outcome: .cancelled(.escape)))

    let (clicked, _) = reduce(recording(), .cancelInputRecording(.button), now: t0 + 1)
    #expect(clicked.lastRecordingEnd == RecordingEnd(mappingID: empty.id, outcome: .cancelled(.button)))

    let (timedOut, _) = reduce(recording(), .recordingTimedOut(RecordingID(number: 1)), now: t0 + 10)
    #expect(timedOut.lastRecordingEnd == RecordingEnd(mappingID: empty.id, outcome: .cancelled(.timeout)))

    let (disconnected, _) = reduce(recording(), .deviceDisconnected(joyConR), now: t0 + 1)
    #expect(disconnected.lastRecordingEnd == RecordingEnd(mappingID: empty.id, outcome: .cancelled(.deviceDisconnected)))
}

@Test func aRecordingStillRunningReportsNoEnd() {
    #expect(recording().lastRecordingEnd == nil)
}

@Test func theChainSoFarGrowsAsInputsArePressed() {
    var state = recording()
    #expect(state.recordingChain == [])
    (state, _) = reduce(state, press("ZR"), now: t0 + 1)
    #expect(state.recordingChain == [.button("ZR")])
    (state, _) = reduce(state, press("A"), now: t0 + 2)
    #expect(state.recordingChain == [.button("ZR"), .button("A")])
}

@Test func aStickPushedOneWayShowsAsThatDirectionInTheChainSoFar() {
    let (state, _) = run(recording(), [(stick(.up, pressed: true), t0 + 1), (freeStick(pressed: true), t0 + 1)])
    #expect(state.recordingChain == [.stick(.up)])
}

@Test func theChainSoFarIsEmptyWithoutARecording() {
    #expect(connected([empty]).recordingChain == [])
}
