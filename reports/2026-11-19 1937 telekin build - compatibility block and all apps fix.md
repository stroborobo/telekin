---
type: report
description: "Going back to All Apps from an app's view shows only the general mappings again, and the extra modifiers now sit in a Compatibility block right below the app's own layers."
created: 2026-11-19T19:37:56+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 4af3c5cf108c37b1929791bc7ff13358230ef6af
agent: claude/claude-opus-5-5
---

# Result

Going back to All Apps from an app's view shows only the general mappings again, and the extra modifiers now sit in a Compatibility block right below the app's own layers. Version 1.4.1. Commits: `bd8e248` (plan, Tasks 68–70 in `tasks/`), `0a32930` (the defect: snapshot and fix), `c8146f5` (Compatibility block, placement, tooltip), `0ea1c05` (README, version).

State: `make test` 475 tests green (unchanged: no Core change), `make check` passes, `make app` builds.

- **Defect `only_its_own_scope`**, reproduced first: the new snapshot `device-scope-back` (`ScopeSwitch` in `UI/Previews.swift`) opens World of Warcraft's view with two extra modifiers and switches to All Apps after 300 ms. Before the fix it showed WoW's rows under All Apps; after it, only the general layers. Cause: `LayerList`'s `LazyVStack` kept the views of layers both scopes share (same layer identity, e.g. "No Modifier" and "ZR held") and did not redraw their rows on the scope change. Fix: `.id(scope)` on the `LazyVStack` (`UI/LayerList.swift`), so each scope gets its own list. The Core's `layers(forApp:)` was right all along; there is no unit test, because the fault was in SwiftUI's view identity, which the Core tests can't reach. The snapshot is the check.
- **Compatibility block** (`UI/ExtraModifiers.swift`): the heading "Compatibility", one row "Additional Modifiers" with the chips and the dashed + chip on the right, no help line. In an app's view it sits right below the app's own layers and above the "All Apps" heading (`LayerList` takes it as `footer` there). Under All Apps it is the last block (after Stick) and also shows below the "No Mappings" empty state (`UI/DevicePage.swift`).
- **Tooltip** (`UI/MappingRowView.swift`): the tap badge reads "<input> is an additional modifier." when no mapping holds the input.
- **Snapshots** (throwaway home, unchanged afterwards) against 1.4.0: 18 differ, 2 are new, the rest identical byte for byte. The differing ones are `device-empty`, `device-gamepad-generic`, `device-gamepad-remembered`, `device-scope-app`, `device-scope-app-empty`, `device-scope-modifiers`, `device-statuses`, `window-start-connected` and `window-start-detected`, each in light and dark. They differ because of the new block: its label, its place, and its new presence below the empty state. The new pair is `device-scope-back`, light and dark.
- The 1.4.0 question (does a button held while it is added count as a modifier at once?) is answered by the spec's new prose, which describes what was built (option A). Nothing changed for it.

# Spec proposals

None.

# Questions

None.

# Worth checking

- **Not run in the real app** (no normal start, per the rules): the fix with a real controller (going from an app's view back to All Apps), the + chip's menu in the block's new place, and removing a chip. By hand: UI.yaml `previews.by_hand`.
- **Empty state under All Apps** (spec silent on the rest): only the Compatibility block shows below "No Mappings". The Stick block stays hidden there, as before. Empty layers of general extra modifiers are not shown there either; only the chips are. So a general extra modifier can now be added without any general mapping, which 1.4.0 couldn't do.
- **Placement in an app's view:** below the app's own layers, including their empty layers, and before the "All Apps" heading. With no own mappings, the app hint comes first and then the block.
- Edge lines: none moved or changed.
