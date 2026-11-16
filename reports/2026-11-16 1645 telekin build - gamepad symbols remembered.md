---
type: report
description: "A gamepad that isn't connected keeps the symbols and names its device described last (an Xbox controller keeps LB, RB, LT, RT across app starts); one never seen shows the generic gamepad's L1, R1, L2, R2."
created: 2026-11-16T16:45:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 7eecc348984a8c55c7db02a252ce580ffcb9a3a7
agent: claude/claude-sonnet-5-5
---

# Result

A gamepad that isn't connected keeps the symbols and names its device described last (an Xbox controller keeps LB, RB, LT, RT across app starts); a type never described shows the generic gamepad's L1, R1, L2, R2, never the key as text. Version 1.2.9, commit `ffdd384`.

State: `make test` 431 tests green (416 before, +15), `make check` passes (all rules active), release build and `make app` build. The debug `--snapshot` run writes 44 PNGs: the 40 of 1.2.8 are identical byte for byte, the 4 new ones (`device-gamepad-remembered`, `device-gamepad-generic`, light and dark; the two previews of UI.yaml) show LB/RB/LT/RT and L1/R1/L2/R2 as the spec describes.

Where it lives:

- `Sources/TelekinCore/LabelCache.swift`: `LabelCacheFile` (load: missing, unreadable or unknown version gives an empty cache, no message; save: atomic, sorted, version 1, one entry per gamepad type; Joy-Cons are dropped on both sides).
- `Model.swift`, `Reducer.swift`: `AppState.rememberedLabels`; `AppState(settings:rememberedLabels:)` gives each configured gamepad type its remembered labels at start; event `genericLabelsDescribed` (applies to gamepad types that are not connected and have no remembered description); `inputsDescribed` now also emits the output `rememberLabels(cache)` when the description differs from the remembered one (gamepads only). `InputLabels`/`InputLabel` are `Codable`.
- `Store.swift`: takes a `LabelCacheFile`, loads it at start, writes on `rememberLabels`; a failed write goes to the app log only.
- `AppDelegate.swift`: the cache is `~/Library/Caches/Telekin/gamepad-labels.json` (a different folder from the settings file; created lazily with the store, so the debug probes still never open Bo's real settings); sends `genericLabelsDescribed` once, before `gamepads.start()`.
- `Edge/GamepadInput.swift`: `genericLabels()` reuses `labels(of:)` on `GCController.withExtendedGamepad()` (new edge line: that one call). Probed on 2026-11-16: the software controller gives L1/R1/L2/R2 symbols, is not in `GCController.controllers()` and posts no connect notification, so it can't show up as a pad.
- `UI/Previews.swift`, `UI/Snapshots.swift`: the two previews of UI.yaml.
- `README.md` (entry for 1.2.9, version, test count, spec list), `Info.plist` 1.2.9.

Tests (`LabelCacheTests`, 15): cache round trip; missing file; five kinds of unreadable file, replaced by the next write; no Joy-Con entry; same cache, same bytes; cache is not the settings file and the labels never reach it; remembered when it differs, not again when equal, other types stay in what is written, Joy-Con never; remembered labels shown while not connected; generic labels for a type without one, not for a connected, Joy-Con or remembered type, not remembered; a connecting device replaces the generic labels and they stay after a disconnect.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Not run: the normal app start (it would open Bo's real settings file) and the `Store` write path end to end; the `Store` only calls `LabelCacheFile.save` on the output, which the tests cover separately. By hand: connect an Xbox controller, quit, start without it: LB/RB/LT/RT should show; delete `~/Library/Caches/Telekin/gamepad-labels.json` and start: L1/R1/L2/R2.
- Test changed: `aDescribedKeyShowsTheDevicesLabelAndAnUndescribedOneShowsItself` (`InputMenuTests`) now expects the output `rememberLabels` where it expected none, because a described gamepad is now remembered. None deleted. `aConfiguredGamepadThatIsNotConnectedShowsItsKeysUntilItConnects` still passes and still describes the case with no remembered and no generic labels (the generic event is only sent by the app at start); its name is now narrower than the spec's behaviour.
- Decisions where the spec was silent (open points): file name `gamepad-labels.json` with version 1 and entries `{deviceType, labels}`; the whole cache is the output's payload, not one entry; a description is compared as a whole, so an Xbox controller that describes one key differently is written again; the generic labels are never written to the cache; the cache is read by `Store` at start, so the first state already holds it; the previews use the Xbox names LB/RB/LT/RT and the generic names the probe gave (`L1 Button` etc., symbol-only on the chip).
- A configured gamepad type that connects shows its keys between `connected` and `described`; the adapter sends both in the same call, so no frame shows it. A type that is connected but whose device never describes itself (not expected) keeps showing keys.
- Edge lines: one new (`GCController.withExtendedGamepad()` in `GamepadInput.genericLabels`), none moved or changed. R7 holds: `AppDelegate` imports no new framework (it uses `FileManager.urls(for: .cachesDirectory…)`).
