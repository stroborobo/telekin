import Foundation
import Testing
import TelekinCore
@testable import Telekin

private func makeStore() throws -> Store {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return Store(file: SettingsFile(url: dir.appendingPathComponent("settings.json")),
                 labelCache: LabelCacheFile(url: dir.appendingPathComponent("labels.json")), ownBundleID: nil)
}

private let finder = RunningApp(bundleID: "com.apple.finder", name: "Finder")

/// A closed Settings window hears of nothing, however many events arrive.
@Test func aHiddenWindowIsToldOfNoChange() throws {
    let store = try makeStore()
    for i in 0..<50 {
        store.send(.openAtLoginReported(i % 2 == 0))
        store.send(.frontAppChanged("app\(i)"))
    }
    store.setRunningApps([finder], directory: .none)
    #expect(store.viewNotifications == 0)
}

/// Opening tells the views once; they read the current state and the apps read just then.
@Test func openingTellsTheViewsOnceAndCarriesTheCurrentValues() throws {
    let store = try makeStore()
    store.send(.frontAppChanged("one"))
    store.setSettingsShown(true, runningApps: [finder])
    #expect(store.viewNotifications == 1)
    #expect(store.runningApps == [finder])
    store.send(.frontAppChanged("two"))
    #expect(store.viewNotifications > 1)
}

@Test func closingSilencesTheViewsAgain() throws {
    let store = try makeStore()
    store.setSettingsShown(true, runningApps: [])
    store.setSettingsShown(false, runningApps: [])
    let before = store.viewNotifications
    store.send(.frontAppChanged("x"))
    store.setRunningApps([finder], directory: .none)
    #expect(store.viewNotifications == before)
}

private let pad = DeviceType(name: "Joy-Con (R)")

/// A shown store with a connected device that has one mapped button and one mapped stick direction.
private func shownStoreWithMappings() throws -> Store {
    let store = try makeStore()
    store.send(.deviceConnected(pad))
    let a = UUID(), up = UUID()
    store.send(.addMapping(pad, id: a))
    store.send(.setChain(a, modifiers: [], input: .button("A")))
    store.send(.assignAction(a, Action(effect: .keyCombo, keys: KeyCombo(modifiers: [], key: "F5"))))
    store.send(.addMapping(pad, id: up))
    store.send(.setChain(up, modifiers: [], input: .stick(.up)))
    store.send(.assignAction(up, Action(effect: .keyCombo, keys: KeyCombo(modifiers: [], key: "F6"))))
    store.setSettingsShown(true, runningApps: [])
    return store
}

/// With Settings open, live input tells the views nothing.
@Test func liveInputWhileSettingsIsOpenTellsTheViewsNothing() throws {
    let store = try shownStoreWithMappings()
    let before = store.viewNotifications
    let inputs: [Input] = [.button("A"), .button("B"), .stick(.up), .stick(.left), .button("ZR")]
    for i in 0..<200 {
        let input = inputs[i / 2 % inputs.count]
        store.send(i % 2 == 0 ? .inputPressed(pad, input) : .inputReleased(pad, input))
    }
    #expect(store.viewNotifications == before)
}

/// A running input recording shows live input, so a press notifies.
@Test func aPressDuringAnInputRecordingNotifiesTheViews() throws {
    let store = try shownStoreWithMappings()
    let startNotifications = store.viewNotifications
    store.send(.plusPressed(pad, id: UUID()))
    #expect(store.state.recording != nil)
    #expect(store.viewNotifications > startNotifications, "the start notifies")
    let before = store.viewNotifications
    store.send(.inputPressed(pad, .button("X")))
    #expect(store.viewNotifications > before)
    let beforeEnd = store.viewNotifications
    store.send(.cancelInputRecording(.button))
    #expect(store.state.recording == nil)
    #expect(store.viewNotifications > beforeEnd, "the end notifies")
}

private let rightJoyCon = DeviceType(name: "Joy-Con (R)")

/// A "could not be saved" message goes away once a later save works.
@Test func theSaveErrorIsClearedByALaterSuccessfulSave() throws {
    let parent = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: parent.path) }
    let folder = parent.appendingPathComponent("Telekin")
    let store = Store(file: SettingsFile(url: folder.appendingPathComponent("settings.json")),
                      labelCache: LabelCacheFile(url: parent.appendingPathComponent("labels.json")), ownBundleID: nil)
    store.send(.deviceConnected(rightJoyCon))
    try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: parent.path)

    store.send(.addMapping(rightJoyCon, id: UUID()))
    #expect(store.storageError?.hasPrefix("Settings could not be saved") == true)

    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: parent.path)
    store.send(.addMapping(rightJoyCon, id: UUID()))
    #expect(store.storageError == nil)
    #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("settings.json").path))
}

/// A settings file that exists but can't be read, and can't be moved aside either, is never saved over.
@Test func anUnreadableSettingsFileIsNotSavedOver() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent("settings.json")
    let original = #"{"version": 4, "apps": [], "devices": []}"#
    try Data(original.utf8).write(to: url)
    try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
    try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
    defer {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
    }
    let store = Store(file: SettingsFile(url: url), labelCache: LabelCacheFile(url: directory.appendingPathComponent("labels.json")),
                      ownBundleID: nil)
    #expect(store.storageError != nil)

    // Even with the folder writable again, nothing is written while the file is the unread original.
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
    store.send(.deviceConnected(rightJoyCon))
    store.send(.addMapping(rightJoyCon, id: UUID()))

    try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
    #expect(try String(contentsOf: url, encoding: .utf8) == original)
}
