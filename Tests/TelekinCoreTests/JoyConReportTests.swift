import Foundation
import Testing
@testable import TelekinCore

// From the bytes of a Joy-Con's report to what the reducer gets: reports built by hand.

private let left = JoyConLayout.left

/// A full report 0x30 for the left Joy-Con: buttons in bytes 4 and 5, the stick at bytes 6–8.
private func leftReport(byte4: UInt8 = 0, byte5: UInt8 = 0, x: Int = 2048, y: Int = 2048) -> [UInt8] {
    var report = rightReport(byte4: byte4, x: x, y: y)
    report[5] = byte5
    report[6...8] = report[9...11]
    report[9...11] = [0, 0, 0]
    return report
}

/// A simple report 0x3F: bytes 1 and 2 are buttons, byte 3 the hat (8 is neutral).
private func simpleReport(_ b1: UInt8 = 0, _ b2: UInt8 = 0, hat: UInt8 = 8) -> [UInt8] {
    [0x3F, b1, b2, hat, 0x00, 0x80, 0x00, 0x80, 0x00, 0x80, 0x00, 0x80]
}

private func feed(_ layout: JoyConLayout, _ state: inout JoyConDeviceState, _ report: [UInt8],
                  deadZone: Int = 15, at time: Date = t0) -> JoyConReportResult {
    let (next, result) = layout.handle(report: report, state: state, deadZonePercent: deadZone, now: time)
    state = next
    return result
}

/// Every full report after the first one carries a battery read, in front of the input events; the reports built
/// here have the battery byte 0.
private let battery0 = DeviceEvent.batteryRead(rt, level: 0)

/// Equal, the stick vectors to within a hundredth.
private func same(_ actual: [DeviceEvent], _ expected: [DeviceEvent]) -> Bool {
    actual.count == expected.count && zip(actual, expected).allSatisfy { a, e in
        if case let .stick(actualType, aid, av) = a, case let .stick(expectedType, eid, ev) = e { actualType == expectedType && aid == eid && abs(av.x - ev.x) < 0.01 && abs(av.y - ev.y) < 0.01 } else { a == e }
    }
}

/// What the reducer gets for a report's events.
private func reducerEvents(_ events: [DeviceEvent]) -> [Event] { events.compactMap(\.reducerEvent) }

private let rt = JoyConLayout.right.deviceType
private let lt = JoyConLayout.left.deviceType

// MARK: buttons

@Test(arguments: [
    ("ZR", 3, 0x80), ("R", 3, 0x40), ("SL", 3, 0x20), ("SR", 3, 0x10),
    ("X", 3, 0x02), ("Y", 3, 0x01), ("A", 3, 0x08), ("B", 3, 0x04),
    ("+", 4, 0x02), ("Home", 4, 0x10), ("Stick press", 4, 0x04),
])
func everyRightButtonInFullModeIsPressedThenReleased(name: String, byte: Int, mask: Int) {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    var report = rightReport()
    report[byte] = UInt8(mask)
    #expect(feed(right, &state, report).events == [.pressed(rt, inputNamed(name))], "the first full report has no battery read")
    #expect(feed(right, &state, report).events == [battery0], "held: nothing new but the battery")
    #expect(feed(right, &state, rightReport()).events == [battery0, .released(rt, inputNamed(name))])
}

@Test(arguments: [
    ("ZL", 5, 0x80), ("L", 5, 0x40), ("SL", 5, 0x20), ("SR", 5, 0x10),
    ("Up", 5, 0x02), ("Left", 5, 0x08), ("Right", 5, 0x04), ("Down", 5, 0x01),
    ("−", 4, 0x01), ("Capture", 4, 0x20), ("Stick press", 4, 0x08),
])
func everyLeftButtonInFullModeIsPressedThenReleased(name: String, byte: Int, mask: Int) {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    var report = leftReport()
    report[byte] = UInt8(mask)
    #expect(feed(left, &state, report).events == [.pressed(lt, inputNamed(name))])
    #expect(feed(left, &state, leftReport()).events == [DeviceEvent.batteryRead(lt, level: 0), .released(lt, inputNamed(name))])
}

@Test(arguments: [
    ("Y", 0x08, 0), ("A", 0x01, 0), ("X", 0x02, 0), ("B", 0x04, 0), ("SL", 0x10, 0), ("SR", 0x20, 0),
    ("ZR", 0, 0x80), ("R", 0, 0x40), ("+", 0, 0x02), ("Home", 0, 0x10), ("Stick press", 0, 0x08),
])
func everyRightButtonInSimpleModeIsPressedThenReleased(name: String, byte1: Int, byte2: Int) {
    var state = JoyConDeviceState(stickMode: .simple, now: t0)
    let report = simpleReport(UInt8(byte1), UInt8(byte2))
    #expect(feed(right, &state, report).events == [.pressed(rt, inputNamed(name))])
    #expect(feed(right, &state, simpleReport()).events == [.released(rt, inputNamed(name))])
}

