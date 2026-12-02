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

// MARK: key menu

/// The keys the current keyboard layout types, as the app shell reads them (the Core does not read the system).
public struct LayoutKeys: Equatable, Sendable {
    public let letters: [String]
    public let digits: [String]
    public let punctuation: [String]

    public init(letters: [String], digits: [String], punctuation: [String]) {
        self.letters = letters
        self.digits = digits
        self.punctuation = punctuation
    }
}

public struct KeyMenuItem: Equatable, Sendable {
    /// Both the title and what `AssignAction` takes as `KeyCombo.key`.
    public let key: String
    public let selected: Bool
}

/// A submenu of the key section. `parts` are shown one above the other with a divider between them.
public struct KeyMenuGroup: Equatable, Sendable {
    public let title: String
    public let parts: [[KeyMenuItem]]
}

/// The menu behind the key keycap: the record item, then the key in groups (UI `key_menu`).
public struct KeyMenu: Equatable, Sendable {
    public let recordTitle: String
    public let sectionTitle: String
    public let groups: [KeyMenuGroup]

    /// `current` gets the checkmark.
    public static func make(current: KeyCombo?, layout: LayoutKeys) -> KeyMenu {
        func part(_ keys: [String]) -> [KeyMenuItem] { keys.map { KeyMenuItem(key: $0, selected: $0 == current?.key) } }
        func group(_ title: String, _ parts: [[String]]) -> KeyMenuGroup { KeyMenuGroup(title: title, parts: parts.map(part)) }
        return KeyMenu(recordTitle: "Record Keyboard…", sectionTitle: "Key", groups: [
            group("Letters and Digits", [layout.letters, layout.digits]),
            group("Punctuation", [layout.punctuation]),
            group("Function Keys", [KeyCatalogue.functionKeys.map(\.name)]),
            group("Special Keys", [KeyCatalogue.specialKeys.map(\.name)]),
            group("Navigation", [KeyCatalogue.navigationKeys.map(\.name)]),
        ])
    }
}

// MARK: effect menu

public func effectLabel(_ effect: Effect) -> String {
    switch effect {
    case .keyCombo: "Key Combination"
    case .missionControl: "Mission Control"
    case .leftClick: "Left Click"
    case .rightClick: "Right Click"
    case .middleClick: "Middle Click"
    case .mouseMove: "Move Mouse"
    case .scroll: "Scroll"
    case .ignore: "Ignore"
    }
}

public func effectSymbol(_ effect: Effect) -> String {
    switch effect {
    case .keyCombo: "keyboard"
    case .missionControl: "rectangle.3.group"
    case .leftClick: "cursorarrow.click"
    case .rightClick: "cursorarrow.click.2"
    case .middleClick: "cursorarrow.click"
    case .mouseMove: "arrow.up.and.down.and.arrow.left.and.right"
    case .scroll: "arrow.up.and.down"
    case .ignore: "nosign"
    }
}

public struct EffectMenuItem: Equatable, Sendable {
    public let effect: Effect
    public let title: String
    public let symbol: String
    public let selected: Bool
}

public enum EffectMenuEntry: Equatable, Sendable {
    case item(EffectMenuItem)
    case section(title: String, items: [EffectMenuItem])
    case divider
}

/// The menu behind the action button. Incompatible effects stay selectable (the row shows "invalid").
public struct EffectMenu: Equatable, Sendable {
    public let entries: [EffectMenuEntry]

    /// `current` gets the checkmark. Ignore is offered in an app's scope, and under All Apps to a row that has it.
    public static func make(current: Effect?, inApp: Bool) -> EffectMenu {
        func item(_ effect: Effect) -> EffectMenuItem {
            EffectMenuItem(effect: effect, title: effectLabel(effect), symbol: effectSymbol(effect), selected: effect == current)
        }
        var entries: [EffectMenuEntry] = [Effect.keyCombo, .missionControl, .leftClick, .rightClick, .middleClick].map { .item(item($0)) }
        entries.append(.divider)
        entries.append(.section(title: "Free Stick Only", items: [Effect.mouseMove, .scroll].map(item)))
        if offersIgnore(inApp: inApp, current: current) {
            entries.append(.divider)
            entries.append(.item(item(.ignore)))
        }
        return EffectMenu(entries: entries)
    }
}

// MARK: modifier keycap menu

public struct ModifierMenuItem: Equatable, Sendable {
    public let modifier: KeyModifier
    /// "Command ⌘".
    public let title: String
    public let selected: Bool
}

