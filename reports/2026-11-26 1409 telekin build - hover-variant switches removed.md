---
type: report
description: The temporary hover-measuring switches are gone from the code; the app behaves exactly as before.
created: 2026-11-26T14:09:15+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-opus-5-5
---

# Result

The hover-variant switches are removed (`51cda54`). Nothing a user sees changes: each switch defaulted to the shipped behaviour, and that behaviour is now the only code path.

Follow-up to `reports/2026-11-26 1358 telekin build - live check passes on the installed fix.md`. Its question "Keep the hover-variant switches?" was answered B. Bo agreed, relayed by the concept session. The concept session's limits: remove only the switches and code that becomes unused by that; no probe runs, no live check, no install; keep the probe, the HID driver and the live checker.

What changed:
- `Sources/Telekin/UI/HoverVariants.swift` is deleted. It held `HoverVariants`, `--hover-variants=`, `TELEKIN_HOVER_VARIANTS`, and the three wrappers `rowHelp`, `rowDrag` and `rowContextMenu`.
- The wrappers' call sites now use the plain modifiers: `.help`, `.onDrag` and `.contextMenu` ([MappingRowView.swift](../Sources/Telekin/UI/MappingRowView.swift), [LayerList.swift](../Sources/Telekin/UI/LayerList.swift)).
- The row's "Enabled" switch is always the mini `Toggle`. The measuring capsule is gone.
- `LayerList.sized` always measures with `GeometryReader`. The fixed-width measuring branch is gone.
- The pointer probe no longer accepts `--hover-variants=`. The Makefile comment's example now reads `PROBE_ARGS="--driver=hid"`.

Checked: `make test` passes 485 + 24 tests, `make check` is green, and the release build compiles without warnings in the touched files. Nothing was run, installed or launched. The installed app is still the fix build of report 1358; it was built with the switches present, all at their defaults.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Older reports and `probe/README.md` still mention `--hover-variants=`. They record what was run then and stay as they are.
