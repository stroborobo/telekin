---
type: report
description: "A controller can now do something different per app: apps get mappings of their own that replace a general one while the app is in front, edited through a scope bar on the device page."
created: 2026-11-16T18:48:22+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 32bc95c7df3765ae8bce4735ab1388d9da57adf5
agent: claude/claude-opus-5-5
---

# Result

A controller can now do something different per app: apps get mappings of their own that replace a general one while the app is in front, edited through a scope bar on the device page. Version 1.3.0. Commits: `5f0aefb` (plan, Tasks 56–60 in `tasks/`), `454eb94` (Core and settings file), `922d36f` (Edge, UI, previews, README, version).

State: `make test` 458 tests green (432 before, +26), `make check` passes, `make app` builds. The debug `--snapshot` run (with a throwaway home folder, see *Worth checking*) writes 52 PNGs: the 4 new ones show the four previews of UI.yaml (`device-scope-no-apps`, `-app`, `-drag`, `-app-empty`, light and dark). Every device page and window snapshot changed, because each now has the scope bar; the overlay, sheet and chip snapshots are identical to 1.2.10 byte for byte.

Where it lives:

- **Core** (`Model.swift`, `Reducer.swift`, `Layers.swift`): `KnownApp` (bundle identifier, name), `Mapping.forApp` (nil = general), `AppState.apps` and `frontAppID`. `DeviceSettings.samePlace`, `duplicates` (same scope only), `conflicts(moving:to:)`, `isReplaced`, `applying(frontApp:)`, `tapOnly(_:shownFor:)`, `mappings(forApp:)`, `layers(forApp:)`. `AppState.applyingMappings(of:)` replaces `activeMappings(of:)` and is the one question for pressing, tapping, modifiers and ending running actions (rule MappingStopsApplying). Events `frontAppChanged`, `addKnownApp`, `removeKnownApp`, `moveMapping`, `copyMapping` (with the copy's id), `addMapping`/`plusPressed` with `forApp`. `addableApps` (running apps by name, without Telekin and known ones) and `dropCopies` (the drag default and ⌥/⌘) are Core decisions with tests.
- **Settings file** (`SettingsFile.swift`): version 3 with `apps` and each mapping's `forApp` (written only for an app's mapping). A version 2 file loads with every mapping general and no app, is kept as `settings.v2.json` and rewritten as version 3 at once; a version 1 file goes to version 3 and keeps only `settings.v1.json`. Unreadable (moved aside, reported): a mapping for an app the file doesn't list, an app listed twice, `apps` in a version 2 file, version 4 or above.
- **Edge** (`Edge/Apps.swift`, new): `FrontApp` (`frontmostApplication` at start, `didActivateApplicationNotification` after), `AppCatalog` (running apps with a Dock icon, icons, the generic app icon when an app can't be found). `AppDelegate` wires both; the views get an `AppDirectory` of closures (R5).
- **UI**: `UI/ScopeBar.swift` (scope bar as a top safe-area inset with the bar material: All Apps, apps with icon and count, dimmed at zero, "»" for apps that don't fit with the selected one always in the bar, "+" with the running apps or "No Other Apps Running"; drop targets with the accent outline; the empty-app hint). `LayerList`: an app's view shows its own layers, then "All Apps" with the general rows dimmed and not editable (Override while hovered, Replaced always shown, tap badge from the app's view); Move to and Copy to in the context menu (left out while no app is known); rows draggable. `DeviceDetail`: the conflict alert (Replace, Keep Both, Cancel as default), the stick block under All Apps only. `SettingsView`: one scope for the window, All Apps whenever Settings opens or the shown app is removed; "+" adds to the shown scope; More has "Remove “<app>”…", with a confirmation that says how many mappings go on every controller when it has any.
- `probe/front-app.swift`: front app and Dock apps, read only (line in `probe/README.md`).

Tests (`AppMappingTests`, 22, plus 4 in `StorageTests`): both examples of `replaced` (A → Space in World of Warcraft, the stick direction replacing the free stick in every direction), general mappings still applying, an off/incomplete/invalid app mapping replacing nothing, another modifier set as another place; duplicates and conflicts per scope; tap_only per row and per app view; layers per scope; another app in front releasing the app's key and starting nothing, a replaced general action ending, an interrupted tap and a held modifier; add/remove app (mappings on every type go, general ones stay, refused while recording); add/plus for an app; addable apps; move keeps everything but the app, a running action ends, refusals; copy with follow; replace vs keep both; the drop default; file round trip, version 2 and version 1 reading, four unreadable files.

# Spec proposals

## Say where a copy's follow_row applies
- Where: UI.yaml `layers.follow_row` and `device_page.scope_picker.after_move`
- Proposal: "A copy is followed only when it is in the shown scope (Override); after a copy or move elsewhere nothing is selected."
- Reason: the Core emits the follow for every copy; selecting a row outside the shown scope would leave a hidden selection that Delete removes. I built the narrower rule; the spec only names Override.

# Questions

## Should Telekin's own front-app state count while Settings is open?
From: Spec.allium `FrontAppChanges`. With Settings in front, Telekin is the front app, so an app's mappings never apply while Bo edits them; to try an app's mapping he has to switch to the app. That is what the spec says; asking only whether it is wanted.
- [ ] A: as built (only the general mappings apply while Settings is in front)
- [ ] B: keep the last other app as front while Telekin is in front

# Worth checking

- **Not run in the real app** (no normal start, per the rules): the "+" app menu, Move to/Copy to, dragging with ⌥ and ⌘ (the drop delegate reads `NSEvent.modifierFlags`; whether a SwiftUI drag reports them live is the spec's open probe), the conflict alert, Remove app, the "»" overflow, and a full-screen game reported as front app (only ordinary apps were probed). By hand: UI.yaml `previews.by_hand`.
- Debug runs used a throwaway home (`CFFIXED_USER_HOME`); its run-9 test files (`not json`) were unchanged afterwards. No real file was opened.
- Tests changed, none deleted: the two byte-for-byte file tests in `InputFileTests` now expect the version 3 form of the same file (`asVersionThree`); `StorageTests` version-2 tests renamed and expect version 3; `LayersTests` and `SettingsRuntimeTests` read tap_only and the modifier list from `DeviceSettings` (the `[Mapping]` helpers are gone) and use `applyingMappings`; `expectInvariants` now checks that running actions apply (was: are active) and that known apps are distinct.
- Decisions where the spec was silent (open points): the app is stored by bundle identifier, JSON keys `apps`, `bundleID`, `forApp`; a file that doesn't add up is moved aside, never repaired; `copyMapping` carries the new id; the drag carries the row id as text visible to Telekin's own process only; the scope bar uses custom flat buttons, not the accessory-bar style (unverified on macOS 26); app widths for "»" measured with the system font; the running-app list is read when the page is drawn (a change of the front app redraws it); a general row in an app's view is dimmed by opacity and takes no clicks instead of being disabled (disabled dimmed the controls but not the texts beside them); an app's view without general mappings shows no "All Apps" header; "Replaced" tooltip names the app's row as chain → keys.
- `NSEvent.modifierFlags` is read in a view (`ScopeDrop`): reading the keyboard state for a drag, not a system call that changes anything; R5 still holds by its JSON check.
- Edge lines: new only (`Edge/Apps.swift`); none moved or changed. `AppDelegate` gained two wiring lines (FrontApp, AppDirectory).
- `RemoveDeviceType` resetting dead zone and stick mode at once was already so (settings removed; a Joy-Con in simple mode gets `stickModeChanged`); no change.
- This run's agent changed mid-run: the session was switched from Sonnet 5.5 to Opus 5.5 while planning.
