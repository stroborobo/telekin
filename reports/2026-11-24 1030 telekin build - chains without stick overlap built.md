---
type: report
description: "A stick direction and the free stick no longer replace or duplicate each other, sticks can't be modifiers any more, and one Core function decides what a chain means. Version 1.5.0."
created: 2026-11-24T10:30:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 124667c4a2914edf37dd999a5d3e7843f04c1f5c
agent: claude/claude-sonnet-5-5
---

# Result

A stick direction and the free stick no longer replace or duplicate each other, sticks can't be modifiers any more, and one Core function decides what a chain means. Version 1.5.0, commit `5c3c5f9`. This run covers two snapshots at once: spec 1.5.0 (source commit `5949384`'s snapshot, never built before) and the R10 snapshot (`124667c`).

- `make test`: 491 tests green (6 new in `ChainMeaningTests`, existing ones changed to the new rules), `make check` passes.
- **same_chain (1.5.0):** `samePlace` and `Input.firesWith` are gone; chains compare modifiers and input by equality. Free stick and a direction of the same stick: both apply, no duplicate, no replacement. Tests changed accordingly (`anAppsStickDirectionAndTheGeneralFreeStickAreDifferentChains`, `theFreeStickAndADirectionOfTheSameStickAreNoDuplicates`, …).
- **No stick as modifier:** `Mapping.isValid` is false with a stick direction among the modifiers (an old file loads; the row shows invalid and never fires); `SetChain` and `AddExtraModifier` refuse a stick input; `ExtraModifier` counts only without a stick input (an old entry stays visible and removable, gets no empty layer); `inputMenu(allowFree:)` became `allowStick` and leaves out directions and free movement for modifier and extra-modifier menus (the click stays); the recogniser leaves any stick input before the last one out (`dropsStick`).
- **R10:** `DeviceSettings.chainMeaning(of:scope:)` (`TelekinCore/ChainMeaning.swift`) returns `applies`, `replacedBy`, `duplicates`, `conflicts`; computed fresh, no cache. `applying`, `status`, the reducer's replace on move/copy, the Layer rows' "Replaced by", the duplicate tooltip and the move/copy alert read it; `isInScope` is the one scope helper (also used by extra modifiers and the modifier rows). Old `duplicates`, `isReplaced`, `conflicts`, `hasDuplicate`, `samePlace` are deleted; a grep finds no second copy.
- **Not verified:** nothing run in the app (menus, recording warning, snapshots not regenerated); load probes still open.

# Spec proposals

## Recording warning text
- Where: `Telekin - UI.yaml`, the input recording sheet's warning (line ~552).
- Proposal: change the text to "A stick can't be a modifier, so it was left out."
- Reason: the Allium spec (1.5.0) now says a stick input, direction or free, is left out and "a warning says that a stick can't be a modifier"; the UI.yaml text still names the free stick. I used the new wording.

# Questions

None.

# Worth checking

- A running free-stick action ended by an app's replacing mapping (same chain) still ends on the app change; the old direction-replaces-free-stick case no longer exists, so the test now uses two free-stick mappings.
- `chainMeaning` runs per mapping on every input press (`applying`): O(n²) in the mappings of one device type, fine at tens of rows; no cache because the spec forbids one.
- The R9 comparison (`viewsHear`) needed no change.
