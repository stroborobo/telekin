---
type: report
description: "The released versions 1.0, 1.1.0 and 1.1.1 are marked with annotated git tags in the local repo."
created: 2026-11-15T17:53:15+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 9dea672f1b9bc10d24470f599ef7d1350a5022cd
agent: claude/claude-sonnet-5-5
---

# Result

Follow-up run to `2026-11-15 1751 telekin build - full mode held while a game runs.md`: three annotated tags set locally, nothing pushed, 1.1.2 not tagged (its review is due).

| Tag | Commit | Build number |
|---|---|---|
| `v1.0` | `750bc5e` docs(report): battery log written | 147 |
| `v1.1.0` | `c48974d` docs(report): version and overlay fixes | 160 |
| `v1.1.1` | `f0c0ff8` docs(report): glass tinted per mode | 176 |

# Spec proposals

None.

# Questions

None.

# Worth checking

- The build number is the commit count (`git rev-list --count`); the history has no merges, so each number names exactly one commit. At each of the three commits `Info.plist` holds the matching version (1.0, 1.1.0, 1.1.1), which confirms the pick.
- The commits are the last ones of each version's run (report commits), not the version bump commits (`00d1ad0` gave build 127, `2975cdd` the 1.1.0 bump), because the installed builds carry those later numbers.
