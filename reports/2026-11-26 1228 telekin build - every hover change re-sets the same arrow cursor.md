---
type: report
description: The probe now logs every cursor set and layout pass per move; at each row hover change, AppKit sets the arrow cursor again although it is already showing, and on this Mac each such set redraws the custom pointer.
created: 2026-11-26T12:28:42+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-opus-5-5
---

# Result

Every cursor set during hover sets the arrow, and the arrow is always already the current cursor: 17 of 17 sets in the run were redundant. They come once per row hover change, from a `cursorUpdate:` that starts at the view under the pointer and climbs to the window's root hosting view, which then sets the arrow. The 1222 profile showed that each such set redraws the custom pointer (about 6 ms). So the main hover cost on this Mac is a cursor change that changes nothing.

Follow-up to `reports/2026-11-26 1222 telekin build - hover cost is the custom cursor redraw.md`. Its first question was answered A (log cursor sets and layout passes per move). The second (a control run with the default pointer) is with Bo.

Built (`0eb8a74`, `f5e69f8`; `make test` 485 + 15, `make check` green):
- **Per move, each cursor set:** which `NSCursor` it is, whether it was already `NSCursor.current` (`already current` / `changes`), and the chain of `cursorUpdate:` calls it came from. The hook sits on `NSView`'s and `NSSplitView`'s `cursorUpdate:`, so it sees subclasses that call super.
- **Per move, each layout pass:** view class, duration, size, nearest SwiftUI hosting view.
- **`--no-hit-log`:** skips the probe's own per-move hit test. In a no-focus dry run, idle CPU fell from about 2.4 ms per move to 0.14 ms.
- **The self-check now covers both logs:** the scratch layout, plus setting the current cursor again, which changes nothing on screen. Its line: `cursor log arrow (already current) via no cursorUpdate; layout log NSView 0.00 ms 10x10 …`.

Path checked before the go: `make -n` of the exact command; a no-focus dry run with an invisible window (it aborted near the end when Bo's pointer entered the window, which is the guard working); the focus bundle built in advance (CDHash `ebf7aa19302962dc4b0e92eba692a7b000b8e0d4`) and its grant (`may post events true`).

The run: 12:28, `make probe-ui NOBUILD=1 FOCUS=1 PROBE_ARGS="--driver=hid --min-idle=5 --no-hit-log --sweeps=2"`. Idle was 6 s, the display awake. The window was key, the app active, regular policy, 3 tracking areas. The real pointer was outside the window at (839.6,733.3), and the idle control saw 0 everything. Result: `RESULT PASS`.

| Driver | Moves | Row onHover | Tracking updates per move | Layout per move | Cursor sets | CPU per move (idle) |
|---|---|---|---|---|---|---|
| idle (control) | 45 | 0 | 0 | 0 | 0 | 0.72 ms |
| `CGEvent.post(cghidEventTap)` | 90 (2 sweeps) | 24 (12 / 12) | 5.24 | 0.13 | 17 | 3.97 ms (3.84 ms in the display cycle) |

What the per-move log shows:
- **Hover is clean again:** each sweep has the same 8 hover changes (`+1387`, `-1387 +57F5`, … `-45CD`), one enter and one exit per row.
- **Exactly one cursor set at each hover change, and none elsewhere:** moves 0, 1, 7, 13, 19, 27, 33 and 39, then the same in sweep 2 (16), plus 1 at the start.
- **Every set is `arrow (already current)`.** None of the 17 changed the cursor.
- **The chain of every set is the same:** `PlatformGroupContainer` > `DocumentView` > `HostingClipView` > `HostingScrollView` > `PlatformContainer` > `NSHostingView<…ColumnView…>` > `_NSSplitViewItemViewWrapper` > `NSSplitView` > `NSSplitView` > `NSView` > `AppKitPlatformViewHost` > `NSHostingView<…SettingsView…>`. The `cursorUpdate:` goes to the view under the pointer and is passed up, through super calls, to the root hosting view. Nothing on the way claims the cursor, so the arrow is set at the end. The 1222 profile shows where this starts: `_NSTrackingAreaAKManager displayCycleUpdateStructuralRegions` → `setCursorForMouseLocation:`. In the display cycle after a hover change, AppKit re-evaluates the cursor at the pointer.
- **Layout passes are not the time:** 12 passes, all `_NSGraphicsView` 763×36 (row-sized) in the `ColumnView` host, each 0.00 ms in `layout`. The layout time of the 1222 profile (159 ms in `_layoutViewTree`) is therefore not in these views' `layout`. It is most likely in the hosting views' own layout, which overrides `NSView.layout` without calling super, so the hook does not see it (`hosting 0`). That is inferred, not measured.
- **Tracking updates per move vary between runs:** 1.18 (1222, pointer inside at the start, 6 areas), 5.24 here (pointer outside, 3 areas), 9.27 (1158, no focus). They depend on the starting state and are not the cost.

The cause, as far as measured:
1. A row's hover change updates the SwiftUI view, and the next display cycle invalidates AppKit's tracking regions (measured: profile stack).
2. AppKit then re-evaluates the cursor at the pointer and sends `cursorUpdate:` up the view chain. The root hosting view sets the arrow (measured: this log).
3. The arrow is already showing, but `-[NSCursor set]` still goes to the window server's cursor code. With this Mac's enlarged, recoloured pointer, `_AXFMouseCursorGenerator` renders a new image every time: about 6 ms, 40 % of the hover time (measured: the 1222 profile). That a default pointer would be much cheaper is inferred; the control run is pending.

Fix options (none built, as agreed). The cheapest that removes the cost is first:
- **A: Skip a redundant arrow set at the root.** Telekin's settings window gets a hosting view whose `cursorUpdate(with:)` returns when `NSCursor.current === NSCursor.arrow` and nothing below claimed the cursor, and otherwise calls super. This removes all 17 sets of this run. It is about 10 lines, in the window setup only. Risk: if AppKit's idea of `NSCursor.current` and the cursor on screen disagree (for example after another app changed it), the arrow would not be restored until the next real change. A fallback is to skip only while the window is key and the last set was by this window.
- **B: Fewer structural-region updates.** Replace the per-row `onHover` with one `onContinuousHover` on the list, which works out the row from the location. Then a hover change no longer changes per-row tracking regions. Whether AppKit still re-evaluates the cursor is unknown; this is a bigger change to the rows, and its effect is unmeasured.
- **C: Leave it.** The cost hits users with a customized pointer (Accessibility > Display > Pointer). Bo is one of them.

# Spec proposals

None.

# Questions

## Which fix to build?
From: this run. Option A removes the measured cost at its last step, independent of the pointer setting. Option B would remove it earlier, but its effect is unknown.
- [ ] A: Build option A (test-first where a test can see it), then measure with the same run (the cursor sets should drop to 0, and CPU per move should drop by about the cursor share).
- [ ] B: First a probe variant of option B, measured against this run.
- [ ] C: Leave it; no fix.

# Worth checking

- The custom-pointer share (about 6 ms per set) comes from the 1222 profile. This run logs which cursor and why, but it is not profiled. The default-pointer control is with Bo.
- `NSCursor.current` was compared inside the hook, before the original `set` ran. "already current" means AppKit's current cursor, which here is the arrow.
- The layout hook only sees views that reach `NSView.layout`. The hosting views' layout time stays unattributed (inferred above).
