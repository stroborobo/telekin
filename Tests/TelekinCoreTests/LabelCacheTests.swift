import Foundation
import Testing
@testable import TelekinCore

// A gamepad's names and symbols while it isn't connected: what its device described last, remembered in a cache
// file; without one, GameController's generic gamepad. The cache is never the settings file.

private let xbox = DeviceType(name: "Xbox One", family: .gamepad)
private let playStation = DeviceType(name: "DualSense", family: .gamepad)

private let xboxLabels = InputLabels([
    "Left Shoulder": InputLabel(name: "LB", symbol: "lb.rectangle.roundedbottom"),
    "Right Shoulder": InputLabel(name: "RB", symbol: "rb.rectangle.roundedbottom"),
    "Left Trigger": InputLabel(name: "LT", symbol: "lt.rectangle.roundedtop"),
    "Right Trigger": InputLabel(name: "RT", symbol: "rt.rectangle.roundedtop"),
])
private let crossLabels = InputLabels(["Button A": InputLabel(name: "Cross", symbol: "xmark.circle")])
private let genericLabels = InputLabels([
    "Left Shoulder": InputLabel(name: "L1", symbol: "l1.rectangle.roundedbottom"),
    "Right Shoulder": InputLabel(name: "R1", symbol: "r1.rectangle.roundedbottom"),
    "Left Trigger": InputLabel(name: "L2", symbol: "l2.rectangle.roundedtop"),
    "Right Trigger": InputLabel(name: "R2", symbol: "r2.rectangle.roundedtop"),
])

private func settings(_ type: DeviceType) -> DeviceSettings { DeviceSettings(deviceType: type, deadZonePercent: 15) }
private func cacheURL() throws -> URL { try temporaryDirectory().appendingPathComponent("Caches/Telekin/gamepad-labels.json") }

// MARK: the cache file

@Test func theCacheKeepsTheLabelsOfEveryGamepadType() throws {
    let file = LabelCacheFile(url: try cacheURL())
    try file.save([xbox: xboxLabels, playStation: crossLabels])
    #expect(file.load() == [xbox: xboxLabels, playStation: crossLabels])
}

@Test func aMissingCacheFileCountsAsEmpty() throws {
    #expect(LabelCacheFile(url: try cacheURL()).load().isEmpty)
}

@Test func anUnreadableCacheFileCountsAsEmptyAndTheNextWriteReplacesIt() throws {
    let url = try cacheURL()
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    for garbage in ["", "not json", #"{"version": 1}"#, #"{"version": 99, "gamepads": []}"#, #"{"version": 1, "gamepads": [1]}"#] {
        try Data(garbage.utf8).write(to: url)
        #expect(LabelCacheFile(url: url).load().isEmpty, "\(garbage)")
    }
    let file = LabelCacheFile(url: url)
    try file.save([xbox: xboxLabels])
    #expect(file.load() == [xbox: xboxLabels])
}

@Test func aJoyConHasNoEntryInTheCache() throws {
    let file = LabelCacheFile(url: try cacheURL())
    try file.save([DeviceType(name: "Joy-Con (R)"): xboxLabels, xbox: xboxLabels])
    #expect(file.load() == [xbox: xboxLabels])
}

@Test func theSameCacheIsTheSameBytes() throws {
    let a = LabelCacheFile(url: try cacheURL())
    let b = LabelCacheFile(url: try cacheURL())
    try a.save([xbox: xboxLabels, playStation: crossLabels])
    try b.save([playStation: crossLabels, xbox: xboxLabels])
    #expect(try Data(contentsOf: a.url) == Data(contentsOf: b.url))
}

@Test func theCacheIsNotTheSettingsFile() throws {
    let url = try cacheURL()
    #expect(url.lastPathComponent != "settings.json")
    let settingsURL = url.deletingLastPathComponent().appendingPathComponent("settings.json")
    try SettingsFile(url: settingsURL).save([settings(xbox)])
    try LabelCacheFile(url: url).save([xbox: xboxLabels])
    #expect(!(try String(contentsOf: settingsURL, encoding: .utf8)).contains("LB"))
}

// MARK: what is remembered

@Test func aGamepadsDescriptionIsRememberedWhenItDiffersFromTheRememberedOne() {
    var state = reduce(AppState(), .deviceConnected(xbox), now: t0).0
    let (described, outputs) = reduce(state, .inputsDescribed(xbox, xboxLabels), now: t0)
    #expect(outputs == [.rememberLabels([xbox: xboxLabels])])
    #expect(described.rememberedLabels == [xbox: xboxLabels])
    state = described
    // The same description again (a reconnect): nothing to write.
    #expect(reduce(state, .inputsDescribed(xbox, xboxLabels), now: t0).1.isEmpty)
    // A changed one replaces it, and the other types stay in what is written.
    state = reduce(state, .deviceConnected(playStation), now: t0).0
    state = reduce(state, .inputsDescribed(playStation, crossLabels), now: t0).0
    let (changed, changedOutputs) = reduce(state, .inputsDescribed(xbox, genericLabels), now: t0)
    #expect(changedOutputs == [.rememberLabels([xbox: genericLabels, playStation: crossLabels])])
    #expect(changed.rememberedLabels.count == 2)
}

@Test func aRememberedDescriptionThatEqualsTheDevicesIsNotWrittenAgain() {
    var state = AppState(settings: [settings(xbox)], rememberedLabels: [xbox: xboxLabels])
    state = reduce(state, .deviceConnected(xbox), now: t0).0
    #expect(reduce(state, .inputsDescribed(xbox, xboxLabels), now: t0).1.isEmpty)
}

