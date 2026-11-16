import Foundation
import Testing
@testable import TelekinCore

// The flows that the Store used to decide: "+", the row to follow, the recording timeout, the stick mode and the
// two system requests. Each is an event in, outputs and state out.

private let left = DeviceType(name: "Joy-Con (L)")
private let pad = DeviceType(name: "Xbox One", family: .gamepad)

private func follows(_ outputs: [Output]) -> [Output] {
    outputs.filter { if case .followRow = $0 { true } else { false } }
}

private func timeouts(_ outputs: [Output]) -> [Output] {
    outputs.filter { if case .startRecordingTimeout = $0 { true } else { false } }
}

/// The state after "+" on the right Joy-Con, which is connected and configured with `rows`.
private func plus(_ rows: [Mapping] = [], id: UUID = UUID()) -> (state: AppState, outputs: [Output], id: UUID) {
    let (state, outputs) = reduce(connected(rows), .plusPressed(joyConR, id: id), now: t0)
    return (state, outputs, id)
}

// MARK: "+"

@Test func plusOnAConnectedTypeAddsTheRowAndStartsItsRecordingFromAdd() {
    let (state, outputs, id) = plus()
    #expect(state.mapping(id) == Mapping(id: id, enabled: true, modifiers: [], input: nil, action: nil))
    #expect(state.recording == InputRecording(id: RecordingID(number: 1), mappingID: id, deviceType: joyConR,
                                              startedAt: t0, startedFromAdd: true))
    #expect(outputs == [.startRecordingTimeout(RecordingID(number: 1), after: 10)])
}

@Test func plusOnATypeThatIsNotConnectedAddsTheRowAndFollowsItWithFocus() {
    var start = connected([])
    start.devices[0].runtime.connectedCount = 0
    let id = UUID()
    let (state, outputs) = reduce(start, .plusPressed(joyConR, id: id), now: t0)
    #expect(state.mapping(id) != nil)
    #expect(state.recording == nil)
    #expect(outputs == [.followRow(id, focusAction: true)])
}

@Test func plusOnADetectedTypeConfiguresItWithTheDefaults() {
    let (detected, _) = reduce(AppState(), .deviceConnected(left), now: t0)
    let id = UUID()
    let (state, outputs) = reduce(detected, .plusPressed(left, id: id), now: t0)
    #expect(state.settings.map(\.deviceType) == [left])
    #expect(state.settings[0].mappings.map(\.id) == [id])
    #expect(state.recording?.startedFromAdd == true)
    #expect(timeouts(outputs).count == 1)
}

@Test func plusWhileAnotherRecordingRunsAddsTheRowAndChangesNothingElse() {
    let first = plus()
    let id = UUID()
    let (state, outputs) = reduce(first.state, .plusPressed(joyConR, id: id), now: t0 + 1)
    #expect(state.mapping(id) != nil)
    #expect(state.recording == first.state.recording, "the running recording stays as it was")
    #expect(outputs.isEmpty)
}

@Test func plusOnATypeThatIsNotListedDoesNothing() {
    let start = connected([])
    let (state, outputs) = reduce(start, .plusPressed(left, id: UUID()), now: t0)
    #expect(state == start)
    #expect(outputs.isEmpty)
}

@Test func theSidebarsAddOnADetectedTypeIsStillOnlyAnAddMapping() {
    let (detected, _) = reduce(AppState(), .deviceConnected(joyConR), now: t0)
    let id = UUID()
    let (state, outputs) = reduce(detected, .addMapping(joyConR, id: id), now: t0)
    #expect(state.recording == nil)
    #expect(outputs.isEmpty)
    #expect(state.mapping(id) == Mapping(id: id, enabled: true, modifiers: [], input: nil, action: nil))
    #expect(state.known(joyConR)?.configured == true)
    #expect(state.settings.map(\.deviceType) == [joyConR])
}

@Test func plusOnATypeWithARunningActionEndsTheActionBeforeItAsksForTheTimeout() {
    let held = mapping([], .button("A"), key("F12"))
    let (running, _) = run(connected([held]), [(press("A"), t0)])
    #expect(running.running == [held.id])
    let id = UUID()
    let (state, outputs) = reduce(running, .plusPressed(joyConR, id: id), now: t0 + 1)
    #expect(outputs == [.actionEnded(held), .startRecordingTimeout(RecordingID(number: 1), after: 10)])
    #expect(state.running.isEmpty)
    #expect(state.recording?.mappingID == id)
}

