import Foundation
import Testing
@testable import TelekinCore

// The menus around apps as the Core describes them (spec 1.8.2, R11): the scope bar's app context menu, its » and +
// menus, and the toolbar's ⋯ menu.

private let teams = KnownApp(bundleID: "com.microsoft.teams", name: "Microsoft Teams")
private let mail = KnownApp(bundleID: "com.apple.mail", name: "Mail")

@Test func anAppsContextMenuRemovesItUnderItsShownName() {
    #expect(AppMenu.appContext(teams) == [AppMenuItem(title: "Remove “Teams”…", enabled: true, action: .removeApp("com.microsoft.teams"))])
}

@Test func theMoreMenuRemovesTheDeviceWhenConfiguredAndTheAppWhenOneIsShown() {
    let both = AppMenu.more(deviceConfigured: true, app: teams)
    #expect(both.items.map(\.title) == ["Remove Device…", "Remove “Teams”…"])
    #expect(both.items.map(\.action) == [.removeDevice, .removeApp("com.microsoft.teams")])
    #expect(both.items.allSatisfy { $0.enabled })
    #expect(both.enabled)
}

@Test func theMoreMenuGreysRemoveDeviceForAnUnconfiguredTypeAndIsOffWithNothingToRemove() {
    let appOnly = AppMenu.more(deviceConfigured: false, app: mail)
    #expect(appOnly.items.map(\.enabled) == [false, true])
    #expect(appOnly.enabled)
    let none = AppMenu.more(deviceConfigured: false, app: nil)
    #expect(none.items.map(\.title) == ["Remove Device…"])
    #expect(!none.enabled)
    #expect(AppMenu.more(deviceConfigured: true, app: nil).enabled)
}

@Test func theOverflowMenuListsTheHiddenAppsWithTheirCountsWhenThereAreAny() {
    let menu = AppMenu.overflow(hidden: [teams, mail], counts: ["com.microsoft.teams": 3])
    #expect(menu.map(\.title) == ["Teams  3", "Mail"])
    #expect(menu.map(\.action) == [.select("com.microsoft.teams"), .select("com.apple.mail")])
}

@Test func theAddMenuListsTheRunningAppsOrSaysThereAreNone() {
    let running = [RunningApp(bundleID: "com.apple.Notes", name: "Notes")]
    let some = AppMenu.add(addable: running)
    #expect(some.emptyTitle == nil)
    #expect(some.items == [AppMenuItem(title: "Notes", enabled: true, action: .add("com.apple.Notes"))])
    let none = AppMenu.add(addable: [])
    #expect(none.emptyTitle == "No Other Apps Running")
    #expect(none.items.isEmpty)
}

@Test func everyAddItemNamesItsAppByBundleIdentifierSoTitleAndAppNeverDependOnPosition() {
    let running = [RunningApp(bundleID: "com.example.b", name: "Beta"), RunningApp(bundleID: "com.example.a", name: "Alpha"),
                   RunningApp(bundleID: "com.example.same1", name: "Same"), RunningApp(bundleID: "com.example.same2", name: "Same")]
    for item in AppMenu.add(addable: running).items {
        guard case let .add(id) = item.action else { Issue.record("not an add action"); continue }
        #expect(running.first { $0.bundleID == id }?.name == item.title)
    }
    #expect(Set(AppMenu.add(addable: running).items.map(\.action)).count == running.count)
}

@Test func theContextMenuActionCarriesTheAppItRemoves() {
    #expect(AppMenu.appContext(mail).map(\.action) == [.removeApp(mail.bundleID)])
}