@Test func aJoyConIsNeverRemembered() {
    let joyCon = DeviceType(name: "Joy-Con (R)")
    let state = reduce(AppState(), .deviceConnected(joyCon), now: t0).0
    let (next, outputs) = reduce(state, .inputsDescribed(joyCon, xboxLabels), now: t0)
    #expect(outputs.isEmpty)
    #expect(next.rememberedLabels.isEmpty)
}

// MARK: what is shown while it isn't connected

private func symbol(_ state: AppState, _ type: DeviceType, _ key: String) -> InputLabel? {
    state.known(type)?.runtime.label(of: .button(key))
}

@Test func aGamepadThatIsNotConnectedShowsWhatItsDeviceDescribedLast() {
    let state = AppState(settings: [settings(xbox), settings(playStation)], rememberedLabels: [xbox: xboxLabels])
    #expect(symbol(state, xbox, "Left Shoulder") == InputLabel(name: "LB", symbol: "lb.rectangle.roundedbottom"))
    #expect(state.known(xbox)?.connected == false)
    #expect(symbol(state, playStation, "Left Shoulder")?.symbol == nil, "nothing remembered, no generic one yet")
}

@Test func aTypeWithoutARememberedDescriptionShowsTheGenericGamepad() {
    var state = AppState(settings: [settings(xbox), settings(playStation)], rememberedLabels: [xbox: xboxLabels])
    state = reduce(state, .genericLabelsDescribed(genericLabels), now: t0).0
    #expect(symbol(state, playStation, "Left Shoulder") == InputLabel(name: "L1", symbol: "l1.rectangle.roundedbottom"))
    #expect(symbol(state, playStation, "Right Trigger") == InputLabel(name: "R2", symbol: "r2.rectangle.roundedtop"))
    // What is remembered wins over the generic one.
    #expect(symbol(state, xbox, "Left Shoulder")?.name == "LB")
    #expect(state.rememberedLabels == [xbox: xboxLabels], "the generic labels are not remembered")
}

@Test func theGenericLabelsAreNotWrittenAndDoNotTouchAConnectedOrJoyConType() {
    let joyCon = DeviceType(name: "Joy-Con (R)")
    var state = AppState(settings: [settings(joyCon), settings(xbox)])
    state = reduce(state, .deviceConnected(xbox), now: t0).0
    state = reduce(state, .inputsDescribed(xbox, xboxLabels), now: t0).0
    let (next, outputs) = reduce(state, .genericLabelsDescribed(genericLabels), now: t0)
    #expect(outputs.isEmpty)
    #expect(symbol(next, xbox, "Left Shoulder")?.name == "LB")
    #expect(next.known(joyCon)?.runtime.labels == InputLabels())
}

@Test func aDeviceThatConnectsReplacesTheGenericLabelsAndTheyStayAfterItDisconnects() {
    var state = AppState(settings: [settings(playStation)])
    state = reduce(state, .genericLabelsDescribed(genericLabels), now: t0).0
    state = reduce(state, .deviceConnected(playStation), now: t0).0
    state = reduce(state, .inputsDescribed(playStation, crossLabels), now: t0).0
    #expect(symbol(state, playStation, "Button A") == InputLabel(name: "Cross", symbol: "xmark.circle"))
    state = reduce(state, .deviceDisconnected(playStation), now: t0).0
    #expect(symbol(state, playStation, "Button A")?.name == "Cross")
    #expect(symbol(state, playStation, "Left Shoulder")?.symbol == nil, "the device's description replaced the generic one")
}

@Test func theGenericLabelsReachADetectedTypeThatConnectsLater() {
    var state = reduce(AppState(), .genericLabelsDescribed(genericLabels), now: t0).0
    state = reduce(state, .deviceConnected(xbox), now: t0).0
    // Connected, not yet described: the key, until the device describes itself (the adapter does it at once).
    #expect(symbol(state, xbox, "Left Shoulder")?.name == "Left Shoulder")
}

@Test func theLabelsNeverReachTheSettingsFile() throws {
    var state = AppState(settings: [settings(xbox)], rememberedLabels: [xbox: xboxLabels])
    state = reduce(state, .genericLabelsDescribed(genericLabels), now: t0).0
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    try SettingsFile(url: url).save(state.settings)
    let text = try String(contentsOf: url, encoding: .utf8)
    #expect(!text.contains("LB") && !text.contains("L1") && !text.contains("roundedbottom"))
}

// MARK: a remembered description is shown whole

@Test func aRememberedDescriptionShowsExactlyWhatItsDeviceShowsAndTheGenericOneIsNotMixedInKeyByKey() {
    // The device gave "Right Trigger" no symbol and said nothing about "Left Trigger".
    let remembered = InputLabels([
        "Left Shoulder": InputLabel(name: "LB", symbol: "lb.rectangle.roundedbottom"),
        "Right Trigger": InputLabel(name: "Right Trigger Button", symbol: nil),
    ])
    var state = AppState(settings: [settings(xbox)], rememberedLabels: [xbox: remembered])
    state = reduce(state, .genericLabelsDescribed(genericLabels), now: t0).0
    #expect(symbol(state, xbox, "Left Shoulder") == InputLabel(name: "LB", symbol: "lb.rectangle.roundedbottom"))
    #expect(symbol(state, xbox, "Right Trigger") == InputLabel(name: "Right Trigger Button", symbol: nil), "its name as text")
    #expect(symbol(state, xbox, "Left Trigger") == InputLabel(name: "Left Trigger", symbol: nil), "the key, not the generic L2")
    #expect(symbol(state, xbox, "Right Shoulder")?.symbol == nil, "not the generic R1")
}
