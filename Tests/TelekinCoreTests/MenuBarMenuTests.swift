import Foundation
import Testing
@testable import TelekinCore

// The menu bar menu as the Core describes it (spec 1.8.2, R11): the grant warning sits on top only while the
// permission is missing.

private func lines(_ menu: MenuBarMenu) -> [String] {
    menu.entries.map { entry in
        switch entry {
        case let .item(item): item.title
        case .divider: "---"
        }
    }
}

@Test func withThePermissionTheMenuIsSettingsAboutAndQuit() {
    #expect(lines(MenuBarMenu.make(permissionGranted: true)) == ["Settings…", "About Telekin", "---", "Quit Telekin"])
}

@Test func withoutThePermissionAWarningEntryComesFirst() {
    let menu = MenuBarMenu.make(permissionGranted: false)
    #expect(lines(menu) == ["Telekin can't send keys – Grant Permission…", "Settings…", "About Telekin", "---", "Quit Telekin"])
    guard case let .item(first) = menu.entries[0] else { Issue.record("no item"); return }
    #expect(first.action == .grant)
}

@Test func onlyGrantIsACoreEventTheOthersAreShellSteps() {
    #expect(MenuBarAction.grant.event == .grantAccessRequested)
    #expect(MenuBarAction.settings.event == nil)
    #expect(MenuBarAction.about.event == nil)
    #expect(MenuBarAction.quit.event == nil)
}
