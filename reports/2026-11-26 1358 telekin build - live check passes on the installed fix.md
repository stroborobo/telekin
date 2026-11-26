---
type: report
description: The cursor fix is installed, and an automated check of the installed app confirms that the arrow comes back over the rows in every case Bo would have tried by hand; Telekin's CPU while sweeping the rows dropped about 12 %.
created: 2026-11-26T13:58:05+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-opus-5-5
---

# Result

The cursor fix is installed in `/Applications`, and Bo's live check from report 1313 now runs by itself: `make live-check`. On the installed fix build, every automated cursor case passes. The arrow comes back over the rows after the resize edge, after a row menu, after another app's I-beam and after ⌘⇥ away and back. Title and toolbar are intact, and Bo's settings file was never touched. Case c (recording sheet) stays manual.

Follow-up to `reports/2026-11-26 1313 telekin build - settings window no longer re-sets the arrow cursor.md`. Bo, relayed by the concept session, asked for an automated check and later gave a standing go for moving the cursor while away. The concept session confirmed that this go covers the install.

## The checker (`make live-check`)

`--live-check` is a debug-only mode of the probe bundle ([LiveCheck.swift](../Sources/Telekin/UI/LiveCheck.swift)), run by [tools/live-check.sh](../tools/live-check.sh). It drives the **installed** app from outside:
- **Opening Settings:** through Accessibility, the way Bo does: the status item, then its "Settings…" entry. Telekin is brought to the front with Settings key.
- **Reading:** it finds the rows by their "Enabled" switches, and checks the window title and the toolbar's "Add Mapping" button.
- **CPU:** Telekin's whole-process CPU (`proc_pid_rusage`, Mach ticks converted) over 3 s at rest, then over 10 s while the real cursor sweeps the rows. The sweep is HID posts at about 58 moves per second over a fixed 180 pt in window coordinates.
- **The shown cursor:** a fingerprint (hot spot, size, pixel hash) of `NSCursor.currentSystem`, compared with the arrow and the I-beam. Its positive control is the window's resize edge, which must not read as the arrow; it reads `other(hot 12,9 size 24x18)` in every run. The basis is [probe/cursor-current-system.swift](../probe/cursor-current-system.swift).
- **Cases**, each followed by moving onto the rows; the rows must show the arrow:
  - **a:** the window's resize edge.
  - **b:** a row menu opened through Accessibility and closed with a posted Escape.
  - **d1:** the probe's text window with Settings key.
  - **d2:** the probe in front showing the I-beam, then Telekin back in front.
  - **e:** a posted ⌘⇥ away, then back.
  - **f** is reported only: the rows while Telekin is not in front.
- **Safety:**
  - Every run waits for 5 s without input and stops at the first real key, click, scroll or mouse move.
  - The checker never clicks: the rows have switches and delete buttons.
  - It reads only the settings file's date and size, never its content. A changed date fails the run.
  - At the end it closes Settings if it opened it, brings back the app that was in front, and puts the cursor back.