/// The menu behind a modifier keycap or the dashed "add modifier" keycap: change the modifier, or remove it.
public struct ModifierMenu: Equatable, Sendable {
    public let sectionTitle: String
    public let items: [ModifierMenuItem]
    /// "Remove" when opened from a modifier keycap; the event is the caller's.
    public let removeTitle: String?

    /// The modifiers already in the combination (`taken`) are left out, except `current`, which gets the checkmark.
    public static func make(current: KeyModifier?, taken: Set<KeyModifier>, offersRemove: Bool) -> ModifierMenu {
        let names: [KeyModifier: String] = [.command: "Command", .option: "Option", .control: "Control", .shift: "Shift", .function: "fn"]
        let items = [KeyModifier.command, .option, .control, .shift, .function]
            .filter { $0 == current || !taken.contains($0) }
            .map { ModifierMenuItem(modifier: $0, title: "\(names[$0]!) \($0.symbol)", selected: $0 == current) }
        return ModifierMenu(sectionTitle: "Modifier", items: items, removeTitle: offersRemove ? "Remove" : nil)
    }
}

// MARK: menu bar menu

/// What a menu bar menu item does. Only `grant` is a Core event; the others are steps of the app shell (open the
/// window, the About panel, terminate).
public enum MenuBarAction: Equatable, Sendable {
    case grant, settings, about, quit

    public var event: Event? { self == .grant ? .grantAccessRequested : nil }
}

public struct MenuBarItem: Equatable, Sendable {
    public let title: String
    public let action: MenuBarAction
}

public enum MenuBarEntry: Equatable, Sendable {
    case item(MenuBarItem)
    case divider
}

/// The menu of the menu bar item: Settings, About, Quit; without the permission a warning entry sits on top.
public struct MenuBarMenu: Equatable, Sendable {
    public let entries: [MenuBarEntry]

    public static func make(permissionGranted: Bool) -> MenuBarMenu {
        func item(_ title: String, _ action: MenuBarAction) -> MenuBarEntry { .item(MenuBarItem(title: title, action: action)) }
        return MenuBarMenu(entries:
            (permissionGranted ? [] : [item("Telekin can't send keys – Grant Permission…", .grant)])
            + [item("Settings…", .settings), item("About Telekin", .about), .divider, item("Quit Telekin", .quit)])
    }
}

// MARK: app menus

/// What an item of an app menu does. The Core names it; the window does it (the removal asks first, an added app
/// takes its name and games category from the running app, a selected app is the shown scope).
public enum AppMenuAction: Hashable, Sendable {
    case removeApp(String)
    case removeDevice
    case select(String)
    case add(String)
}

public struct AppMenuItem: Equatable, Sendable {
    public let title: String
    public let enabled: Bool
    public let action: AppMenuAction
}

/// The scope bar's menus (an app's context menu, » and +) and the toolbar's ⋯ menu.
public enum AppMenu {
    public static func appContext(_ app: KnownApp) -> [AppMenuItem] { [removeApp(app)] }

    /// `enabled` is false when there is nothing to remove (no configured device type, no app shown).
    public static func more(deviceConfigured: Bool, app: KnownApp?) -> (items: [AppMenuItem], enabled: Bool) {
        let items = [AppMenuItem(title: "Remove Device…", enabled: deviceConfigured, action: .removeDevice)]
            + (app.map { [removeApp($0)] } ?? [])
        return (items, items.contains { $0.enabled })
    }

    /// The apps that don't fit the bar, each with its mapping count when it has any.
    public static func overflow(hidden: [KnownApp], counts: [String: Int]) -> [AppMenuItem] {
        hidden.map { app in
            let count = counts[app.bundleID] ?? 0
            return AppMenuItem(title: count > 0 ? "\(app.shownName())  \(count)" : app.shownName(), enabled: true,
                               action: .select(app.bundleID))
        }
    }

    /// The running apps that can be added; `emptyTitle` is the line shown when there are none.
    public static func add(addable: [RunningApp]) -> (emptyTitle: String?, items: [AppMenuItem]) {
        (addable.isEmpty ? "No Other Apps Running" : nil,
         addable.map { AppMenuItem(title: $0.name, enabled: true, action: .add($0.bundleID)) })
    }

    private static func removeApp(_ app: KnownApp) -> AppMenuItem {
        AppMenuItem(title: "Remove “\(app.shownName())”…", enabled: true, action: .removeApp(app.bundleID))
    }
}
