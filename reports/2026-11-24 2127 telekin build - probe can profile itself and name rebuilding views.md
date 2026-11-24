---
type: report
description: "The pointer probe now says which views rebuild tracking areas per move and how its CPU splits between send call and display cycle, and make probe-ui PROFILE=1 records a Time Profiler trace of the sweep; written, not run."
created: 2026-11-24T21:27:43+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

Prepared, not run. `make test` and `make check` green. Follow-up to `reports/2026-11-24 2118 telekin build - pointer probe has no Bluetooth purpose string.md`, using the live result of the concept session (REACHED with window.sendEvent and NSApp.postEvent, ~3.4 ms per move, tracking updates ~0.77 per move, no hover variant removes it).

New probe output (`Sources/Telekin/UI/PointerProbe.swift`), per reached driver, two more `PROBE pointer:` lines:
- `CPU per move X ms, of it in the send call Y ms, in the display cycle after it Z ms`: separates the synchronous event handling from the display-cycle work (where the live profile put tracking areas and layout).
- `per move, updateTrackingAreas by class: …; added: …; removed: …; layout by class: …`: the four biggest view classes of each, per move. New hooks on `NSView.addTrackingArea:` and `removeTrackingArea:` (public API, so rebuilds show even where a subclass overrides `updateTrackingAreas` without calling super, which the old counter missed).
- `--sweeps=N` repeats the sweep (more moves for a profile; counts stay per move).

Profiling: `make probe-ui PROFILE=1` (`tools/probe-profile.sh`; `tools/probe.entitlements` adds `get-task-allow` to the probe's ad-hoc signature so xctrace may attach):
1. Starts the bundle with `open` (never `xctrace --launch`, which hung), with `--profile-go=build/probe-go`; after the setup check the probe prints `waiting for …` and waits (at most 30 s) for that file.
2. The script attaches `xctrace record --template 'Time Profiler' --attach <pid> --time-limit 25s`, waits 4 s, creates the file; the sweep (10 sweeps) runs inside the recording.
3. Limits: xctrace watchdog kill after 45 s, wait for the probe's RESULT line at most 60 s, and an EXIT trap that kills the probe in every case. Trace: `build/probe-ui.trace` (open in Instruments), xctrace log `build/xctrace.log`. `make clean` removes both.
`PROBE_ARGS="--hover-variants=all"` adds launch arguments to either mode. The probe stays off Bluetooth (usage string removed, previous report). CLAUDE.md "UI performance" updated.

Run later, on Bo's word:

```bash
make probe-ui                 # counts, class histograms, CPU split
make probe-ui PROFILE=1       # the same plus the trace
```

# Spec proposals

None.

# Questions

None.

# Worth checking

Not verified without running it:
- That `xctrace --attach` works on this ad-hoc signed bundle with `get-task-allow` (the earlier hang was with `--launch`; if attach also hangs, the watchdog ends it after 45 s and the probe's counts are still printed).
- That the 4 s head start is enough for xctrace to be recording before the sweep; a short trace start would only lose the first samples.
- The new swizzles of `addTrackingArea:`/`removeTrackingArea:` add a little cost per call; they are in every probe run, also the CPU ones. The class names printed are what AppKit calls them (SwiftUI's private views).
- No signposts: `os` is outside the UI import rule R5, and the CPU split plus Time Profiler cover the same question without it.
