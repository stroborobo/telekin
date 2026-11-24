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
  `build/TelekinProbe.app` (own bundle ID, ad-hoc signed, no Bluetooth purpose string, throwaway home folder) and
  starts it in the background (`open -g`) with `--pointer-probe`. The app stays an accessory app and never becomes
  active or key. Its window is invisible (alpha 0; `--visible` shows it), placed in the screen corner farthest from the
  real pointer, and the probe aborts when the real pointer is inside it. It lives 15 s at most.
- It sends mouse moves in-process (`window.sendEvent`, `NSApp.postEvent`) through the rows' centres (rows found from
  their reported frames) and prints, per driver as soon as it ends: row `onHover` calls (did tracking see the moves?),
  layout passes, tracking-area updates, cursor sets, row bodies, CPU, and one `SUMMARY` line (key=value). It ends with
  `RESULT PASS` or `RESULT FAIL` (non-zero exit). Self-checks come first (counters positive control, rows found, idle
  sweep hovers nothing); `SETUP INVALID` is a different failure from `NO EFFECT`. Only a driver marked
  `REACHED tracking` measures anything. `CGEventPostToPid` was dropped: it reached no row.
- `make probe-ui FOCUS=1` (`--focus`) is the opt-in setup that takes focus (regular app started in the foreground,
  window made key); it takes the screen's focus for ~10 s. Result so far: with the real pointer outside the window
  and the self-checks passing, neither driver reaches a row, in the focus setup too (see the report of 2026-11-24
  2155). In-process mouse events therefore do not reproduce hover; the earlier REACHED was most likely the real pointer.
- Without `FOCUS=1` it never takes focus, but a window of the probe exists on Bo's screen area for a few seconds: run it when Bo
  knows. `make test` does not run it.
- Run it after a change to the rows or to the hover code, and compare the per-move counts with the previous run.
- `make probe-ui PROFILE=1` also records a Time Profiler trace of the sweep (`tools/probe-profile.sh`: xctrace attaches
  to the running probe, hard time limits, the probe always quits) into `build/probe-ui.trace`. `PROBE_ARGS="--driver=send"`
  passes launch arguments to the probe. Never `xctrace record --launch` the binary in the bundle: that hung.
