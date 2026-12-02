import Foundation
import Testing
@testable import TelekinCore

// The row's context menu as the Core describes it (spec 1.8.1, R11): titles, order, enabled state and the event of
// every item; the view renders this and decides nothing.

private let mail = KnownApp(bundleID: "com.apple.mail", name: "Mail")
private let notes = KnownApp(bundleID: "com.apple.Notes", name: "Notes")
private let teams = KnownApp(bundleID: "com.microsoft.teams", name: "Microsoft Teams")

private func runtime(connected: Bool) -> DeviceRuntime {
    var runtime = DeviceRuntime(deviceType: joyConR)
    runtime.connectedCount = connected ? 1 : 0
    return runtime
}

/// One line per entry: "title", "title ✗" when disabled, "title ▸ a, b" for a submenu, "---" for a divider.
private func lines(_ menu: RowMenu) -> [String] {
    menu.entries.map { entry in
        switch entry {
        case let .item(item): item.title + (item.enabled ? "" : " ✗")
        case let .submenu(title, items): title + " ▸ " + items.map(\.title).joined(separator: ", ")
        case .divider: "---"
        }
    }
}

@Test func theMenuOfARowListsItsItemsInTheSpecsOrder() {
    let row = mapping([], .button("A"), key("F12"))
    #expect(lines(runtime(connected: true).rowMenu(for: row, apps: [])) == [
        "Record Controller…", "Record Keyboard…", "Disable", "Duplicate", "---", "Delete",
    ])
}

@Test func moveToAndCopyToListAllAppsThenTheAppsByShownNameWithoutWhereTheRowIs() {
    let general = mapping([], .button("A"), key("F12"))
    let menu = runtime(connected: true).rowMenu(for: general, apps: [mail, notes, teams])
    #expect(lines(menu) == [
        "Record Controller…", "Record Keyboard…", "Disable", "Duplicate",
        "Move to ▸ Mail, Notes, Teams", "Copy to ▸ Mail, Notes, Teams", "---", "Delete",
    ])
    var inMail = general
    inMail.forApp = mail.bundleID
    #expect(lines(runtime(connected: true).rowMenu(for: inMail, apps: [mail, notes]))
            .filter { $0.contains("▸") } == ["Move to ▸ All Apps, Notes", "Copy to ▸ All Apps, Notes"])
}

@Test func theTargetsCarryTheBundleIdentifierSoTwoAppsWithTheSameNameBothShow() {
    let first = KnownApp(bundleID: "com.example.one", name: "Same")
    let second = KnownApp(bundleID: "com.example.two", name: "Same")
    let menu = runtime(connected: true).rowMenu(for: mapping([], .button("A"), key("F12")), apps: [first, second])
    guard case let .submenu(_, items) = menu.entries[4] else { Issue.record("no Move to"); return }
    #expect(items.map(\.title) == ["Same", "Same"])
    #expect(items.map(\.action) == [.move(to: "com.example.one"), .move(to: "com.example.two")])
}

@Test func theGeneralRowsOwnTargetsAreAllAppsOmittedAndEveryApp() {
    let general = mapping([], .button("A"), key("F12"))
    let menu = runtime(connected: true).rowMenu(for: general, apps: [mail])
    guard case let .submenu(_, move) = menu.entries[4], case let .submenu(_, copy) = menu.entries[5] else {
        Issue.record("no submenus"); return
    }
    #expect(move.map(\.action) == [.move(to: mail.bundleID)])
    #expect(copy.map(\.action) == [.copy(to: mail.bundleID)])
}

@Test func recordControllerNeedsAConnectedDeviceAndRecordKeyboardAKeyCombination() {
    let keys = mapping([], .button("A"), key("F12"))
    let click = mapping([], .button("A"), Action(effect: .leftClick, keys: nil))
    let empty = mapping([], .button("A"), nil)
    #expect(lines(runtime(connected: true).rowMenu(for: keys, apps: [])).prefix(2) == ["Record Controller…", "Record Keyboard…"])
    #expect(lines(runtime(connected: false).rowMenu(for: keys, apps: [])).prefix(2) == ["Record Controller… ✗", "Record Keyboard…"])
    #expect(lines(runtime(connected: true).rowMenu(for: click, apps: [])).prefix(2) == ["Record Controller…", "Record Keyboard… ✗"])
    #expect(lines(runtime(connected: true).rowMenu(for: empty, apps: [])).prefix(2) == ["Record Controller…", "Record Keyboard… ✗"])
}

@Test func theEnableItemFollowsTheRowsState() {
    let on = mapping([], .button("A"), key("F12"))
    let off = mapping([], .button("A"), key("F12"), enabled: false)
    #expect(lines(runtime(connected: true).rowMenu(for: on, apps: []))[2] == "Disable")
    #expect(lines(runtime(connected: true).rowMenu(for: off, apps: []))[2] == "Enable")
    guard case let .item(item) = runtime(connected: true).rowMenu(for: off, apps: []).entries[2] else { return }
    #expect(item.action == .setEnabled(true))
}

@Test func everyItemNamesItsEventAndTheOnesThatAreNotPlainEventsNameNone() {
    let row = mapping([], .button("A"), key("F12"))
    let new = UUID()
    #expect(RowMenuAction.recordController.event(for: row.id, newID: new) == .startInputRecording(row.id))
    #expect(RowMenuAction.setEnabled(false).event(for: row.id, newID: new) == .setMappingEnabled(row.id, false))
    #expect(RowMenuAction.duplicate.event(for: row.id, newID: new) == .duplicateMapping(row.id, newID: new))
    #expect(RowMenuAction.delete.event(for: row.id, newID: new) == .removeMapping(row.id))
    // The key recorder is view state; a move or copy goes through the conflict alert first.
    #expect(RowMenuAction.recordKeyboard.event(for: row.id, newID: new) == nil)
    #expect(RowMenuAction.move(to: nil).event(for: row.id, newID: new) == nil)
    #expect(RowMenuAction.copy(to: "x").event(for: row.id, newID: new) == nil)
}
