import Foundation

// Menus are values (R11): what a menu offers is described here; a view turns each item into a control and adds no
// title, condition or event of its own.

/// What a row's context menu item does. `event(for:newID:)` is the Core event of the items that are one.
public enum RowMenuAction: Equatable, Sendable {
    case recordController
    /// The row's keycaps become the key recorder: view state, no event.
    case recordKeyboard
    case setEnabled(Bool)
    case duplicate
    /// To an app (bundle identifier) or, with nil, to All Apps. A move or copy first checks for a conflict at the
    /// target (an alert), so it is no plain event.
    case move(to: String?)
    case copy(to: String?)
    case delete

    /// The event this item sends; nil for the items that are not a plain event. `newID` is the id of a duplicate.
    public func event(for id: UUID, newID: UUID) -> Event? {
        switch self {
        case .recordController: .startInputRecording(id)
        case let .setEnabled(enabled): .setMappingEnabled(id, enabled)
        case .duplicate: .duplicateMapping(id, newID: newID)
        case .delete: .removeMapping(id)
        case .recordKeyboard, .move, .copy: nil
        }
    }
}

public struct RowMenuItem: Equatable, Sendable {
    public let title: String
    public let enabled: Bool
    public let action: RowMenuAction
}

public enum RowMenuEntry: Equatable, Sendable {
    case item(RowMenuItem)
    case submenu(title: String, items: [RowMenuItem])
    case divider
}

/// The context menu of a row, in the order the spec lists it (UI `context_menu`).
public struct RowMenu: Equatable, Sendable {
    public let entries: [RowMenuEntry]
}

extension DeviceRuntime {
    /// The context menu of `row`. `apps` are the known apps in the order the lists show them. Move to and Copy to are
    /// left out while no app is known (All Apps would be the only target, where the row already is) and list All Apps,
    /// then the apps by shown name, without where the row is.
    public func rowMenu(for row: Mapping, apps: [KnownApp]) -> RowMenu {
        func item(_ title: String, _ action: RowMenuAction, enabled: Bool = true) -> RowMenuEntry {
            .item(RowMenuItem(title: title, enabled: enabled, action: action))
        }
        var entries = [
            item("Record Controller…", .recordController, enabled: connected),
            item("Record Keyboard…", .recordKeyboard, enabled: row.action?.effect == .keyCombo),
            item(row.enabled ? "Disable" : "Enable", .setEnabled(!row.enabled)),
            item("Duplicate", .duplicate),
        ]
        if !apps.isEmpty {
            let targets: [(id: String?, name: String)] = [(nil, "All Apps")] + apps.map { ($0.bundleID, $0.shownName()) }
            let there = targets.filter { $0.id != row.forApp }
            entries.append(.submenu(title: "Move to", items: there.map {
                RowMenuItem(title: $0.name, enabled: true, action: .move(to: $0.id))
            }))
            entries.append(.submenu(title: "Copy to", items: there.map {
                RowMenuItem(title: $0.name, enabled: true, action: .copy(to: $0.id))
            }))
        }
        entries.append(.divider)
        entries.append(item("Delete", .delete))
        return RowMenu(entries: entries)
    }
}