@Test(arguments: [
    ("Left", 0x01, 0), ("Down", 0x02, 0), ("Up", 0x04, 0), ("Right", 0x08, 0), ("SL", 0x10, 0), ("SR", 0x20, 0),
    ("ZL", 0, 0x80), ("L", 0, 0x40), ("−", 0, 0x01), ("Capture", 0, 0x20), ("Stick press", 0, 0x04),
])
func everyLeftButtonInSimpleModeIsPressedThenReleased(name: String, byte1: Int, byte2: Int) {
    var state = JoyConDeviceState(stickMode: .simple, now: t0)
    let report = simpleReport(UInt8(byte1), UInt8(byte2))
    #expect(feed(left, &state, report).events == [.pressed(lt, inputNamed(name))])
    #expect(feed(left, &state, simpleReport()).events == [.released(lt, inputNamed(name))])
}

@Test func twoButtonsAtOnceArePressedInDisplayOrderAndReleasedTogether() {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    let both = feed(right, &state, rightReport(byte3: 0x08 | 0x80)).events
    #expect(both == [.pressed(rt, .button("ZR")), .pressed(rt, .button("A"))])
    #expect(feed(right, &state, rightReport()).events == [battery0, .released(rt, .button("ZR")), .released(rt, .button("A"))])
}

@Test func theHatOfTheSimpleModeGivesTheStickInputsAndAFixedHalfDeflection() {
    var state = JoyConDeviceState(stickMode: .simple, now: t0)
    let up = feed(right, &state, simpleReport(hat: 2)).events
    #expect(up == [.pressed(rt, .stick(.up)), .pressed(rt, .freeStick), .stick(rt, id: "", StickVector(x: 0, y: 0.5))])
    let neutral = feed(right, &state, simpleReport()).events
    #expect(neutral == [.released(rt, .stick(.up)), .released(rt, .freeStick), .stick(rt, id: "", .zero)])
    // The left Joy-Con is turned by half a circle.
    var leftState = JoyConDeviceState(stickMode: .simple, now: t0)
    #expect(feed(left, &leftState, simpleReport(hat: 6)).events.first == .pressed(lt, .stick(.up)))
}

@Test func aSimpleReportInPreciseModeWakesTheJoyConAndStillPressesItsButtons() {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    let result = feed(right, &state, simpleReport(0x01, 0), at: t0 + 5)
    #expect(result.events == [.pressed(rt, .button("A"))])
    #expect(result.modeCommands == [.requestFull])
    #expect(result.logs.contains("wake: full mode for Joy-Con (R)"))
}

@Test func reportsOfOtherKindsChangeNothing() {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    var reply = [UInt8](repeating: 0, count: 49)
    reply[0] = 0x21
    let result = feed(right, &state, reply)
    #expect(result == JoyConReportResult())
    #expect(state.pressed.isEmpty)
    #expect(feed(right, &state, []) == JoyConReportResult())
}

// MARK: stick

/// The direction at every 10° from 0° to 360°: it switches to up at 60°, to left at 150°, to down at 240° and
/// back to right at 330°, the diagonals held by the hysteresis (measured on the code of 1.2.3).
let circleDirections: [StickDirection] =
    Array(repeating: .right, count: 6) + Array(repeating: .up, count: 9) + Array(repeating: .left, count: 9)
    + Array(repeating: .down, count: 9) + Array(repeating: .right, count: 4)

@Test func theStickThroughAFullCircleCountsOneDirectionAtATime() throws {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    var previous: StickDirection?
    for (step, degrees) in stride(from: 0, through: 360, by: 10).enumerated() {
        let radians = Double(degrees) * .pi / 180
        let rawX = Int((1400 * cos(radians)).rounded()), rawY = Int((1400 * sin(radians)).rounded())
        let events = feed(right, &state, rightReport(x: 2048 + rawX, y: 2048 + rawY)).events
        let direction = circleDirections[step]
        var expected: [DeviceEvent] = step == 0 ? [] : [battery0]
        if let previous, previous != direction {
            // Release before press: a switch never holds both.
            expected += [.released(rt, .stick(previous)), .pressed(rt, .stick(direction))]
        } else if previous == nil {
            expected += [.pressed(rt, .stick(direction)), .pressed(rt, .freeStick)]
        }
        expected.append(.stick(rt, id: "", StickVector(x: Double(rawX) / 1400, y: Double(rawY) / 1400)))
        #expect(same(events, expected), "\(degrees)°: \(events)")
        #expect(StickDirection.allCases.filter { state.pressed.contains(.stick($0)) } == [direction], "\(degrees)°")
        previous = direction
    }
    #expect(state.pressed == [.stick(.right), .freeStick])
}

