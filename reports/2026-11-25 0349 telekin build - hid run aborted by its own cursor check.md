---
type: report
description: The overnight hid run started after an hour of idle time but stopped at its first move, because the probe's own cursor check fired; no hover was measured.
created: 2026-11-25T03:49:43+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-opus-5-5
---

# Result

The overnight hid run started on its own at 03:48 after 3616 s of idle time, but stopped at its first HID move with `RESULT FAIL`. The cause is almost certainly the probe's own cursor check, not Bo. No hover, flicker or cost numbers came out of it, so the flicker lead is still unconfirmed.

Follow-up to `reports/2026-11-24 2229 telekin build - hid driver ready, blocked on accessibility.md`. Its questions were answered as follows: Accessibility was granted (A), and Bo agreed to the waiting run in their own words, relayed by the concept session.

Grant (measured, `8095cab`):
- **`--request-access`** opens the macOS dialog (`CGRequestPostEventAccess`) and exits.
- **First grant:** after it, the check still printed `may post events false`. The cause is unexplained. Both launches went through `open`, and there was one entry only.
- **Second grant:** Bo deleted the entry and I reran `--request-access` on the same bundle (CDHash `e4fd5da22fe5f4becd487da823b7f01e43ec759a`). After Bo granted it, the check printed `may post events true`.
- **Rebuild:** one `make probe-ui` rebuild gave the same CDHash and still printed `true`. That was the same code, though. Whether a grant survives a code change, which gives a new CDHash, is untested.

Overnight run (`build/probe-ui.log`, started without a rebuild, through the same `open -g -W -n …` call as `make probe-ui`, on the bundle that passed):

| Step | Result |
|---|---|
| Wait | Started 22:4x, idle 3616 s reached at 03:48:46, screen not locked |
| Gate | `HID idle 3617 s (needs 3600), may post events true` |
| Setup | not key, not active, accessory policy; 3 tracking areas; counters positive control ok; geometry as in earlier runs (7 rows, x 221–982) |
| idle (control) | 45 moves, 0 onHover calls, every counter 0, 3.95 ms CPU per move; real pointer at (1252.3, 503.8), outside the window, unmoved |
| Reach check (`window.sendEvent`) | 0 onHover calls, expected with the real pointer outside (2216 report) |
| hid, move 0 | aborted: `the cursor is at (1252.28515625, 576.23046875), not at the probe's (421.0, 627.0)`; cursor put back |

Why it aborted (read from the code and the log):
- The cursor at the abort, (1252.3, 576.2) top-left, is exactly the resting position the idle control logged, (1252.3, 503.8) bottom-left: 1080 − 503.8 = 576.2. So nobody moved the mouse. The cursor had simply not yet reached, or never reached, the posted point.
- `measure` posts a move, then calls `pause()`, and `pause()` runs `HIDDriver.check()` before its 40 ms sleep. That makes the check read `CGEvent(source: nil).location` immediately after `CGEvent.post(tap: .cghidEventTap)`. The post goes to the window server asynchronously, so the location is very likely still the old one. This is a bug in my abort check: it can fire on the probe's own first move.
- What this run does not separate (unverified): either the post landed a moment later (the race above), or the window server dropped it at 03:48, for example because the display was asleep. The log has no move after the abort, so it cannot tell which.

Not done:
- **No HID measurement**, so no per-move hit classes, no enters and exits against a clean pass, and no cost numbers. All three flicker candidates of the 2229 report stay as they were, and the fix proposed there (don't tie `allowsHitTesting` to hover) is still unconfirmed and not built.
- **I did not fix the check.** A fix changes the code, which gives a new CDHash, and a new CDHash may need a new grant (untested). Starting a second waiting run would also need a new go. Both are questions below.

# Spec proposals

None.

# Questions

## Fix the cursor check and run the waiting run again?
From: this run. The fix: compare the cursor with the last posted point only after the pause, just before the next post, and wait up to ~100 ms for the window server to catch up. Then a slow post no longer counts as real input, and a dropped one shows up as its own message ("posted move did not arrive") instead of "real input". A key, click or scroll still aborts at once.
- [ ] A: Yes: build the fix (with a test), run `--request-access` again if the new bundle reports `may post events false`, then start one more waiting run with Bo's go.
- [ ] B: Build the fix only; no run until Bo asks.
- [ ] C: Stop the HID approach; measure flicker with the in-process driver and Bo's pointer in the sidebar (`--visible --pointer-inside --driver=send`), which already measures.

## Keep the display awake for the waiting run?
From: this run. Whether a sleeping display drops posted moves is unverified. The probe could hold a display-sleep assertion during its 15 s window (`IOPMAssertion` is IOKit, which rule R5 keeps out of the UI module; `ProcessInfo.beginActivity(options: .idleDisplaySleepDisabled)` is Foundation). That only helps if the display is still on when the hour of idle time is reached; it does not wake a sleeping display.
- [ ] A: Add the Foundation activity during the run, and log the display state (`CGDisplayIsAsleep`) at the start, so the next run tells the two causes apart.
- [ ] B: Only log the display state.

# Worth checking

- I started the waiting run on the existing bundle without `make probe-ui`, through a script in the session scratchpad that makes the same `open` call. I did this so the CDHash that had the grant stayed the same. The script is not in the repo.
- The abort put the cursor back with `CGWarpMouseCursorPosition` to where it already was, and posted nothing else. The probe window was visible for a few seconds at 03:48 with the screen not locked.
- The cause of the first failed grant is still unknown. If it happens again after the fix's rebuild, deleting the entry and running `--request-access` again is the known way back.
