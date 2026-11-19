---
type: report
description: "A button another program reads as a modifier can now be listed as a modifier for a controller, in general or for one app, so Telekin's mappings without it stay quiet while it is held."
created: 2026-11-19T18:47:45+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 6cf1226b58ce68b2c6563f6848058cc36653aa7c
agent: claude/claude-opus-5-5
---

# Result

A button another program reads as a modifier can now be listed as a modifier for a controller, in general or for one app, so Telekin's mappings without it stay quiet while it is held. Version 1.4.0. Commits: `b524908` (plan, Tasks 64–67 in `tasks/`), `ba5beb7` (Core and settings file), `7293a2a` (UI, preview, snapshot), `01a91ce` (README, version).

State: `make test` 475 tests green (462 before, +13), `make check` passes, `make app` builds. The debug `--snapshot` run (throwaway home, see *Worth checking*) writes 54 PNGs: the new `device-scope-modifiers` (light and dark) shows UI.yaml's `scope_modifiers` (World of Warcraft with R listed: the Modifiers block, the empty layer "R held", the tap badge on its R row). Ten snapshots changed, each because the Modifiers block now shows at the bottom of a page tall enough for it (`device-statuses`, `device-gamepad-*`, `device-scope-app`, `device-scope-app-empty`); the other 42 are identical to 1.3.1 byte for byte.

Where it lives:

- **Core** (`Model.swift`, `Reducer.swift`, `Layers.swift`): `ExtraModifier { forApp, modifier }` in `DeviceSettings.extraModifiers`. It holds a `Modifier`, which can't be the free stick, so FreeStickNeverExtraModifier is held by the type. Events `addExtraModifier(type, forApp:, modifier)` (refused while recording, twice in one scope, or for an unknown app; sets the type up) and `removeExtraModifier`. `RemoveKnownApp` removes the app's extra modifiers on every type; `RemoveDeviceType` removes them with the settings. `AppState.modifierInputs(of:)` adds the extra modifiers that apply (general, or the front app's). `tapOnly` counts those the row sees (as for mappings: its app, or the app whose view shows it, and the general ones). `layers(forApp:)` adds an empty layer for an extra modifier with no mapping whose modifier set is exactly that button. `extraModifierChips(forApp:)` gives the block's chips in canonical order, the general ones first in an app's view.
- **Settings file** (`SettingsFile.swift`): version 4. A device type writes `extraModifiers` (`[{forApp?, input}]`) only when it has some, as a mapping writes `forApp`. A version 3 file is kept as `settings.v3.json` and rewritten as version 4 at once; version 1 and 2 files go to version 4 and keep only their own backup. Unreadable (moved aside): extra modifiers in a version 3 file, an extra modifier for an app the file doesn't list, the same one twice, the free stick, version 5 or above.
- **UI**: `UI/ExtraModifiers.swift` (new): the Modifiers block, "Also Modifiers" or "Also Modifiers in <app>", one chip per extra modifier with an x while hovered and ⌫ on the focused chip (no confirmation), a dashed + chip whose menu is the input menu without Record on Controller, without Free, and without the buttons already shown in the row; in an app's view the general ones come first, dimmed, with the tooltip "From All Apps.", and can't be removed there; the help line. `DeviceDetail` puts it last in every scope (under All Apps below Stick). `LayerList` draws an empty layer as one muted line ("No mappings. Telekin does nothing while R is held."); the app hint now depends on the app's mappings, not its layers. The tap badge's tooltip names the Modifiers block when no mapping holds the button. Remove Device now reads "Remove 1 Mapping" or "Remove <n> Mappings".

Tests (`ExtraModifierTests`, 11, plus 2 in `StorageTests`): the four that AddExtraModifier names. Three of them fail when the extra modifiers are left out of `modifierInputs` (checked by breaking it once). The fourth, "a mapping that names it fires", also holds without them, because naming the button already makes it a modifier. The spec's World of Warcraft example (LT + Menu sends nothing, Menu alone sends Esc, another app unaffected). Adding once per scope and setting the type up; refusals; removing one scope's entry; removing an app or the type; tap_only per scope; empty layers; chip order; file round trip and version 3 reading. Changed: `StorageTests` version names and numbers 3 → 4 (and an unknown version is now 5); `InputFileTests` `asVersionThree` → `asCurrentVersion` (writes version 4).

# Spec proposals

## Say what the add menu leaves out in an app's view
- Where: UI.yaml `extra_modifiers.row.add.opens`
- Proposal: "without the buttons already shown in the row (in an app's view the general ones too)"
- Reason: "already listed for this scope" can be read as the app's own only; then the menu offers a button that the row already shows dimmed, and adding it "changes nothing" (AddExtraModifier). I left those out too.

# Questions

## Does a button held while it is added count as a modifier at once?
From: Spec.allium `AddExtraModifier`: "a button held while it is added or removed keeps the role it was pressed with". The rules compute `held_modifiers` from what is held and what counts as a modifier now, so ZR held while it is added is a held modifier for the next press at once. As built, only what ZR's own press decided stays: no tap candidate is made afterwards, and a running action continues. Honouring the prose fully needs each held input to remember whether it was a modifier at its press. That would change the implicit modifiers too, for example on a change of the front app (the 1.3.1 test of a modifier held through a change).
- [ ] A: as built (the rules; the prose means the press itself)
- [ ] B: every held input keeps the role of its press, also for the implicit modifiers

# Worth checking

- **Not run in the real app** (no normal start, per the rules): the + chip's menu, removing a chip by its x and by ⌫, the presses on a controller with an extra modifier. By hand: UI.yaml `previews.by_hand` (`extra_modifiers.row.add and remove` added there).
- **Scratchpad cleared between runs**: the throwaway home and the 1.3.1 reference snapshots were gone. My first snapshot run of this build had `CFFIXED_USER_HOME` pointing to a folder that no longer existed. A snapshot run returns before it creates the store (1.2.10), so it opened no file there. I checked the real folder read-only: `settings.json` was last written at 18:11, before that run, by the installed Telekin, and there is no `settings.v3.json`. Then I made a new throwaway home (two `not json` files, unchanged afterwards) and new reference snapshots, built from commit `3db1a2b` in a temporary worktree.
- Decisions where the spec was silent: an extra modifier is named by type, app and button (no id: that triple is unique); the JSON key is `input` like a mapping's; the empty state "No Mappings" under All Apps still shows when there are no general mappings and no general extra modifiers, and then the Stick and Modifiers blocks don't show (as before for Stick), so a general extra modifier can only be added once a general mapping exists; the focused chip shows the accent outline (the chip's `live` look) as its focus mark; the empty layer's line is dimmed like the general rows when it is a general layer in an app's view.
- Edge lines: none moved or changed.
- `ExtraModifiers` gets `known.runtime`, not the `withoutLiveInput` copy the rows get: its chips never show live input, so it makes no difference.
