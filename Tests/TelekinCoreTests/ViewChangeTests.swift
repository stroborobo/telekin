import Foundation
import Testing
@testable import TelekinCore

@Test func heldInputsTapsAndRunningMappingsAreNotViewState() {
    let old = connected([mapping([], .button("A"), key("F5"))])
    var new = old
    new.devices[0].runtime.held = [.button("A")]
    new.devices[0].runtime.taps = [.button("A"): TapCandidate(modifiersAtPress: [], pressedAt: t0, interrupted: false)]
    new.running = [old.devices[0].mappings[0].id]
    #expect(!viewsHear(of: old, new))
}

@Test func whatThePagesShowIsViewState() {
    let old = connected([mapping([], .button("A"), key("F5"))])
    var connectedMore = old
    connectedMore.devices[0].runtime.connectedCount = 2
    var battery = old
    battery.devices[0].runtime.batteryLevel = 50
    var recording = old
    recording.permissionGranted = true
    #expect(viewsHear(of: old, connectedMore))
    #expect(viewsHear(of: old, battery))
    #expect(viewsHear(of: old, recording))
}

@Test func whileARecordingRunsLiveInputIsViewState() {
    var old = connected([mapping([], .button("A"), key("F5"))])
    old.recording = InputRecording(id: RecordingID(number: 1), mappingID: UUID(), deviceType: joyConR, startedAt: t0, startedFromAdd: false)
    var new = old
    new.devices[0].runtime.held = [.button("A")]
    #expect(viewsHear(of: old, new))
}

@Test func aRecordingStartingOrEndingIsViewState() {
    let idle = connected([mapping([], .button("A"), key("F5"))])
    var recording = idle
    recording.recording = InputRecording(id: RecordingID(number: 1), mappingID: UUID(), deviceType: joyConR, startedAt: t0, startedFromAdd: false)
    #expect(viewsHear(of: idle, recording))
    #expect(viewsHear(of: recording, idle))
}
