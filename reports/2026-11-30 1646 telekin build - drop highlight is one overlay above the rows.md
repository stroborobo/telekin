---
type: report
description: "The drop highlight of a list area is one translucent element above the rows: the fill is no longer hidden behind the cards."
created: 2026-11-30T16:46:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 507d595aa091f18287dafe407c335d36f43df39a
agent: claude/claude-sonnet-5-5
---

# Result

While a row is dragged inside an app's view, the area under the pointer gets its tint and its outline above the rows, so the rows stay readable under a light accent tint. Follow-up to `reports/2026-11-30 1625 telekin build - drop rule shared, area outline visible, drag end clears.md`.

- Cause: in 1.7.1 only the outline was an `.overlay`; the fill stayed a `.background` of the area, behind the opaque full-width cards, so only the outline showed in the real app.
- Fix: `dropArea` in `Sources/Telekin/UI/LayerList.swift` draws fill and outline as one `RoundedRectangle` in a single `.overlay`, `allowsHitTesting(false)`, fill at 15 % accent. No background part is left.
- Snapshot `device-list-drag` is now 900x1100 (bottom edge visible) with a row hovered. Debug build, throwaway home, never in front; the installed app was not started.
  - Before (fill hidden behind the cards): `reports/images/1.7.2-device-list-drag-before-light.png`
  - After (tint over all rows, outline on four sides): `reports/images/1.7.2-device-list-drag-after-light.png`
- Version 1.7.2; README and `docs/DECISIONS.md` updated. 531 core tests, `make check` and `make app` pass.
- Absolute paths: `/Users/bo/src/stroborobo/telekin/reports/images/1.7.2-device-list-drag-before-light.png`, `/Users/bo/src/stroborobo/telekin/reports/images/1.7.2-device-list-drag-after-light.png`.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Live drag in the installed app: the tint over the rows (15 % accent) is taken from the old fill value; judge its strength by eye.
- The offscreen snapshot sets the highlight directly; it cannot show a live drag.
