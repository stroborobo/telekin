---
type: report
description: "Nothing changes for users; internally an input is now an enum, modifiers can't be a free stick, and input labels are per device type in the app state (version 1.2.5)."
created: 2026-11-16T15:25:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 1645b06f712455b5dc47a5c8a9bd620e1068480d
agent: claude/claude-sonnet-5-5
---

# Result

Nothing changes for a user of 1.2.4 (version 1.2.5), apart from the three *Wanted differences* of the spec: stage 3 is done. `Input` is an enum, a mapping's modifiers cannot hold the free stick, labels and symbols live in the app state per device type, and the Core describes the input menu.

Earlier report: `reports/2026-11-16 1510 telekin build - one device event, one stick reader.md` (stage 2, 315 tests).

Commit: `c37feb6` refactor(core): inputs as values, labels as state, version 1.2.5 (code, tests, README, Info.plist in one change; stage 2 had its own commits before).

Checks:
- `make test`: 344 tests pass (counted as 344 `@Test` functions, equal to the runner's count). Before: 315. No test deleted.
- `make check`: all active rules hold, now with R2's `@unchecked Sendable` rule active (`DeviceLabels` was its last user and is gone).
- `swift build -c release --product Telekin`, `make app` and the debug build succeed.
- Starts: the debug `--snapshot <dir>` run exits 0 and writes its 40 images; all 40 are byte-identical to the images the same run wrote for 1.2.4 (chips, symbols, rows and sheets of a Joy-Con look as before). The normal app start was not run: it reads and writes Bo's real settings file, which `CLAUDE.md` forbids for probes.
- Not checked by me (the spec reserves it for Bo): the mappings after the update with the real settings file, chips and symbols of a gamepad, both input menus in the running app, a modifier firing, recording an input.

What is where:
- `Sources/TelekinCore/Input.swift`: `Input` = `button(key)`, `direction(StickDirection, Stick)`, `free(Stick)`, `press(Stick)`; `Stick` = `joyCon`, `left`, `right`. `movedStick`, `kind`, `firesWith`, `asModifier` replace every comparison of an input's name or its parts. `Modifier` is the same without `free`; `Mapping.modifiers` is `Set<Modifier>`, `setChain` and the chain recogniser use it, so the reducer's old guard against a free-stick modifier is gone (it can't be written).
- Settings format: `name`, `stick` and `stickID` as 1.2.4 wrote them, `stickID` only for gamepad directions and free sticks (a gamepad's stick press is a button on disk, without `stickID`). Reading is strict: a `stick`/`stickID` that doesn't fit the name, an unknown `stickID`, or a button named like a stick direction is an error, handled like an unknown field (moved aside, never overwritten, reported).
- `Sources/TelekinCore/Gamepad.swift`: `InputLabels` (the device's names and symbols by key) and `KnownDeviceType.label(of:)` (name and symbol; a Joy-Con's from a fixed table, a gamepad's from `labels`). `DeviceLabels`, `Input.displayName`, `symbol(of:on:)` and `symbol(forDisplayName:)` are gone. `KnownDeviceType.labels` is runtime state next to `held` and `batteryLevel`, never stored. New `Event.inputsDescribed(DeviceType, InputLabels)` and `DeviceEvent.described`.
- `Sources/TelekinCore/InputMenu.swift`: `KnownDeviceType.inputMenu(current:excluded:allowFree:)` returns the buttons and per stick its directions, free stick and press, with title, symbol and checkmark. `Menus.swift` renders it and no longer branches by family.
- Views take a `KnownDeviceType` instead of a `DeviceType` where they show a label (`Chip`, `LayerTitle`, `InputRecordingSheet`).
- README follows (the wrong gamepad sentence corrected, the "Untested on a device" list kept, spec list, layout bullet).

## Edge lines changed

- `Sources/Telekin/Edge/GamepadInput.swift`, in `connected`: `DeviceLabels.shared.register(Self.labels(of: controller))` became `onEvent(.described(type, InputLabels(Self.labels(of: controller))))`, and it now runs right after `onEvent(.connected(type))` (the reducer needs the device listed first). Reading the labels from GameController (`labels(of:)`) is unchanged. No other edge line changed.
- Outside the edge, one line in `AppDelegate.swift`: `?.input?.stickID ?? ...` became `?.input?.movedStick?.id ?? ...` because `Input` has no `stickID` any more; it gives the same key.

## Tests changed

Only because a type they name changed, or to assert more:
- `TriggerTests`: `mapping(...)` takes `Set<Modifier>`; the invariant "free stick never a modifier" checks `row.modifierInputs` all are triggers; new helper `inputNamed(_:)` (reads a stored name through the real decoder).
- `JoyConReportTests`, `GamepadReportTests`, `JoyConDecoderTests`, `SimpleModeTests`: name-table rows build their input with `inputNamed` (a stick press is no longer `.button`); `GamepadReportTests` and `JoyConReportTests` helpers also use `.press`/layout calls with `Stick`. Spec item 7: `sampleIs` and `same` now compare the device type too (before, `sampleIs` bound the type twice and compared nothing).
- `GamepadTests`: label tests use `InputLabels` and `KnownDeviceType.label(of:)` through two private helpers (`label(of:on:_:)`, `symbol(of:on:_:)`); the unused `symbol(forDisplayName:)` assertion went with its function (the app never called it); `noFreeStickOfAGamepadIsAModifier` and `EditTests.theFreeStickCantBeSetAsAModifier` now assert that `asModifier` is nil, since a free-stick modifier can no longer be built; `record` returns `Set<Modifier>`; the stick-reader tests are untouched, new boundary tests added (item 7).
- `LayersTests`, `DeviceEventTests`, `SimpleStickTests`: assertions on `displayName`, `stickID` and `stick == .direction` rewritten for the new API.
- New: `InputFileTests` (every input of both Joy-Cons and of a gamepad matches what 1.2.4 wrote, and a file with all of them is written back byte for byte; a file as 1.2.4 wrote it with modifiers likewise; free-stick modifiers and 13 misfitting inputs are refused), `InputMenuTests` (menus item for item for the right Joy-Con, the left Joy-Con, a gamepad, an unknown Joy-Con type; with and without `allowFree`, with excluded inputs and a current choice; labels: described, undescribed, per device type, kept after a disconnect, shown for a configured gamepad that is not connected, not stored), and stick-reader boundaries in `GamepadTests`.

The "as 1.2.4 writes it" fixtures were produced by running 1.2.4's own encoder (commit `be969e3`, in a temporary worktree, since removed) on its input lists and on a two-device file.

# Spec proposals

## Order of the modifiers in the settings file
- Where: `Telekin - Refactoring.md`, stage 3 item 2 ("saving it again writes the same bytes").
- Proposal: say that a mapping with two or more modifiers is out of this promise, or ask for the modifiers to be written sorted.
- Reason: `Mapping.modifiers` is a `Set` and its JSON array follows the set's iteration order, which changes from run to run. That was so in 1.2.4 too and I left it (the stage forbids a format change). The byte-for-byte tests use files with at most one modifier per mapping.

# Questions

None.

# Worth checking

- `Input.button("Stick press")` (and `.button("Left Thumbstick Up")`) can still be written in code: it compiles but is not what the decoder returns for that name, so it would not equal a loaded input. The enum can't forbid a string; the decoder refuses names that belong to a stick and maps the press names to `.press`. I did not add a smart constructor: it would parse names again, which item 1 wants gone.
- A stick press is its own case (`press(Stick)`), not a button: that is what lets the menu, the symbol and the Joy-Con table stop comparing `"Stick press"`. On disk it stays a button with the old names.
- The labels sit in `KnownDeviceType` (runtime state, as the spec asks to keep them with the other runtime state). They are lost when an unconfigured type disconnects and its row disappears, which nothing can show anyway; the next connect describes the device again.
- Labels now arrive with the `described` event after `connected`, not before it; between the two events a view may draw once with the raw keys. Not measured; no rule or page redraws on input because of it (labels change only on a connect).
- The strict decoder also refuses a button named like a stick direction, a `stickID` other than the two thumbsticks, and a `stickID` on a plain button, not only the cases the spec names; no version of Telekin wrote any of them (names checked in the history back to the first Joy-Con commit: `Stick ↑`, `Stick`, `Stick press`, `<key> Button`, ... never changed).
- `Stick` is a closed enum (`joyCon`, `left`, `right`); a third gamepad stick would need a case.
- Wanted differences: all three are now true in the code and tested (free-stick modifier refused, misfit input refused, labels per device type); no other difference found.
