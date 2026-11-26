---
type: report
description: Hovering over rows in the Settings window no longer re-sets the arrow cursor, which with a customized pointer saves about 1 ms of main-thread work per pointer move; ready for Bo's live check.
created: 2026-11-26T13:13:31+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-opus-5-5
---

# Result

The Settings window no longer re-sets the arrow cursor at each row hover change. With Bo's custom pointer, the cursor sets drop from 40 to 0 and their 208 profile samples to 0. Hover is unchanged. Bo's live check in the installed app is still open (steps below).

Follow-up to `reports/2026-11-26 1300 telekin build - skipping the redundant arrow set removes the cursor cost.md`. Its question was answered A. Bo, relayed by the concept session, asked to build it and to check it again with a real test. The concept session asked for these:
- Way 1, with the fallback "skip only while the settings window is key".
- Test-first.
- Measure the real settings view against the commit before the fix.
- Prepare a live check.
- Remove nothing else yet.

## The fix (`308c795`)

- **`SettingsCursor.skipsUpdate(current:windowIsKey:)`** is a pure function in [SettingsView.swift](../Sources/Telekin/UI/SettingsView.swift). It skips only when the window is key and `NSCursor.current` is the arrow.
- **`SettingsHostingView`** is an `NSHostingView` subclass. Its `cursorUpdate(with:)` returns when the function says skip, and otherwise calls super.
- **The settings window** sets `window.contentView = SettingsCursor.hostingView(SettingsView(store:))` instead of `contentViewController = NSHostingController(…)` ([AppDelegate.swift](../Sources/Telekin/AppDelegate.swift)).
- **Title and toolbar are kept.** A bare hosting view does not hand the pages' `navigationTitle` and the `.toolbar` to the window; the controller did. So the view gets `sceneBridgingOptions = .all`. That option, and the class and sizing defaults, were looked up with a small script first. The controller's view is the same `NSHostingView` class with the same sizing options (7), so nothing else changes.
- **Tests** ([SettingsCursorTests.swift](../Tests/TelekinTests/SettingsCursorTests.swift), red before the code):
  - Three tests for the skip decision: arrow while key → skip; not key → pass on; any other cursor → pass on.
  - A window test, run offscreen and never ordered front. With the new view, the window gets a non-empty title and a toolbar. The positive control is the same test with the old `NSHostingController`. The negative control: with `sceneBridgingOptions = []` the test fails on both expectations.
  - `make test` passes 485 + 20 tests. `make check` is green.
- **Probe:** the pointer probe now builds its window around `SettingsCursor.hostingView(…)`, the app's own view. The probe-only `--skip-same-arrow` switch and its hosting view are removed, because the fix replaces them. Nothing else is removed. The hover-variant switches stay until Bo's live check.

## Measurement

The runs were at 13:12, after the go. Baseline = `b78b64d` (the commit before the fix), built in a temporary worktree (CDHash `307f7ea3…`). Fix = `308c795` (CDHash `f72a01f1…`). Both were prebuilt with focus, and the grant was checked on each (`may post events true`). Command: `make probe-ui NOBUILD=1 PROFILE=1 FOCUS=1 PROBE_ARGS="--driver=hid --min-idle=5"`. Both gave `RESULT PASS`. In both, the window was key, the app active, and the cursor parked at (20, 20) by the probe. The idle control saw 0 hovers and 0 cursor sets. The pointer was Bo's custom one.

| | Baseline `b78b64d` | Fix `308c795` |
|---|---|---|
| Moves / row onHover | 225 / 60 | 225 / 60 |
| Tracking updates per move / layout per move | 2.82 / 0.13 | 2.82 / 0.13 |
| Cursor sets | 40 (all `arrow (already current)`) | 0 |
| CPU per move (idle) | 5.54 ms (1.94) | 4.19 ms (2.19) |
| CPU per move minus idle | 3.60 ms | 2.00 ms |
| Trace samples besides the probe's hit-test log | 626 | 361 (−265, −1.2 ms per move) |
| `-[NSCursor set]` / `_AXFMouseCursorGenerator` | 208 / 205 | 0 / 0 |
| `setCursorForMouseLocation:` (incl. the set) | 245 | 32 |
| Tracking-area update (incl. the set) | 260 | 45 |
| Layout (`_layoutViewTree`) | 176 | 157 |
| SwiftUI graph update | 74 | 71 |

Conclusions and their reasons:
- **The fix removes the redundant cursor sets in the app's own view (measured).** Sets go from 40 to 0, and `-[NSCursor set]` from 208 samples to 0. The positive control is the baseline run right before, with the same pointer and setup.
- **Hover is unchanged (measured).** Hovers, tracking updates and layout per move are identical.
- **The saving is about 1 ms per move with this pointer (measured).** It is 1.2 ms by the trace and 1.6 ms by thread CPU. This whole Mac ran slower than at 12:58 (idle 1.9 to 2.2 ms against 1.45), so the absolute numbers are higher than in 1300. The cursor share is the same: about 5 ms per set.
- **The window test is the only check of title and toolbar.** The pair cannot show them: the probe window has `.titled` only, and its look is not captured.

## Live check for Bo (needs the installed app; install only with Bo's word)

1. **Before installing**, in the current app: open Settings on a device page with several rows. Move the pointer up and down over the rows for about 10 s. Note Telekin's CPU in Activity Monitor (or `top -pid $(pgrep -x Telekin)`).
2. Install the fix (`make install`, only after Bo's word).
3. Repeat step 1. Expected: the same hover highlight, and visibly less CPU while moving. There is no exact target: the probe measured about 1 of 3.6 ms per move.
4. Check the window: the page title shows ("General" or the device name), and the toolbar with "+" is there. Resizing the window behaves as before.
5. **Cursor checks:** in each of these cases, the cursor must be the normal arrow again as soon as it is over the rows.
   - **a.** Move the pointer onto a window edge until the resize arrows show, then back onto the rows.
   - **b.** Open a key or app pop-up menu on a row, close it with Escape, then move over the rows.
   - **c.** Open the input recording sheet, close it, then move over the rows.
   - **d.** Move the pointer out of the window over another app's text area (I-beam), then back onto the rows.
   - **e.** Cmd-Tab to another app and back, then move over the rows.
   - **f.** With Settings *not* key (another app in front), move over the rows. The cursor is whatever macOS shows there. The fix is off in this case, so nothing should differ from before.
6. If the cursor ever stays wrong over the rows (resize arrows, I-beam), note which step. That is the risk named in 1228: AppKit's `NSCursor.current` says arrow while the screen shows something else.

# Spec proposals

None.

# Questions

## Install for the live check?
From: this run. The fix is measured in the probe. Title and toolbar are checked offscreen. The cursor cases need the real app.
- [ ] A: Install (`make install`) after step 1 above. Bo runs the live check and reports which steps fail, if any.
- [ ] B: Not yet.

# Worth checking

- The fallback (skip only while key) is in the tested decision function. That it covers cases a–f is untested until the live check.
- In the fix run, the probe window also bridges title and toolbar, because it uses the app's view. The baseline window did not. The profile splits the cursor cost out; thread CPU mixes both.
- With `sceneBridgingOptions = .all`, the title still comes from the pages, as before; no window title is set in code. Only the offscreen test checks this.
- The baseline was built in a temporary worktree under the session scratchpad, removed after the run. Its bundle is gone; `b78b64d` rebuilds it.
