---
type: report
description: "Scrolling to the stick block for the first time costs 52 ms instead of 120 ms now that the slider has no tick marks."
created: 2026-10-24T22:10:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: d5d9cb0d44b91139bba65fd0f793c4a172cf0d92
agent: claude/claude-sonnet-5-5
---

# Result

The one-time hitch when first scrolling to the stick block fell from ~120 ms to ~52 ms. The tick-mark fix itself was already on main (`61e8909`, see `reports/2026-10-24 2155 build build - dead zone slider without tick marks.md`); the `tick:` variant does not remove the ticks, so the stepless slider is what is on main.

Probe (invisible window, 12 rows, release bundle, scroll to the end and back, layout and draw, 2 runs):

| | first scroll to end | later scrolls |
|---|---|---|
| before (`690fc0a`, `step: 1`, ~100 ticks) | 120–122 ms | 17–23 ms |
| after (`41aa641`, no `step`) | 52 ms | 17–23 ms |

Probe code: the `scrollend` mode (not kept as a file; it is the `follow` probe's scroll step with timing around scroll, layout and draw).

# Spec proposals

None.

# Questions

None.

# Worth checking

- The remaining ~50 ms is the first use of the `Slider` and the segmented control; a one-time cost, below noticeable for a scroll.
