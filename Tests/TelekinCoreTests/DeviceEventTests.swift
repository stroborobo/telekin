import Foundation
import Testing
@testable import TelekinCore

private let pad = DeviceType(name: "Xbox One", family: .gamepad)

@Test func everyDeviceEventExceptAStickIsAReducerEvent() {
    #expect(DeviceEvent.connected(joyConR).reducerEvent == .deviceConnected(joyConR))
    #expect(DeviceEvent.disconnected(pad).reducerEvent == .deviceDisconnected(pad))
    #expect(DeviceEvent.pressed(joyConR, .button("A")).reducerEvent == .inputPressed(joyConR, .button("A")))
    #expect(DeviceEvent.released(pad, .button("Button A")).reducerEvent == .inputReleased(pad, .button("Button A")))
    #expect(DeviceEvent.batteryRead(joyConR, level: 75).reducerEvent == .batteryRead(joyConR, level: 75))
    #expect(DeviceEvent.stick(joyConR, id: DeviceEvent.joyConStickID, StickVector(x: 1, y: 0)).reducerEvent == nil)
}

@Test func aJoyConsOneStickHasAnInternalIDAndItsInputsStayWithoutOne() {
    #expect(DeviceEvent.joyConStickID == "")
    func writesAStickID(_ input: Input) -> Bool {
        (try? JSONEncoder().encode(input)).flatMap { String(data: $0, encoding: .utf8) }?.contains("stickID") ?? true
    }
    #expect(JoyConLayout.right.inputs.allSatisfy { !writesAStickID($0) })
    #expect(JoyConLayout.left.inputs.allSatisfy { !writesAStickID($0) })
}

/// The Joy-Con's decoding and the gamepad's reading are one reader: the same deflection, dead zone and held
/// direction give the same direction and vector, on a grid of positions.
@Test func theJoyConAndTheGamepadReadAStickTheSame() {
    for deadZone in [0, 15, 40, 90] {
        for held in [nil] + StickDirection.allCases.map { Optional($0) } {
            let previous: Set<Input> = held.map { [.stick($0), .freeStick] } ?? []
            for rawX in stride(from: -1400, through: 1400, by: 100) {
                for rawY in stride(from: -1400, through: 1400, by: 100) {
                    let sample = JoyConLayout.right.decode(rightReport(x: 2048 + rawX, y: 2048 + rawY),
                                                          deadZonePercent: deadZone, previous: previous)
                    let reading = StickReading.read(x: Double(rawX) / 1400, y: Double(rawY) / 1400,
                                                    deadZonePercent: deadZone, held: held)
                    let direction = StickDirection.allCases.first { sample?.pressed.contains(.stick($0)) == true }
                    #expect(direction == reading.direction, "\(deadZone) % \(String(describing: held)) \(rawX),\(rawY)")
                    #expect(sample?.pressed.contains(.freeStick) == reading.free)
                    #expect(abs((sample?.stick.x ?? 9) - reading.vector.x) < 1e-12)
                    #expect(abs((sample?.stick.y ?? 9) - reading.vector.y) < 1e-12)
                }
            }
        }
    }
}