// MARK: cancel and "Set Manually"

@Test func cancellingARecordingThatPlusStartedRemovesTheRow() {
    for reason in [CancelReason.escape, .button] {
        let started = plus()
        let (state, outputs) = reduce(started.state, .cancelInputRecording(reason), now: t0 + 1)
        #expect(state.mapping(started.id) == nil, "\(reason)")
        #expect(state.recording == nil)
        #expect(state.lastRecordingEnd == RecordingEnd(mappingID: started.id, outcome: .cancelled(reason)))
        #expect(outputs.isEmpty)
    }
}

@Test func cancellingARecordingThatARowStartedLeavesTheChain() {
    let row = mapping([.button("ZR")], .button("A"), key("F1"))
    let (started, _) = reduce(connected([row]), .startInputRecording(row.id), now: t0)
    #expect(started.recording?.startedFromAdd == false)
    let (state, _) = reduce(started, .cancelInputRecording(.escape), now: t0 + 1)
    #expect(state.mapping(row.id) == row)
}

@Test func cancellingWithoutARecordingChangesNothing() {
    let start = connected([zrA])
    #expect(reduce(start, .cancelInputRecording(.escape), now: t0).0 == start)
}

@Test func setManuallyKeepsTheRowAndFollowsItWithFocus() {
    let started = plus()
    let (state, outputs) = reduce(started.state, .setRecordingManually, now: t0 + 1)
    #expect(state.mapping(started.id) != nil)
    #expect(state.recording == nil)
    #expect(state.lastRecordingEnd == RecordingEnd(mappingID: started.id, outcome: .cancelled(.button)))
    #expect(outputs == [.followRow(started.id, focusAction: true)])
}

@Test func setManuallyIsOnlyForARecordingThatPlusStarted() {
    let row = mapping([], nil, nil)
    let (started, _) = reduce(connected([row]), .startInputRecording(row.id), now: t0)
    #expect(reduce(started, .setRecordingManually, now: t0 + 1) == (started, []))
    let idle = connected([row])
    #expect(reduce(idle, .setRecordingManually, now: t0) == (idle, []))
}

@Test func aTimeoutAndADisconnectKeepTheRowThatPlusAdded() {
    let timedOut = plus()
    let (afterTimeout, timeoutOutputs) = reduce(timedOut.state, .recordingTimedOut(RecordingID(number: 1)), now: t0 + 10)
    #expect(afterTimeout.mapping(timedOut.id) != nil)
    #expect(afterTimeout.recording == nil)
    #expect(timeoutOutputs.isEmpty)

    let disconnected = plus()
    let (afterDisconnect, _) = reduce(disconnected.state, .deviceDisconnected(joyConR), now: t0 + 1)
    #expect(afterDisconnect.mapping(disconnected.id) != nil)
    #expect(afterDisconnect.recording == nil)
    #expect(afterDisconnect.lastRecordingEnd == RecordingEnd(mappingID: disconnected.id,
                                                             outcome: .cancelled(.deviceDisconnected)))
}

// MARK: the row to follow

@Test func aCompletedRecordingFollowsTheRowWithFocusOnlyWhenPlusStartedIt() {
    let added = plus()
    let (state, outputs) = run(added.state, [(press("Y"), t0 + 1), (release("Y"), t0 + 2)])
    #expect(outputs == [.followRow(added.id, focusAction: true)])
    #expect(state.mapping(added.id)?.input == .button("Y"))

    let row = mapping([], nil, key("F1"))
    let (fromRow, _) = reduce(connected([row]), .startInputRecording(row.id), now: t0)
    let (_, rowOutputs) = run(fromRow, [(press("Y"), t0 + 1), (release("Y"), t0 + 2)])
    #expect(rowOutputs == [.followRow(row.id, focusAction: false)])
}