- **`INSTALL=1`:**
  1. `make app`.
  2. The check on the installed build.
  3. A copy of that build to `build/Telekin-before-install.app`.
  4. `make install`.
  5. The check again.

  The install is skipped when the first check could not run through (Bo's input, no grant, deadline).
- **`DRY=1`:** what needs no focus, window or cursor move: the grants, Telekin's status item, the CPU reading against `getrusage` (300 against 300 ms), the cursor reading, and the page reading on an invisible window of the probe's own.

## Results (13:56, the last pair, `make live-check NOBUILD=1 INSTALL=1 LIVE_ARGS="--min-idle=5"`)

| | Before: installed 1.5.0 (binary of 2026-11-24 19:44) | After: fix build (`308c795` code, HEAD `4212660`) |
|---|---|---|
| Title / "Add Mapping" | "Joy-Con (R) – Not Connected" / yes | same / yes |
| Rows found through Accessibility | 2 (only 2 switches exposed) | 9 |
| CPU at rest | 0.7 ms/s | 0.3 ms/s |
| CPU while sweeping (whole process) | 217.8 ms/s, 3.75 ms per move | 191.4 ms/s, 3.30 ms per move (−12 %) |
| Start / resize edge (control) | arrow / other | arrow / other |
| a, b, d1, d2, e | arrow in all five | arrow in all five |
| b: menu opened | yes | yes |
| d2: I-beam before | set by the probe (see below) | set by the probe |
| e: in front after ⌘⇥ | Safari | Safari |
| f: rows, Telekin not in front | iBeam (Safari's cursor stays) | arrow |
| Settings file | unchanged (2026-11-24T10:38:39Z, 13558 bytes) | unchanged |

Conclusions and their reasons:
- **The fix breaks none of the cursor cases (measured).** On the installed fix build, all five automated cases end with the arrow over the rows, d2 included. In d2 the I-beam was on screen, set by another process, when Telekin came back. That is the risk named in 1228, and it did not happen. The reading is valid: its positive control (resize edge) read `other` in every run. The before build passes the same cases, so the checker does not just pass everything: it was able to see the resize and I-beam cursors.
- **CPU while sweeping dropped by 0.45 ms per move (measured, one run each).** That is less than the probe's ~1 ms (1313) for three reasons. This is the whole process, not the main thread. A 180 pt sweep at 58 moves per second crosses a row only every ~5 moves. And 1.5.0 differs from the fix build by 25 more source commits since Nov 24, not only by the fix. The runs before this pair had different sweeps and are not comparable. So only this one pair counts, and its noise is unknown.
- **Case f differs (measured, report only):** with Safari in front, 1.5.0's rows kept showing Safari's I-beam, and the fix build showed the arrow. Neither is wrong: Telekin is not in front, and the fix is off then (the window is not key).

What did not work as planned, and what replaced it:
- **The probe's text view showed no I-beam** even with the probe in front, key, and the text view first responder (`text_area_probe_front: arrow` in every run). The probe then sets `NSCursor.iBeam` itself, labelled `text_area_ibeam_set_by_probe: iBeam`. That is the state d2 needs: a cursor another app set. Why the text view's own cursor rect did not take is not known.
- **⌘⇥ back is not possible:** Telekin is not in the ⌘⇥ switcher (no Dock icon). "Back" is an activation through Accessibility, as a click on the window would do.
- **Case c is not automated:** the recording sheet opens only with a connected Joy-Con (`startRecording` needs `connected`), and "+" would add a row to Bo's settings.

Bugs found and fixed on the way (all in the checker or tests, none in the app):
- `2bf153e`:
  - The after-install check stopped at its idle gate: the check's own posted events count as input. The script now waits 8 s.
  - The skip tests of 1313 passed only by test order: without `NSApplication.shared`, `NSCursor.arrow` and `.iBeam` are both a null pointer, so "identical". The suite now creates the app first.
- `4bd3ddb`: an Accessibility call into the own process is answered on the calling thread. From a background thread, SwiftUI then updated views off the main thread ("modifying the autolayout engine from a background thread") and the dry run hung, 2 times in 3. Such calls now run on the main thread: 5 of 5 dry runs pass.
- `aa0746c`, `4212660`: the CPU sweep first followed the rows found. 1.5.0 exposes only its last 2 switches, so the sweep covered 2 rows or 63 pt. It now covers fixed window coordinates.
- `36dda5f`: `make -q` always called the release build stale, because `swift build` does not relink when only debug code changed. The script now runs `make app` itself (11 s with nothing to compile).

State:
- **Installed:** `/Applications/Telekin.app` is the fix build (binary of 2026-11-26 13:56:55), running.
- **1.5.0 copy:** `build/Telekin-before-install.app` holds 1.5.0 from the last pair. To go back, as long as `make clean` hasn't removed it:
  1. `pkill -x Telekin`
  2. `rm -rf /Applications/Telekin.app`
  3. `ditto build/Telekin-before-install.app /Applications/Telekin.app`
  4. `open /Applications/Telekin.app`
- **Tests:** `make test` passes 485 + 24 tests; `make check` is green.

# Spec proposals

None.

# Questions

## Keep the hover-variant switches?
From: 1313 ("remove nothing else yet … until Bo's live check"). The live check has now run automatically and passed. The switches (`HoverVariants`, `--hover-variants=`) serve only the probe.
- [ ] A: Bo tries the installed build by hand for a while; remove the switches after that.
- [ ] B: Remove them now, in a follow-up run.
- [ ] C: Keep them as measuring tools.

# Worth checking

- The checker ran several times while Bo was away: 5 before/after pairs or single checks. 1.5.0 was put back from a copy 3 times between them. It opened and closed Settings, the row menu, a small window bottom left, and ⌘⇥ to Safari. The settings file's date and size were the same before and after every run.
- The CPU comparison rests on one run per build, with builds that differ by more than the fix.
- The sweep coordinates (window top + 135 pt, x + 375 pt) fit a 1000 × 520 window with these settings. With other settings or another window size, the sweep may not cover rows. The cursor cases use the rows found through Accessibility and do not depend on this.
- Reading the settings file's date and size is metadata only. The project rule says probes never read or write that file; the checker never opens it.