@Test func theStickAcrossTheDeadZoneAndBack() {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    func push(_ raw: Int) -> [DeviceEvent] { feed(right, &state, rightReport(y: 2048 + raw)).events }
    let up: [DeviceEvent] = [.pressed(rt, .stick(.up)), .pressed(rt, .freeStick)]
    #expect(push(168) == [], "12 % is inside the dead zone")
    // 20 %: a fifth of the way, the vector starts after the 15 % dead zone: 5 / 85.
    #expect(same(push(280), [battery0] + up + [.stick(rt, id: "", StickVector(x: 0, y: 0.05 / 0.85))]))
    #expect(same(push(1400), [battery0, .stick(rt, id: "", StickVector(x: 0, y: 1))]))
    #expect(same(push(280), [battery0, .stick(rt, id: "", StickVector(x: 0, y: 0.05 / 0.85))]), "back to 20 %: only the vector changes")
    #expect(push(168) == [battery0, .stick(rt, id: "", .zero)], "12 % is inside the release band: still pressed, vector zero")
    #expect(state.pressed == [.stick(.up), .freeStick])
    #expect(push(126) == [battery0, .released(rt, .stick(.up)), .released(rt, .freeStick)], "9 % is past the band: released")
    #expect(push(0) == [battery0])
}

@Test func aDeadZoneOfZeroAndANearlyFullOne() {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    #expect(same(feed(right, &state, rightReport(x: 2048 + 40), deadZone: 0).events,
                 [.pressed(rt, .stick(.right)), .pressed(rt, .freeStick), .stick(rt, id: "", StickVector(x: 40.0 / 1400, y: 0))]))
    var wide = JoyConDeviceState(stickMode: .precise, now: t0)
    #expect(feed(right, &wide, rightReport(y: 2048 + 1200), deadZone: 90).events.isEmpty, "86 % is inside a 90 % dead zone")
}

@Test func theLeftStickAtItsOwnOffset() {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    let result = feed(left, &state, leftReport(x: 2048 - 1400))
    #expect(same(result.events, [.pressed(lt, .stick(.left)), .pressed(lt, .freeStick), .stick(lt, id: "", StickVector(x: -1, y: 0))]))
}

@Test func aSimpleStickModeJoyConIgnoresTheAnalogStickInFullReports() {
    var state = JoyConDeviceState(stickMode: .simple, now: t0)
    let result = feed(right, &state, rightReport(byte3: 0x08, y: 2048 + 1400), at: t0 + 3)
    #expect(result.events == [.pressed(rt, .button("A"))])
    #expect(result.modeCommands == [], "the connect battery read still holds the full mode")
}

@Test func whileAGameRunsTheAnalogStickActsLikeTheHat() {
    var state = JoyConDeviceState(stickMode: .simple, now: t0)
    _ = state.machine.gameChanged(true, now: t0)
    let result = feed(right, &state, rightReport(x: 2048 + 1400, y: 2048 + 1400))
    // Up-right diagonal at the fixed half deflection, 0.5 / √2 on each axis; the vertical direction wins.
    let half = 0.5 / 2.0.squareRoot()
    #expect(same(result.events, [.pressed(rt, .stick(.up)), .pressed(rt, .freeStick), .stick(rt, id: "", StickVector(x: half, y: half))]))
}

// MARK: connect, battery, calibration

/// A full report whose battery byte (byte 2) is `byte`.
private func report(battery byte: UInt8) -> [UInt8] {
    var report = rightReport()
    report[2] = byte
    return report
}

@Test func aConnectWithItsBatteryReadReachesTheReducerAsAnOverlay() {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    var app = AppState()
    var outputs: [Output] = []
    func apply(_ events: [Event]) {
        for event in events {
            let (next, out) = reduce(app, event, now: t0)
            app = next
            outputs += out
        }
    }
    apply([.deviceConnected(joyConR)])
    // The first full report after a connect still carries the old level: logged, not read.
    let first = feed(right, &state, report(battery: 0x6E))
    #expect(first.battery == BatteryReading(level: 6, charging: false))
    #expect(first.events == [])
    #expect(first.logs == ["report mode of Joy-Con (R) is now 0x30"])
    apply(reducerEvents(first.events))
    #expect(outputs == [])
    let second = feed(right, &state, report(battery: 0x6E))
    #expect(second.events == [.batteryRead(rt, level: 75)])
    apply(reducerEvents(second.events))
    #expect(outputs == [.showConnectionOverlay(name: "Joy-Con (R)", level: 75, low: false, delay: 4.5)])
    #expect(app.devices.first?.runtime.batteryLevel == 75)
}

