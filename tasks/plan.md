# Implementation Plan: Telekin 1.7.2, drop highlight as one element

Same snapshot (`507d595`), no spec change. The area's fill stayed a `.background` behind the opaque cards; only the outline was in front.

- T1 `dropArea`: fill and outline in a single `.overlay`, `allowsHitTesting(false)`, fill translucent.
- T2 Snapshot `device-list-drag` tall (900x1100), a row hovered; before/after PNGs; version 1.7.2, docs, report.

Open questions: none.
