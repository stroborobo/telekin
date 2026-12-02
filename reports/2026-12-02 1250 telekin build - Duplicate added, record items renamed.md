---
type: report
description: "Right-click a mapping and choose Duplicate: an exact copy appears in the same place, switched off; the record items are now called Record Controller… and Record Keyboard…."
created: 2026-12-02T12:50:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 7e99a41e83ba452c3de588e4326d0ecfce23203f
agent: claude/claude-sonnet-5-5
---

# Result

Duplicate is in the row's context menu: it adds an exact copy of the mapping in the same scope (All Apps or the same app), switched off, and the list scrolls to the new row. "Record on Controller…" is now "Record Controller…" and "Record Keys…" is now "Record Keyboard…" in the context menu, the input menu and the key menu. App version 1.8.0.

- Core: `.duplicateMapping(id, newID:)` in `Sources/TelekinCore/Reducer.swift` (rule DuplicateMapping). Refused while an input recording runs, for an unknown row and for a used `newID`. Three new tests in `Tests/TelekinCoreTests/AppMappingTests.swift` (written first, failed to compile, then passed): copy in the general and in an app scope, disabled and incomplete originals, the refusals.
- UI: `LayerList.swift` (Duplicate after Enable / Disable, renamed items), `Menus.swift`, `KeyMenu.swift`.
- `make test` (534 core, 29 shell), `make check` and `make app` pass. Version in `Info.plist`, README and `docs/DECISIONS.md` updated. Plan and list: `tasks/plan.md`, `tasks/todo.md`.
- Not checked on screen: SwiftUI's `.contextMenu` is not rendered by the snapshot tool, and nothing was started on Bo's screen. The look and order of the menu are on Bo's test list: right-click a row, choose Duplicate, check that the copy is off, in the same app view, and scrolled into view.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Position of the copy: end of the device's mapping list, as Copy to does; the spec only says "same place". Reason: smallest scope, consistent with Copy.
- The new row is followed (`followRow`, no action focus), as for Copy to; the spec is silent.
- Duplicating an incomplete (no input or action) or already disabled row is allowed; the rule has no such requirement.
- The hover `.help` texts of the row buttons ("Record the chain: press it on the controller", "Record keys: press the combination") were never the menu labels and are unchanged, although the mockup uses the new menu names as the tooltips (`Record Controller…`, `Record Keyboard…`). The spec's UI.yaml names only the menus; say if the tooltips should follow.
- The reworded battery comment in the spec (vendorName is the name the user gave the controller) needs no code change; the code already matches by name.
