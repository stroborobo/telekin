---
type: report
description: "Nothing new for users: with lazy rows on main the stick block's Slider no longer slows the first opening, so the step and deferral changes were not made."
created: 2026-10-24T21:40:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: d5d9cb0d44b91139bba65fd0f793c4a172cf0d92
agent: claude/claude-sonnet-5-5
---

# Result

No app change in this run; main stays at `74e2512` (lazy rows restored, press fix, controller reset). Follow-up to `reports/2026-10-24 2126 build build - press no longer redraws rows.md`.

First opening, window step, 12 rows, 3 runs, release bundle, on current main:

| Variant | ms |
|---|---|
| main | 224–239 |
| `Slider` without `step: 1` | 248–294 |
| stick block mounted one frame later | 235–272 |

- The `step: 1` guess is wrong: removing it gains nothing (slightly slower, within noise).
- Deferring the stick block also gains nothing now: the lazy list does not build the footer at the opening (it sits below the fold), so the ~175 ms `Slider` cost measured on the eager list (2121 report) is no longer on the opening path. The deferral patch stays in `probe/`, not applied.
- Whether the `Slider` cost appears when the user first scrolls to the stick block was not measured; it would be paid then, once, as a short hitch at most.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Not applied on purpose: both candidates measured no gain on the lazy list, so nothing was built "test-first".
- Bare `Slider` with and without `step` in an empty view was not timed (optional item, moot after the above).
