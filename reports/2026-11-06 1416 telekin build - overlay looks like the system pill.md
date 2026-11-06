---
type: report
description: "The battery overlay is now a 235 × 52 pt glass pill under Telekin's own menu bar item, shows the Joy-Con picture and waits 4.5 s after a connect so macOS's own pill goes first."
created: 2026-11-06T14:16:38+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 32ea3e59816bc51b2f7245a394f061c4566f002d
agent: claude/claude-sonnet-5-5
---

# Result

The battery overlay now matches the system pill's measurements and glass, and appears after the system pill on a connect. Version 1.1.1; 203 unit tests green; `make app` builds. Not tried with a real Joy-Con: acceptance is Bo's live check (spec: 1.1.1 is done only then).

What changed (all in this run's commits):
- `Sources/TelekinCore`: `Config.overlayConnectDelay` (4.5 s); `Output.showConnectionOverlay(…, delay:)`: 4.5 s for the first read after a connect, 0 for a drop to 2 or 0. Test added for both.
- `Sources/Telekin/ConnectionOverlay.swift`: capsule 235 × 52 pt; glass through `Glass` (the only place that calls the private `set_variant:` on `NSGlassEffectView`, fallback style `regular`, pre-macOS 26 a blur); content per `UI.yaml`: Joy-Con SVG icon (30 pt high, 18 pt from the left), two centred lines (12 pt semibold name, 12 pt regular "Battery" / "Battery Low" / "Battery Empty"), ring 35 pt / 3.5 pt stroke, 8 pt from the right, `systemRed` when low else `systemGreen`; placed centred under Telekin's status item (`StatusMenu.itemFrame`), 10 pt below the menu bar, clamped to the screen. A newer show replaces a pending or showing one.
- Joy-Con SVGs: loaded at runtime with `NSImage`; `Makefile` copies them from `spec/files/` into the bundle (`JoyConLeft.svg`, `JoyConRight.svg`); other device types get the controller SF Symbol.
- `Info.plist` 1.1.1; README updated; `AppDelegate.store` is now lazy so the debug probe modes never open Bo's settings file.
- Debug-only probes (`probe/README.md`): `--overlay-demo`, `--glass-sheet`.

Screenshot check (real panel, `screencapture`, 2 px per pt, 1920 × 1080 pt screen; files in `build/overlay/`, not committed because they show Bo's desktop):
| Measure | Spec | Measured |
|---|---|---|
| Pill size | 235 × 52 pt | panel frame 235 × 52 |
| Gap below menu bar | 10 pt | 10 pt (status item window bottom 1045, pill top 1035) |
| Centred on status item | exact | pill centre x 1330.5, item centre 1331 |
| Ring diameter | 35 pt | 34.5 pt (pixel box, antialiasing) |
| Ring right edge from pill edge | 8 pt | 8.5 pt |
| Ring vertical centre | pill centre | pill centre (71 pt both) |
| Icon, text sizes, icon left edge | per UI.yaml | from the code, not measured in pixels |

Glass variant (DD-20): contact sheet `build/overlay/glass-sheet.png` (not committed; shows Bo's desktop). I had no image of the system pill, so the pick follows the text description only: **15** (clear, background sharp behind it, bright rim; its rim is doubled). Others: 0, 2, 5, 7, 8, 10, 16 look like public regular glass; 1, 3, 4, 9, 12 the same, dark; 13 and 14 fully clear without a rim; 11 a distorted lens; 17–19 a square clip artefact. The private call is written from scratch; the liquid-glass repository has no license, so nothing was copied.

# Spec proposals

## Say which pill is the reference for the glass
- Where: `Telekin - UI.yaml`, `connection_overlay.material`, DD-20.
- Proposal: name the one visible property that decides the variant (for example "text on the pill stays readable over a dark window in light mode"), or record the chosen variant number once Bo confirms it.
- Reason: with text only, 15 and 13 both fit "clear"; the choice cannot be checked without the system pill next to it.

# Questions

## Which glass variant?
From: UI.yaml `connection_overlay.material`, DD-20. Variant 15 fits "clear, sharp background, bright rim", but in light mode over a dark window (tested over the dark Claude window) the dark text is hard to read.
- [ ] A: keep 15 (decide at live acceptance next to the system pill)
- [ ] B: 13 (fully clear, no rim, same readability issue)
- [ ] C: 2 (public-looking regular glass, readable, but frosted)

# Worth checking

- Variant 15 chosen from the description alone (decided: open point of DD-20, which leaves the pick to the builder and Bo's confirmation); change `Glass.systemPillVariant` to switch.
- The 4.5 s wait counts from the first BatteryRead, as the spec says; a low level on connect also waits (test `aConnectWaitsForTheSystemPillButADropShowsAtOnce`).
- While a delayed pill is pending, an older pill that is still showing stays until the new one appears (the older one's close timer is void once replaced).
- `AppDelegate.store` made lazy (ownership fix: the debug probe modes must not read the real settings file, `CLAUDE.md`).
- Snapshot PNGs of the SwiftUI previews still use `.regularMaterial` as stand-in backdrop; only the real panel shows the glass, which is why the real-panel probe exists.
- The Telekin menu bar icon was not visible in my screenshots (crowded menu bar); the status item's frame was valid, so the placement numbers hold.
