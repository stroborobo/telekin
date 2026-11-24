---
type: report
description: "First no-focus probe run: an invisible, click-through, never-key window got NO EFFECT from both event drivers; the next variants (clickable or visible window) were denied by the permission classifier, so step 1 is open."
created: 2026-11-24T21:46:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

Step 1 of the task (no-focus experiment) is not settled; steps 2 to 5 were not started, as ordered ("if step 1 fails, report before going on"). Follow-up to `reports/2026-11-24 2131 telekin build - profile run fits its time budget.md`.

Changed (uncommitted work is committed with this report, `make test` and `make check` green):
- `main.swift`: the special `.regular` policy for `--pointer-probe` is gone (the DEBUG-code-in-release finding); the app is `.accessory` as always.
- Makefile and `tools/probe-profile.sh`: the probe starts with `open -g` (background), and the bundle keeps the real `LSUIElement`.
- `PointerProbe.swift`: no `NSApp.activate`, no key window, no active/key checks; the window is ordered with `orderFrontRegardless`. Default: `alphaValue = 0` and `ignoresMouseEvents = true`. Flags `--clicks` (mouse events on) and `--opaque` (alpha 1) exist for the experiment.

Run 1 (the only one done, 12.6 s, nothing visible, app never active): setup valid (3 tracking areas, window ordered), activation policy 1 (accessory). Idle control all 0. `window.sendEvent` and `NSApp.postEvent`: 70 moves each, row onHover calls 0, layout, tracking updates and cursor sets all 0, so NO EFFECT, RESULT FAIL.

What this does and does not show: the window was invisible and set to ignore mouse events, so the run is confounded. I changed three things at once relative to the run that reached the rows (key and active window, visible window, mouse events on). I cannot say which one tracking needs. The tree had 3 tracking areas, the earlier valid run had 6; the missing ones may belong to the sidebar or only appear for a visible or key window (guess).

Stopped at: I tried the next two variants, `--clicks` (invisible, mouse events on) and `--clicks --opaque` (visible window on screen), and the permission classifier denied the command. I did not retry or work around it. Both variants let a window of the probe sit under Bo's real pointer or show on screen, which the "never takes focus" permission may not cover.

# Spec proposals

None.

# Questions

## Which no-focus variants may the probe run?
From: the follow-up task, step 1. The window must be able to see events without taking focus; both remaining variants put a window on Bo's screen area.
- [ ] A: Invisible (alpha 0) but clickable, placed on the screen corner farthest from the real pointer, only while the pointer is outside it (the probe checks first and aborts otherwise).
- [ ] B: Visible window, placed the same way, 15 s at most.
- [ ] C: Neither: keep the key and active window of the earlier run, run only when Bo agrees (it gave PASS at 104518f).

# Worth checking

- Wording per the correction: no driver is known to have moved the real cursor; the CG driver is dropped only because it reached no row. The sentence in `CLAUDE.md` "UI performance" and the comment in `PointerProbe.swift` still say it moved the cursor and are fixed in the next run (not touched here to keep this report's change small).
- The earlier REACHED may have been the real pointer lying over the deadzone row (Bo's note): the self-checks of step 3 (pointer outside the window, idle hovers 0) are needed before any number counts.
