import Foundation
import Testing
@testable import TelekinCore

func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@Test func configuredDevicesSurviveARoundTripDetectedOnesDont() throws {
    var state = connected([zrA, zrAlone])
    state.devices[0].deadZonePercent = 20
    state.devices[0].held = [.button("ZR")]
    state.devices.append(KnownDeviceType(deviceType: DeviceType(name: "Joy-Con (L)"), deadZonePercent: 15))
    state.devices[1].connectedCount = 1

    let file = SettingsFile(url: try temporaryDirectory().appendingPathComponent("settings.json"))
    try file.save(state)
    let loaded = file.load()

    #expect(loaded.error == nil)
    #expect(loaded.devices.count == 1)
    #expect(loaded.devices[0].deviceType == joyConR)
    #expect(loaded.devices[0].configured)
    #expect(loaded.devices[0].connectedCount == 0)
    #expect(loaded.devices[0].held.isEmpty)
    #expect(loaded.devices[0].deadZonePercent == 20)
    #expect(loaded.devices[0].mappings == [zrA, zrAlone])
}

@Test func aMissingFileIsAnEmptyStart() throws {
    let file = SettingsFile(url: try temporaryDirectory().appendingPathComponent("settings.json"))
    let loaded = file.load()
    #expect(loaded.devices.isEmpty)
    #expect(loaded.error == nil)
}

@Test func aBrokenFileIsMovedAsideNotOverwritten() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data("{ not json".utf8).write(to: url)

    let loaded = SettingsFile(url: url).load()

    #expect(loaded.devices.isEmpty)
    let moved = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        .filter { $0.hasPrefix("settings.broken-") }
    #expect(moved.count == 1)
    #expect(loaded.error?.contains(moved[0]) == true)
    #expect(!FileManager.default.fileExists(atPath: url.path))
}

@Test func anUnknownFieldIsAnError() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    try Data(#"{"version": 1, "devices": [], "extra": true}"#.utf8).write(to: url)
    #expect(SettingsFile(url: url).load().error != nil)
}

@Test func theStickModeSurvivesARoundTrip() throws {
    var state = connected([zrA])
    state.devices[0].stickMode = .simple
    let file = SettingsFile(url: try temporaryDirectory().appendingPathComponent("settings.json"))
    try file.save(state)
    #expect(file.load().devices[0].stickMode == .simple)
}

@Test func aFileWithoutAStickModeLoadsAsPrecise() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let json = #"{"version": 1, "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "mappings": []}]}"#
    try Data(json.utf8).write(to: url)
    let loaded = SettingsFile(url: url).load()
    #expect(loaded.error == nil)
    #expect(loaded.devices[0].stickMode == .precise)
}

@Test func theFullModeLingerIsTwoMinutes() {
    #expect(Config.standard.fullModeLinger == 120)
}
