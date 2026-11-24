# Telekin working rules

Run rules live in `.claude/rules/autoforge.md`; this file holds the project's own.

- **Probes and experiments never read or write Bo's real settings file**
  (`~/Library/Application Support/Telekin/settings.json`). A probe instance saves
  its edits, and on 2026-10-24 the sidebar probes ran against the real `Store`.
  Every probe gets a copy of the file through `TELEKIN_PROBE_SETTINGS`;
  `probe/settings-first-open.py` makes that variable mandatory and aborts when
  it is missing or points into `~/Library/Application Support/Telekin/`. A new
  probe goes through that script, or carries the same two checks. The shipped
  app has no such override.

## UI performance

- `make probe-ui` (`Sources/Telekin/UI/PointerProbe.swift`, debug builds only) builds the debug binary into
  `build/TelekinProbe.app` (own bundle ID, ad-hoc signed, throwaway home folder) and runs it with `--pointer-probe`:
  a real run loop, so the app can become active. It hosts the Settings rows in a visible, key window and sends mouse
  moves in-process (`window.sendEvent`, `NSApp.postEvent`; `CGEventPostToPid` was dropped: it reached nothing and moved the real cursor), never moving the real
  cursor. It prints, per driver, the row `onHover` calls (did tracking see the moves?), layout passes,
  tracking-area updates, cursor sets and row body evaluations, and ends with `RESULT PASS` or `RESULT FAIL`
  (non-zero exit). `SETUP INVALID` (not active, not key, no tracking areas) is a different failure from `NO EFFECT`
  (drivers did not reach the rows); only a driver marked `REACHED tracking` measures anything.
- It takes the window and focus, so run it only when Bo is not at the Mac, or when he agrees. `make test` does not
  run it and opens no window beyond the invisible ones of the other tests.
- Run it after a change to the rows or to the hover code, and compare the per-move counts with the previous run.
- `make probe-ui PROFILE=1` also records a Time Profiler trace of the sweep (`tools/probe-profile.sh`: xctrace attaches
  to the running probe, hard time limits, the probe always quits) into `build/probe-ui.trace`; it repeats the sweep
  5 times for one driver (`--driver=send`) for more samples and stays under ~55 s. `PROBE_ARGS="--hover-variants=all"` passes launch arguments to the probe. Never
  `xctrace record --launch` the binary in the bundle: that hung.
