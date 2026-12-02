# Implementation Plan: Telekin 1.8.2, every menu is a Core value (R11 widened)

Snapshot: spec 1.8.2, source commit `215f25ec23cfd4bf625a114cf1109700ad0330c3` (was 1.8.1, `0b5e87d`). The only change:
R11 now covers every menu the app shows: also the effect menu, the modifier keycap menu and the menu bar menu "wherever
it decides something". 1.8.1 built the row context menu, input menu and key menu (`Sources/TelekinCore/Menus.swift`,
`InputMenu.swift`); that run's open question (do the effect and modifier menu count) is answered: yes.

## Menus still built in views

| Menu | Where | Decides |
|---|---|---|
| effect menu | `Menus.swift` `EffectMenuItems`, `effectLabel`/`effectSymbol` | titles, symbols, the Ignore condition (`offersIgnore`), checkmark |
| modifier keycap menu | `KeyMenu.swift` `ModifierMenuItems` | which modifiers are offered, titles, checkmark, Remove |
| menu bar menu | `StatusMenu.swift` (AppKit `NSMenu`) | titles, the warning entry only without the permission |
| scope bar: app context menu, » menu, + menu | `ScopeBar.swift` | Remove title, overflow titles with counts, "No Other Apps Running" |
| toolbar ⋯ menu | `SettingsView.swift` | Remove Device… (enabled when configured), Remove "app"… (only with an app scope), whole menu disabled when both are absent |

## Design (all in `Sources/TelekinCore/Menus.swift`, one pure function each, Foundation only)

- `EffectMenu.make(current:inApp:)`: entries `item(EffectMenuItem(effect, title, symbol, selected))`, `section(title,
  items)`, `divider`. `effectLabel` / `effectSymbol` move into the Core (they were view code used for titles).
- `ModifierMenu.make(current:taken:offersRemove:)`: section title "Modifier", items (modifier, title, selected) without
  the taken ones except the current, `removeTitle`.
- `MenuBarMenu.make(permissionGranted:)` (not `StatusMenu`, the view class has that name): entries with a `MenuBarAction`
  (`grant`, `settings`, `about`, `quit`) and separators; the grant warning only without the permission. `grant.event` is
  `.grantAccessRequested`; the others are shell actions (no Core event). `StatusMenu` rebuilds its `NSMenu` from it.
- `AppMenu`: `appContext(app)`, `more(deviceConfigured:app:)`, `overflow(hidden:counts:)`, `add(addable:)` as items with
  `AppMenuAction` (`removeApp(id)`, `removeDevice`, `select(id)`, `add(id)`). Removal and add stay view/shell steps
  (confirmation dialog, `addKnownApp` with the running app's name and game flag): the action names which, the view does it.
- Views loop and render; they add no title, condition or event.

## Tasks

- T1 Effect menu. T2 Modifier menu. T3 Menu bar menu. T4 Scope bar and toolbar menus. Each test-first, one commit.
- Checkpoint: `make test`, `make check`, `make app`; grep for string-literal `Button("`/`Menu("`/`NSMenuItem(title:` in
  menu views finds only the ones not in a menu.
- T5 Version 1.8.2, README, DECISIONS, report.

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| `StatusMenu` rebuild changes the menu bar item (it is hidden-at-start, rebuilt on permission change) | Low | rebuild only inside `show(permissionGranted:)`; build of the app; Bo's list gets the menu bar menu |
| Menus not shown on screen here | Low | Core tests pin titles, order, enabled states; list on Bo's test list |

## Simplifications from planning

None.

## Open Questions

- "the menu bar menu wherever it decides something": taken as the permission warning entry (condition) and the titles; the
  About / Quit / Settings items decide nothing. Recorded in the report under *Worth checking*.