@Test func theSameRowRecordedAndCompletedTwiceInARowIsFollowedBothTimes() {
    let row = mapping([], nil, key("F1"))
    let (started, _) = reduce(connected([row]), .startInputRecording(row.id), now: t0)
    let (first, firstOutputs) = run(started, [(press("Y"), t0 + 1), (release("Y"), t0 + 2)])
    #expect(firstOutputs == [.followRow(row.id, focusAction: false)])
    #expect(first.recording == nil)
    let (again, _) = reduce(first, .startInputRecording(row.id), now: t0 + 3)
    #expect(again.recording?.id == RecordingID(number: 2))
    let (second, secondOutputs) = run(again, [(press("Y"), t0 + 4), (release("Y"), t0 + 5)])
    #expect(secondOutputs == [.followRow(row.id, focusAction: false)])
    #expect(second.mapping(row.id)?.input == .button("Y"))
}

@Test func aChainChangeThatMovesTheRowFollowsItWithoutFocus() {
    let (_, outputs) = reduce(connected([zrAlone]), .setChain(zrAlone.id, modifiers: [.button("R")], input: .button("ZR")), now: t0)
    #expect(outputs == [.followRow(zrAlone.id, focusAction: false)])
}

@Test func aChainChangeThatStaysInItsLayerFollowsNothing() {
    let (_, sameModifiers) = reduce(connected([zrA]), .setChain(zrA.id, modifiers: [.button("ZR")], input: .button("B")), now: t0)
    #expect(follows(sameModifiers).isEmpty)
    let (_, other) = reduce(connected([zrAlone]), .assignAction(zrAlone.id, key("F5")), now: t0)
    #expect(follows(other).isEmpty)
}

@Test func aChainChangeForAnUnknownRowOrDuringARecordingFollowsNothing() {
    let (_, unknown) = reduce(connected([zrAlone]), .setChain(UUID(), modifiers: [.button("R")], input: .button("A")), now: t0)
    #expect(unknown.isEmpty)
    let started = plus([zrAlone])
    let (state, outputs) = reduce(started.state, .setChain(zrAlone.id, modifiers: [.button("R")], input: .button("ZR")), now: t0 + 1)
    #expect(state.mapping(zrAlone.id) == zrAlone)
    #expect(outputs.isEmpty)
}

@Test func aCompletedRecordingWinsOverTheMoveItCauses() {
    // The recording gives the row new modifiers, which also moves it: one follow, with the recording's focus.
    let row = mapping([], nil, key("F1"))
    let (started, _) = reduce(connected([row]), .startInputRecording(row.id), now: t0)
    let (state, outputs) = run(started, [(press("ZR"), t0 + 1), (press("A"), t0 + 2), (release("A"), t0 + 3), (release("ZR"), t0 + 4)])
    #expect(state.mapping(row.id)?.modifiers == [.button("ZR")])
    #expect(outputs == [.followRow(row.id, focusAction: false)])
}

// MARK: the recording timeout

@Test func aRecordingsStartAsksForItsTimeoutAndNamesIt() {
    let (_, outputs, _) = plus()
    #expect(outputs == [.startRecordingTimeout(RecordingID(number: 1), after: Config.standard.recordingTimeout)])
    let row = mapping([], nil, key("F1"))
    let (_, rowOutputs) = reduce(connected([row]), .startInputRecording(row.id), now: t0)
    #expect(rowOutputs == [.startRecordingTimeout(RecordingID(number: 1), after: 10)])
}

@Test func aRecordingThatDidNotStartAsksForNoTimeout() {
    var start = connected([empty])
    start.devices[0].runtime.connectedCount = 0
    #expect(reduce(start, .startInputRecording(empty.id), now: t0).1.isEmpty)
    let (running, _) = reduce(connected([empty, zrAlone]), .startInputRecording(empty.id), now: t0)
    #expect(reduce(running, .startInputRecording(zrAlone.id), now: t0 + 1).1.isEmpty)
}

@Test func theTimeoutReportOfTheRunningRecordingCancelsItWithReasonTimeout() {
    let (state, _) = reduce(recording(), .recordingTimedOut(RecordingID(number: 1)), now: t0 + 1)
    #expect(state.recording == nil)
    #expect(state.lastRecordingEnd == RecordingEnd(mappingID: empty.id, outcome: .cancelled(.timeout)))
}

