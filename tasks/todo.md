# Telekin 1.8.2

## T1 Effect menu as a Core value
- [ ] `EffectMenu.make(current:inApp:)`: order Key Combination, Mission Control, Left/Right/Middle Click, divider, section Free Stick Only (Move Mouse, Scroll), Ignore after a divider only when `offersIgnore`; checkmark on current; titles and symbols from the Core.
- [ ] `EffectMenuItems` renders it; `effectLabel`/`effectSymbol` live in the Core.
**Verification:** failing test first; `make test`. **Files:** `Menus.swift`, `EffectMenuTests.swift`, UI `Menus.swift`.

## T2 Modifier keycap menu
- [ ] `ModifierMenu.make(current:taken:offersRemove:)`; `ModifierMenuItems` renders it.
**Verification:** failing test first. **Files:** `Menus.swift`, `ModifierMenuTests.swift`, UI `KeyMenu.swift`.

## T3 Menu bar menu
- [ ] `MenuBarMenu.make(permissionGranted:)`; `StatusMenu` builds its NSMenu from it.
**Verification:** failing test first; `make app`.

## T4 Scope bar and toolbar menus
- [ ] `AppMenu` (app context, ⋯, », +) in the Core; `ScopeBar`, `SettingsView` render it.
**Verification:** failing test first.

## Checkpoint
- [ ] `make test`, `make check`, `make app` green; no menu title or condition left in menu views.

## T5 Version 1.8.2, docs, report
- [ ] `Info.plist` 1.8.2; README; DECISIONS; report committed and sent.
