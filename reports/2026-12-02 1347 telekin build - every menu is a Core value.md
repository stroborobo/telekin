---
type: report
description: "No change a user notices: the effect, modifier, menu bar, scope bar and toolbar menus are now described by the Core like the other menus (R11), and the views only render them."
created: 2026-12-02T13:47:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 215f25ec23cfd4bf625a114cf1109700ad0330c3
agent: claude/claude-sonnet-5-5
---

# Result

R11 of spec 1.8.2 covers every menu; after 1.8.1 (row context menu, input menu, key menu) the remaining ones are Core values too. App version 1.8.2; 562 core and 29 shell tests, `make check` and `make app` pass. Follow-up to `reports/2026-12-02 1318 telekin build - menus are Core values.md`; the spec answers that report's question: the effect and modifier menu count.

- `Sources/TelekinCore/Menus.swift`: `EffectMenu.make(current:inApp:)` (`effectLabel` / `effectSymbol` moved here from the views), `ModifierMenu.make(current:taken:offersRemove:)`, `MenuBarMenu.make(permissionGranted:)` with `MenuBarAction` (`grant` is `.grantAccessRequested`; Settings, About, Quit are shell steps), `AppMenu` (`appContext`, `more`, `overflow`, `add`) with `AppMenuAction`.
- Views render only: `EffectMenuItems`, `ModifierMenuItems`, `StatusMenu` (builds its `NSMenu` from the description, rebuilt in `show(permissionGranted:)`), `ScopeBar` (app context menu, », +), `SettingsView` (toolbar ⋯ menu).
- A grep for `Button("`, `Menu("`, `Section("`, `NSMenuItem(title:` in `Sources/Telekin/UI` finds no menu item any more, only buttons of dialogs, banners, the sidebar and the toolbar's Add Mapping.
- Tests added: `EffectMenuTests` (5), `ModifierMenuTests` (2), `MenuBarMenuTests` (3), `AppMenuTests` (5). Version, README and `docs/DECISIONS.md` updated.
- Not looked at on screen. For Bo's list: the menu bar menu (with and without the permission), the action button's menu in All Apps and in an app (Ignore), a modifier keycap menu with Remove, the scope bar's », +, an app tab's right-click menu, the toolbar ⋯ menu.

# Spec proposals

None.

# Questions

None.

# Worth checking

- "The menu bar menu wherever it decides something": read as the grant warning entry (a condition) and the titles; Settings, About and Quit decide nothing and are shell steps (`MenuBarAction.event` is nil for them).
- The app menus' actions that need a window step (confirmation dialog, adding with the running app's game flag, switching the scope) are named by `AppMenuAction` and done by the view; they are not Core events.
- `StatusMenu` now rebuilds its menu when the permission state changes instead of hiding one entry; the item's behaviour is the same.