@Test func theTimeoutReportOfAnEarlierRecordingOfTheSameRowChangesNothing() {
    // First recording of the row ends; the row is recorded again; the first one's timeout arrives.
    var (state, _) = reduce(recording(), .cancelInputRecording(.button), now: t0 + 1)
    (state, _) = reduce(state, .startInputRecording(empty.id), now: t0 + 2)
    #expect(state.recording?.id == RecordingID(number: 2))
    let (next, outputs) = reduce(state, .recordingTimedOut(RecordingID(number: 1)), now: t0 + 10)
    #expect(next == state)
    #expect(outputs.isEmpty)
    // The second one's own report does cancel it.
    #expect(reduce(state, .recordingTimedOut(RecordingID(number: 2)), now: t0 + 12).0.recording == nil)
}

@Test func aTimeoutReportWithoutARecordingChangesNothing() {
    let start = connected([empty])
    #expect(reduce(start, .recordingTimedOut(RecordingID(number: 1)), now: t0 + 10) == (start, []))
}

@Test func theTimeoutDoesNotLookAtTheTime() {
    // The report counts whenever it comes; the reducer never compares clocks.
    for later in [0.0, 1, 9.9, 3600] {
        #expect(reduce(recording(), .recordingTimedOut(RecordingID(number: 1)), now: t0 + later).0.recording == nil)
    }
}

// MARK: the stick mode

@Test func aChangedStickModeAsksTheShellToSwitch() {
    let (state, outputs) = reduce(connected([]), .setStickMode(joyConR, .simple), now: t0)
    #expect(state.devices[0].settings?.stickMode == .simple)
    #expect(outputs == [.stickModeChanged(joyConR)])
    let (back, backOutputs) = reduce(state, .setStickMode(joyConR, .precise), now: t0)
    #expect(back.devices[0].settings?.stickMode == .precise)
    #expect(backOutputs == [.stickModeChanged(joyConR)])
}

@Test func theSameStickModeAgainAsksForNothing() {
    let start = connected([])
    #expect(reduce(start, .setStickMode(joyConR, .precise), now: t0) == (start, []))
    let (simple, _) = reduce(start, .setStickMode(joyConR, .simple), now: t0)
    #expect(reduce(simple, .setStickMode(joyConR, .simple), now: t0) == (simple, []))
}

@Test func aStickModeOnATypeThatCantHaveItAsksForNothing() {
    let start = AppState(settings: [DeviceSettings(deviceType: pad, deadZonePercent: 15)])
    #expect(reduce(start, .setStickMode(pad, .simple), now: t0) == (start, []))
    let (detected, _) = reduce(AppState(), .deviceConnected(joyConR), now: t0)
    #expect(reduce(detected, .setStickMode(joyConR, .simple), now: t0) == (detected, []))
}

@Test func removingAJoyConInSimpleModeAsksTheShellToSwitchItBack() {
    let (simple, _) = reduce(connected([]), .setStickMode(joyConR, .simple), now: t0)
    #expect(reduce(simple, .removeDeviceType(joyConR), now: t0).1 == [.stickModeChanged(joyConR)])
    // In precise mode, and for a gamepad, nothing changes for the shell.
    #expect(reduce(connected([]), .removeDeviceType(joyConR), now: t0).1.isEmpty)
    let padState = AppState(settings: [DeviceSettings(deviceType: pad, deadZonePercent: 15)])
    #expect(reduce(padState, .removeDeviceType(pad), now: t0).1.isEmpty)
}

// MARK: the system requests

@Test func openAtLoginAsksTheShellAndOnlyMacOSsReportChangesTheState() {
    let start = AppState()
    let (asked, outputs) = reduce(start, .openAtLoginWanted(true), now: t0)
    #expect(outputs == [.setLoginItem(enabled: true)])
    #expect(asked == start, "what the user wants is not yet what macOS says")
    #expect(reduce(start, .openAtLoginWanted(false), now: t0).1 == [.setLoginItem(enabled: false)])

    let (reported, reportOutputs) = reduce(asked, .openAtLoginReported(true), now: t0)
    #expect(reported.openAtLogin)
    #expect(reportOutputs.isEmpty)
    // macOS may refuse: what it reports is what the state holds.
    #expect(!reduce(reported, .openAtLoginReported(false), now: t0).0.openAtLogin)
}

@Test func grantAccessAsksTheShellToOpenTheAccessibilityPage() {
    let start = AppState()
    #expect(reduce(start, .grantAccessRequested, now: t0) == (start, [.openAccessibilitySettings]))
}
