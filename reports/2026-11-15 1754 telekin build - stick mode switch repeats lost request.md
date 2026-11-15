---
type: report
description: "Switching the stick mode in Settings now reaches the Joy-Con even when the first request is lost and the Joy-Con stays silent."
created: 2026-11-15T17:54:58+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 9dea672f1b9bc10d24470f599ef7d1350a5022cd
agent: claude/claude-sonnet-5-5
---

# Result

Follow-up run to `2026-11-15 1753 telekin build - release tags set locally.md`: a stick mode switch whose request was lost no longer waits for the next stick input.

- Path checked by reading: Settings → `store.$state` watch (`AppDelegate`) → `JoyConHID.stickModeChanged` → `ModeMachine.stickModeChanged` → `requestMode`. The command is not dropped or delayed there; the write happens at once.
- Cause (inferred, not seen on a device): the only repeat of a lost `requestFull` ran on the next *simple report* (`receivedSimple`). A Joy-Con in simple mode sends reports only on change, so a lost request left it in simple mode until the next input. `tick` skipped the case (`awaitingFull`).
- Fix: `ModeMachine.tick` repeats `requestFull` while the precise mode is unconfirmed (at most once per second, ends on the first full report); `JoyConHID.stickModeChanged` runs one `tick` 1.5 s after the switch, the 10 s timer repeats it after that. Two new tests (red first, then green); 218 tests green, `make app` builds.
- Not checked on a real Joy-Con. Why the first request is lost is unknown (a send right after a mode change, or the Home LED write, are candidates). Switching to simple is not affected: full reports keep arriving and each repeats the request.

# Spec proposals

None.

# Questions

## Does the first request still get lost?
From: Bo's observation (build 176). If a switch still takes more than about 2 s after this fix, the log (`build/app.log`: "full mode requested … ok" lines) would show whether the write fails or the Joy-Con ignores it.
- [ ] A: Bo reports after trying the new build
- [ ] B: add a longer log of mode changes to find the cause

# Worth checking

- The repeat uses the existing 1 s rate limit; no new setting or constant.
