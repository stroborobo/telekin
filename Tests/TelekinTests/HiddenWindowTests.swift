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

/// R8: a closed Settings window hears of nothing, however many events arrive.
@Test func aHiddenWindowIsToldOfNoChange() throws {
    let store = try makeStore()
    for i in 0..<50 {
        store.send(.openAtLoginReported(i % 2 == 0))
        store.send(.frontAppChanged("app\(i)"))
    }
    store.setRunningApps([finder])
    #expect(store.viewNotifications == 0)
}

/// R8: opening tells the views once; they read the current state and the apps read just then.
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
    store.setRunningApps([finder])
    #expect(store.viewNotifications == before)
}
