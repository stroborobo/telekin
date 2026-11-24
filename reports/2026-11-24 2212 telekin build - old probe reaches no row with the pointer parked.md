---
type: report
description: The pointer probe at 104518f also reaches no row when the real pointer is parked outside its window, so no later commit broke it; the coordinate conversion is ruled out.
created: 2026-11-24T22:12:13+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-opus-5-5
---

# Result

No later commit broke the pointer probe: the probe at `104518f`, unchanged, also reaches no row when the real pointer is parked outside its window. The probe is not restored, because there is nothing to restore to.

This is a bug run on the pointer probe and changes no spec. It does not follow up any one report. It re-checks the claims of reports 2140–2159 from the last proven commit.

Diff first: `git diff 104518f..HEAD` for `PointerProbe.swift`, `main.swift`, `Makefile` and `MappingRowView.swift` names these candidates:
1. The row-frame sweep (`9b3aaea`): points come from `onGeometryChange` `.global` frames instead of the fixed x = 600 column. Every run after `104518f` used it, and so did the reach check. That includes the focus run of the 2155 report.
2. No focus (`4fc06d3`, `9b3aaea`): accessory app, never key, alpha 0, window in the corner farthest from the pointer.
3. Smaller setup changes: the scratch subview the self-check adds to the host, `LSUIElement`, entitlements, the removed Bluetooth string.

Runs, all in this session, with the real pointer's position read before and after each (`+[NSEvent mouseLocation]` via JXA):

| Run | Setup | Pointer | Result |
|---|---|---|---|
| 22:08 baseline | `104518f` unchanged, worktree, key and active, visible | (1083,1080) on the menu bar, unchanged | send, post and CG each 70 moves, 0 onHover calls, every counter 0 |
| 22:10 rerun | the same | (1045,1080), unchanged | the same: 0 everywhere |
| 22:11 fake pointer | `main` `74f7036`, no focus, alpha 0, `--driver=send,fake` | outside the window throughout ((1326,304) to (1365,124); window x 0–1000) | idle 45/0, send 45/0, send + fake pointer 45/0, fixed sweep 70/0, fixed + fake pointer 70/0, reach check 0, every counter 0 |

Conclusions and their reasons:
- **The old probe does not reach rows on its own (measured).** Two runs of the unchanged `104518f` probe, with the pointer outside the window and the setup valid (key true, active true, policy regular, 3 tracking areas), produced 0 onHover calls and 0 of every counter. The premise "worked at `104518f`, broken later" fails for the condition "pointer parked". Without a positive control this does not show that synthetic events can never reach rows. It shows that `104518f` behaves exactly like `main` here.
- **Candidate 1, the coordinates, is ruled out (measured).** The geometry printout puts the row sweep (x 421, y 161–425, bottom-left) inside the 7 row frames (x 221–982, y 117–418, top-left in a flipped 560 pt host, no offset: host frame equals the content layout rect). The fixed x = 600 sweep, unchanged from `104518f`, crosses the same rows. Both sweeps reached nothing in the same run.
- **Candidate 2, focus, does not explain the difference either (measured).** The baselines were key and active and reached nothing. The rows' tracking areas are `activeAlways` (options 643 and 4225).
- **"The fake pointer has no effect" is NOT a result.** The new `fake` driver makes `+[NSEvent mouseLocation]` and `-[NSWindow mouseLocationOutsideOfEventStream]` return each synthetic point. It changed nothing, but no run has a positive control showing that this method could detect a hover. AppKit may read the cursor through another path (for example the window server) that the swizzle does not reach.

The remaining hypothesis (inferred, unverified), held by the concept session as well: synthetic in-process moves reach tracking areas only while the real pointer rests inside the window. Two observations fit it. Bo's sighting had the real cursor lying still over the deadzone row. The concept session's REACHED run recorded no pointer position, because that probe printed none and its log is overwritten. Every run with the pointer verifiably outside reached nothing. After three no-effect attempts I stopped changing the probe; the question below decides the next step.

What exists now:
- `Sources/Telekin/UI/PointerProbe.swift` (`74f7036`): `FakePointer` (the swizzle above; `FakePointer.real` keeps the true location for the abort guard and the window placement), a `fake` driver, a fixed-sweep control with the fake pointer, and `--driver=` taking a comma-separated list (`send,fake`). The plan check now counts the two fixed sweeps; all three drivers together exceed the 12 s plan limit, so pass a `--driver=` choice. `make test` (485) and `make check` green.
- `main`'s later fixes (15 s deadline, self-checks, test cleanup, DEBUG-only `.regular`) are untouched: none of them is the cause, since `104518f` without them behaves the same.

# Spec proposals

None.

# Questions

## Run the positive control with Bo's pointer inside the window?
From: this run's task (restore synthetic hover). No run has shown that a synthetic event can reach a row. The cheapest separating run: a visible, no-focus probe window (`make probe-ui PROBE_ARGS="--visible --driver=send,fake"`, with the abort guard switched off for this run). Bo rests the real pointer still on a row with no hover tint, then the sweep runs. If rows hover along the synthetic path, the pointer-inside hypothesis holds, and the probe needs the window under the real pointer (or must stay a tool Bo starts by hand). If nothing moves, synthetic events never reach rows, Bo's sighting needs another explanation, and hover can only be measured with the real pointer (live profile).
- [ ] A: Yes, prepare it; Bo gives the OK and parks the pointer on the window.
- [ ] B: No: stop the synthetic-hover approach and measure the hover cost only with the real pointer and a live profile.

## Where exactly was the real pointer during the sighting?
From: the task's known-good evidence. Was it inside the probe window (on the deadzone row) and still for the whole sweep? If yes, that run is already consistent with the hypothesis above and is no evidence of a broken commit.
- [ ] A: Inside the window, still
- [ ] B: Outside the window

# Worth checking

- The second baseline run (22:10) started on the concept session's first OK. The correction "start only on go" arrived after the run had finished. Bo may not have watched it.
- `FakePointer` and the `fake` driver stay in the probe although they showed no effect: without a positive control they are not refuted, and the positive-control run above needs them. Delete them if answer B wins.
- The `104518f` worktree lived in the session scratchpad and is removed. The baseline used the system `swift` (the repo has no `.envrc`), as `main` does.
