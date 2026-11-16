---
type: report
description: "Dragging a mapping onto the scope bar moves or copies only the row being dragged, switching the scope ends what was half done in the view left behind, and Telekin can't be added as an app of its own."
created: 2026-11-16T19:03:50+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 7dc5f1fcedcb13bc57017267c94d5958d91d4501
agent: claude/claude-opus-5-5
---

# Result

Dragging a mapping onto the scope bar moves or copies only the row being dragged, switching the scope ends what was half done in the view left behind, and Telekin can't be added as an app of its own. Version 1.3.1. Commits: `bf7800c`, `3bc1fc5` (plan, Tasks 61–63 in `tasks/`), `2c3f762` (Core), `5ce96a1` (UI), `ea53fc4` (front app on Settings close), `2193ab6` (drag type in the Edge, README, version).

State: `make test` 462 tests green (458 before, +4), `make check` passes, `make app` builds. The debug `--snapshot` run (throwaway home, its two `not json` files unchanged afterwards) writes the 52 PNGs of 1.3.0, all identical byte for byte: none of the findings changes a previewed state.

Each finding and where it lives:

- **Telekin is never a known app** (Spec.allium `AddKnownApp`): `AppState.ownBundleID`, set at start (`Store(file:labelCache:ownBundleID:)`, `AppCatalog.own` from the composition root); `addKnownApp` refuses it. `addableApps(from:)` now reads it from the state too, so `AppDirectory.own` is gone: one place for the fact. Test `telekinItselfIsNeverAddedAsAnApp`.
- **FrontAppChanges tests** (both pass, and each fails when its behaviour is taken out, checked by temporarily breaking the reducer): `aModifierOnlyTheLeftAppUsesStaysHeldThroughAChangeAwayAndBack` (ZL held in World of Warcraft for its "ZL+A", Claude to the front and back, A pressed: ZL+A starts; fails when held inputs that act as no modifier are dropped on the change) and `aRunningFreeStickActionEndsWhenTheAppComingToTheFrontReplacesIt` (general Move Mouse running, World of Warcraft with "stick up → W" to the front: Move Mouse ends; fails when MappingStopsApplying skips the free stick).
- **Keep Both** (UI.yaml alert): `keepBothLeavesTwoActiveMappingsThatBothShowTheDuplicateStatus`, both rows active, both `.duplicate`.
- **Remove-app confirmation**: the button reads "Remove 1 Mapping" or "Remove <n> Mappings"; the message below it counts the same way ("1 mapping for … go").
- **Scope change** (`DeviceDetail`, `.onChange(of: scope)`): clears the selection, the key recording, key drafts, the waiting conflict alert, the drop highlight and the dragged row, as a controller change does.
- **After a move or copy nothing is selected**: `send` clears the selection before the event goes out; the Core's `followRow` for a copy then selects it only when the list shows it (Override).
- **only_its_own_row**: rows are dragged as a type of their own, `de.kbct.autoforge.telekin.mapping-row` (declared in `Info.plist` as `UTExportedTypeDeclarations`, conforming to `public.data`), registered with `.ownProcess` visibility. The scope bar accepts only that type (`onDrop(of: [.mappingRow])`, `hasItemsConforming`), so a drag from another app is refused. A drop loads the payload id and acts only when it is the id of the row this page is dragging and that row still exists (checked on the main thread in `DeviceDetail`).
- **Menu identity**: Move to / Copy to identify their items by bundle identifier, so two apps with the same name both show.
- **Front app after Settings closes** (Spec.allium guidance): `FrontApp.refresh()` reads the frontmost app again and reports it only when it changed; `AppDelegate` calls it on the Settings window's `willCloseNotification`, at once and 0.3 s later.

# Spec proposals

None.

# Questions

## Should closing Settings hand the focus back to the previous app?
From: Spec.allium `FrontAppChanges` guidance (LSUIElement). Telekin has no Dock icon; after its only window closes, it may stay the active app until the user clicks elsewhere (inferred, not probed: a live probe would take the focus from Bo's session). Then the refresh reads Telekin itself and only the general mappings apply until that click.
- [ ] A: as built (read the front app again; whatever macOS says counts)
- [ ] B: also hide Telekin when Settings closes (`NSApp.hide`), so macOS activates the previous app and reports it

# Worth checking

- **Not run in the real app** (no normal start, per the rules): the drag with the new type (that an exported type with `.ownProcess` visibility reaches the scope bar's drop and loads), a drag from another app being refused, the front app after Settings closes, the scope-change reset, the Remove-app wording. By hand: UI.yaml `previews.by_hand`.
- The drag type lives in `Edge/Apps.swift`, not in the views: `UTType` needs `import UniformTypeIdentifiers`, which R5 doesn't allow in `UI/`; the views use `.mappingRow` and the `UTType`-taking `NSItemProvider` calls (macOS 13+), without the import. Its identifier sits under the bundle identifier (`de.kbct.autoforge.telekin`); the spec names none.
- `AppState.ownBundleID` is optional although Spec.allium has `own_bundle_id: String`: a bare debug executable has no bundle identifier. With nil nothing is refused, which only a debug run can reach.
- A cancelled drag leaves the dragged row set in the page until the next drag, scope change or drop; a drop must carry that row's own id to act, so it can't move or copy anything (decided: no extra end-of-drag hook, SwiftUI's `onDrag` reports none).
- Edge lines: none moved or changed in meaning. Added: `FrontApp.reported` and `refresh()`; the activation observer and `start()` now also note the reported app (one line each); the `UTType.mappingRow` extension. `AppDelegate` gained the close observer.
- Not changed, noticed: the device-removal confirmation reads "Remove 1 Mappings" for a single mapping (`SettingsView`), the same wording issue the spec fixed for apps; the spec didn't name it, so I left it.
