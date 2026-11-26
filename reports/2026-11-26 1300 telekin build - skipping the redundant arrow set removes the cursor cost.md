---
type: report
description: With Bo's custom pointer the redundant arrow sets cost about 5 ms each again, and a probe variant that skips them removes that cost completely without changing hover; the recommended fix is that skip in the app's settings window.
created: 2026-11-26T13:00:56+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-opus-5-5
---

# Result

With Bo's custom pointer back, each redundant arrow set costs about 5 ms again. A probe variant that skips the set when the arrow is already current removes all of it: 0 cursor sets, 0 samples in `-[NSCursor set]`, and the same hover. Recommended fix: build that skip into the app's settings window (option A of the 1228 report).

Follow-up to `reports/2026-11-26 1244 telekin build - cursor set cost gone in repeat and control alike.md`. Its question was answered A: profile the 1222 setup again with the custom pointer restored. Bo restored the pointer, and the concept session relayed Bo's go for further runs. It also asked that the probe park the cursor itself.

Built (`b78b64d`; `make test` 485 + 15, `make check` green):
- **The probe parks the cursor itself.** Before the idle control, an HID run warps the cursor to the main screen's corner away from the window. It restores the saved position at the end and on every abort path. The restore prints no line, so only the park is in the logs.
- **`--skip-same-arrow` (probe only).** The probe's hosting view overrides `cursorUpdate(with:)`. It returns when `NSCursor.current === NSCursor.arrow` and logs `skipped: arrow already current`. Otherwise it calls super.

## The answer to 1244: does the cost come back with Bo's pointer? Yes (measured)

Three profiled runs of the 1222 setup (`--driver=hid --min-idle=5`, focus, 5 sweeps, hit log on), all with the custom pointer:

| Run | Bundle | Cursor sets | `-[NSCursor set]` samples | `_AXFMouseCursorGenerator` | ms per set |
|---|---|---|---|---|---|
| 1222 | `5067d47c` | 39 | 231 | 228 | 5.9 |
| 12:4x, after restore | `ebf7aa19` | 41 | 203 | 199 | 5.0 |
| 12:5x baseline, this run | `3490bfd1` | 40 | 193 | 193 | 4.8 |

The restored run's AXF samples are spread over all sweeps (time slices 11, 35, 48, 37, 36, 35), as in 1222. So the cost is not a one-off cache fill. The 12:42 and 12:44 runs with 0 samples ran while the prefs said default. The cost follows the pointer setting the app reads, not a cache.

## The variant against the baseline (measured)

Both runs were back to back at about 12:58, on the same prebuilt focus bundle (CDHash `3490bfd15155c9d7c52ceb9dbda5f312c5a9fee8`, grant `may post events true`). Command: `make probe-ui NOBUILD=1 PROFILE=1 FOCUS=1 PROBE_ARGS="--driver=hid --min-idle=5"`, the second with `--skip-same-arrow` added. Both gave `RESULT PASS`. In both, the window was key, the app active, the display awake, and the cursor `parked at (20.0, 20.0)`. The idle control saw 0 hovers and 0 cursor sets.

| | Baseline | `--skip-same-arrow` |
|---|---|---|
| Moves / row onHover | 225 / 60 | 225 / 60 |
| Tracking updates per move | 2.82 | 2.82 |
| Layout per move | 0.13 | 0.13 |
| Cursor sets | 40 (all `arrow (already current)`) | 0 (41 `skipped: arrow already current`) |
| CPU per move (idle) | 4.55 ms (1.47) | 3.92 ms (1.44) |
| CPU per move minus idle | 3.08 ms | 2.48 ms (−0.60, −19 %) |
| Trace samples besides the probe's hit-test log | 531 | 383 (−148, −0.66 ms per move) |
| `-[NSCursor set]` | 193 | 0 |
| `_AXFMouseCursorGenerator` | 193 | 0 |
| `setCursorForMouseLocation:` (incl. the set) | 230 | 35 |
| Tracking-area update (incl. the set) | 245 | 52 |
| Layout (`_layoutViewTree`) | 155 | 171 |
| SwiftUI graph update | 66 | 76 |

Conclusions and their reasons:
- **The skip removes the whole cursor cost (measured).** Sets and AXF samples drop from 193 to 0. The positive control is the baseline right before it, with the same bundle, pointer and setup.
- **Hover is unchanged (measured).** Hovers, tracking updates and layout per move are the same in both runs.
- **No other cost moves (measured, within noise).** Layout and the SwiftUI graph differ by about 10 %, both ways in earlier pairs.
- **What is left is about 1.7 ms per move** (383 samples over 225 moves): layout, the SwiftUI graph and the CA commit around them. As in 1243, no single redundant step stands out there.

## Fix recommendation: A, adapted to the app

The settings window is built with `NSHostingController(rootView: SettingsView(...))` ([AppDelegate.swift:126](../Sources/Telekin/AppDelegate.swift)). The probe's variant replaces the hosting view itself, which an `NSHostingController` does not allow by subclassing. Two ways:

1. A plain `NSViewController` (or the window's `contentView`) with an `NSHostingView` subclass that has the probe's `cursorUpdate(with:)` override. That is the measured variant, about 15 lines.
2. Keep the `NSHostingController` and set its `view` to the subclass in `loadView()`. That is smaller in the window code, but `NSHostingController`'s handling of a replaced view is unverified.

I recommend 1: it is what was measured. Test-first: the skip decision becomes a pure function (current cursor, cursor to set → skip or not) with unit tests. Afterwards, measure with the same pair of runs on Bo's custom pointer: cursor sets should be 0 and `-[NSCursor set]` should have 0 samples.

The risk from 1228 stays. If AppKit's `NSCursor.current` says arrow while the screen shows another cursor (for example after another app or a text field changed it without AppKit noticing), the arrow is not restored until the next real cursor change. In the probe I saw no case of it. A live check after the fix should cover moving the pointer from a text field in the settings window onto the rows.

# Spec proposals

None.

# Questions

## Build the fix?
From: this run. A removes the measured cost (about 0.6 ms of 3.1 ms per move with Bo's pointer). Users with the default pointer gain nothing measurable and lose nothing.
- [ ] A: Build option A as recommended (test-first, own hosting view in the settings window), then measure it with the same profiled pair and a live check by Bo.
- [ ] B: Leave it. The remaining hover cost (about 1.7 ms per move) is ordinary SwiftUI work.

# Worth checking

- The cursor restore at the end prints no line. That it put the cursor back is from the code, not from the logs.
- I ran two pointer-moving runs in Bo's absence, as the go allowed. Each started only after 5 s without input. Nothing outside the probe app changed. Bo's pointer settings were not touched.
- The per-set time in this run (4.8 ms) is lower than in 1222 (5.9 ms). The pointer settings are those Bo restored; whether size or colours differ slightly from 1222 I did not check.
- CPU per move and trace samples disagree slightly (−0.60 against −0.66 ms per move). Thread CPU is the noisier of the two (1243).
