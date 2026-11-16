import Foundation
import Testing
@testable import TelekinCore

// What the adapters used to decide or compute next to their framework calls: the gamepad's type from
// GameController's product category, the battery report of a gamepad, and the cursor kept on a display.

// MARK: the gamepad's type

@Test func aProductCategoryNamesAGamepadType() {
    #expect(DeviceType.gamepad(productCategory: "Xbox One") == DeviceType(name: "Xbox One", family: .gamepad))
    #expect(DeviceType.gamepad(productCategory: "DualSense")?.family == .gamepad)
    #expect(DeviceType.gamepad(productCategory: "")?.name == "")
}

@Test func aJoyConThatGameControllerAlsoListsIsNoGamepad() {
    #expect(DeviceType.gamepad(productCategory: "Joy-Con (L)") == nil)
    #expect(DeviceType.gamepad(productCategory: "Nintendo Switch Joy-Con (R)") == nil)
    #expect(DeviceType.gamepad(productCategory: "Switch Pro Controller") != nil)
}

// MARK: a gamepad's battery

private let xbox = DeviceType(name: "Xbox One", family: .gamepad)

@Test func theFirstBatteryLevelIsReportedAndTheSameLevelAgainIsNot() {
    var state = GamepadState()
    #expect(state.batteryLevel == nil)
    #expect(state.readBattery(60, type: xbox) == .batteryRead(xbox, level: 60))
    #expect(state.batteryLevel == 60)
    #expect(state.readBattery(60, type: xbox) == nil)
    #expect(state.readBattery(55, type: xbox) == .batteryRead(xbox, level: 55))
    #expect(state.readBattery(60, type: xbox) == .batteryRead(xbox, level: 60))
}

@Test func aBatteryLevelOutsideZeroToHundredIsClampedInTheEventAndRememberedAsRead() {
    var state = GamepadState()
    #expect(state.readBattery(130, type: xbox) == .batteryRead(xbox, level: 100))
    #expect(state.batteryLevel == 130)
    #expect(state.readBattery(130, type: xbox) == nil)
    #expect(state.readBattery(-4, type: xbox) == .batteryRead(xbox, level: 0))
    #expect(state.readBattery(0, type: xbox) == .batteryRead(xbox, level: 0), "0 differs from the remembered -4")
}

@Test func readingTheSticksAndButtonsKeepsTheBatteryLevel() {
    var state = GamepadState()
    _ = state.readBattery(40, type: xbox)
    var snapshot = GamepadSnapshot()
    snapshot.buttonA = true
    snapshot.leftStick = StickVector(x: 1, y: 0)
    let (next, _) = readGamepad(snapshot, type: xbox, state: state, deadZonePercent: 15)
    #expect(next.batteryLevel == 40)
}

// MARK: the cursor kept on a display

private let primary = Rect(x: 0, y: 0, width: 1440, height: 900)
private let secondary = Rect(x: 1440, y: -100, width: 1920, height: 1080)

@Test func aPointOnADisplayStaysWhereItIs() {
    #expect(keepOnADisplay(Point(x: 10, y: 10), from: Point(x: 0, y: 0), displays: [primary]) == Point(x: 10, y: 10))
    #expect(keepOnADisplay(Point(x: 1500, y: -50), from: Point(x: 0, y: 0), displays: [primary, secondary]) == Point(x: 1500, y: -50))
}

@Test func aPointOffEveryDisplayIsClampedToTheDisplayItCameFrom() {
    #expect(keepOnADisplay(Point(x: 1600, y: 300), from: Point(x: 1400, y: 300), displays: [primary]) == Point(x: 1439, y: 300))
    #expect(keepOnADisplay(Point(x: -30, y: 950), from: Point(x: 5, y: 880), displays: [primary]) == Point(x: 0, y: 899))
    // Between two displays that don't touch: the one it came from.
    let apart = Rect(x: 2000, y: 0, width: 800, height: 600)
    #expect(keepOnADisplay(Point(x: 1700, y: 100), from: Point(x: 1430, y: 100), displays: [primary, apart]) == Point(x: 1439, y: 100))
    #expect(keepOnADisplay(Point(x: 1700, y: 100), from: Point(x: 2010, y: 100), displays: [primary, apart]) == Point(x: 2000, y: 100))
}

@Test func theEdgesOfADisplayBelongToItOnTheLeftAndTopOnly() {
    #expect(keepOnADisplay(Point(x: 0, y: 0), from: Point(x: 5, y: 5), displays: [primary]) == Point(x: 0, y: 0))
    #expect(keepOnADisplay(Point(x: 1440, y: 10), from: Point(x: 5, y: 5), displays: [primary]) == Point(x: 1439, y: 10))
    #expect(keepOnADisplay(Point(x: 10, y: 900), from: Point(x: 5, y: 5), displays: [primary]) == Point(x: 10, y: 899))
}

@Test func aSourceOffEveryDisplayFallsBackToTheFirstOneAndNoDisplayAtAllKeepsTheSource() {
    #expect(keepOnADisplay(Point(x: 5000, y: 5000), from: Point(x: -500, y: -500), displays: [primary, secondary]) == Point(x: 1439, y: 899))
    #expect(keepOnADisplay(Point(x: 5, y: 5), from: Point(x: 7, y: 8), displays: []) == Point(x: 7, y: 8))
}