@Test func theBatteryByteGivesLevelAndChargingOnEveryFullReport() {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    #expect(feed(right, &state, report(battery: 0x10)).battery == BatteryReading(level: 0, charging: true))
    #expect(feed(right, &state, report(battery: 0x7E)).battery == BatteryReading(level: 6, charging: true))
    #expect(feed(right, &state, report(battery: 0x80)).battery == BatteryReading(level: 8, charging: false))
}

@Test func inSimpleStickModeTheBatteryReadSendsTheWayBackToSimpleMode() {
    var state = JoyConDeviceState(stickMode: .simple, now: t0)
    let first = feed(right, &state, report(battery: 0x6E))
    #expect(first.modeCommands == [], "the full mode is held until the read")
    let second = feed(right, &state, report(battery: 0x6E), at: t0 + 1)
    #expect(second.events == [.batteryRead(rt, level: 75)])
    #expect(second.modeCommands == [.requestSimple])
}

private func calibrationReply(side: JoyConSide, centre: (Int, Int), below: (Int, Int), above: (Int, Int)) -> [UInt8] {
    var reply = [UInt8](repeating: 0, count: 49)
    reply[0] = 0x21
    reply[14] = 0x10
    let address = StickCalibration.address(side: side)
    reply[15] = UInt8(address & 0xFF)
    reply[16] = UInt8(address >> 8)
    reply[19] = 9
    func put(_ at: Int, _ pair: (Int, Int)) {
        reply[20 + at] = UInt8(pair.0 & 0xFF)
        reply[21 + at] = UInt8((pair.0 >> 8) & 0x0F) | UInt8((pair.1 & 0x0F) << 4)
        reply[22 + at] = UInt8(pair.1 >> 4)
    }
    if side == .left { put(0, above); put(3, centre); put(6, below) } else { put(0, centre); put(3, below); put(6, above) }
    return reply
}

@Test func theCalibrationIsRequestedAFewTimesAndKeptOnceTheReplyArrives() {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    #expect(feed(right, &state, rightReport(), at: t0 + 1).requestCalibration)
    #expect(!feed(right, &state, rightReport(), at: t0 + 1.2).requestCalibration, "not again within half a second")
    #expect(feed(right, &state, rightReport(), at: t0 + 1.6).requestCalibration)
    let reply = calibrationReply(side: .right, centre: (2000, 2100), below: (1300, 1350), above: (1450, 1500))
    let result = feed(right, &state, reply, at: t0 + 2)
    let expected = StickCalibration(centreX: 2000, centreY: 2100, belowX: 1300, belowY: 1350, aboveX: 1450, aboveY: 1500)
    #expect(state.calibration == expected)
    #expect(result.logs == ["stick calibration for Joy-Con (R): \(expected)"])
    #expect(!feed(right, &state, rightReport(), at: t0 + 3).requestCalibration)
    // The stick now reads against the calibrated centre: 2000/2100 is neutral.
    #expect(state.pressed.isEmpty)
    #expect(feed(right, &state, rightReport(x: 2000, y: 2100), at: t0 + 4).events == [battery0])
}

@Test func theCalibrationRequestsStopAfterTen() {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    var requests = 0
    for second in 1...20 where feed(right, &state, rightReport(), at: t0 + Double(second)).requestCalibration { requests += 1 }
    #expect(requests == 10)
}

@Test func aChangeOfReportModeIsLoggedOnce() {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    #expect(feed(right, &state, rightReport()).logs == ["report mode of Joy-Con (R) is now 0x30"])
    #expect(feed(right, &state, rightReport()).logs == [])
    #expect(feed(right, &state, simpleReport()).logs.first == "report mode of Joy-Con (R) is now 0x3F")
}

// MARK: into the reducer

@Test func aButtonReportBecomesKeyOutputsThroughTheReducer() {
    var state = JoyConDeviceState(stickMode: .precise, now: t0)
    let a = mapping([], .button("A"), key("F12"))
    var app = connected([a])
    var outputs: [Output] = []
    for report in [rightReport(byte3: 0x08), rightReport()] {
        for event in reducerEvents(feed(right, &state, report).events) {
            let (next, out) = reduce(app, event, now: t0)
            app = next
            outputs += out
        }
    }
    // The second report's battery read (level 0) comes in front of the release and shows the overlay once.
    #expect(outputs == [.actionStarted(a),
                        .showConnectionOverlay(name: "Joy-Con (R)", level: 0, low: true, delay: 4.5),
                        .actionEnded(a)])
}
