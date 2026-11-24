---
type: report
description: "make probe-ui now runs the pointer probe as a small bundled app with a real run loop, so it can become active; written, not run."
created: 2026-11-24T21:13:21+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 85028d45420f88f7f760f2890dcfac8419b73449
agent: claude/claude-sonnet-5-5
---

# Result

`make probe-ui` was rebuilt as a bundled app and NOT run (Bo works at the Mac). `make test` (7 tests) and `make check` green. Follow-up to `reports/2026-11-24 2110 telekin build - pointer harness checks its setup.md`, after the run that showed `app not active, window not key` inside `swift test`.

How it works:
- The harness moved from the test target into the app: `Sources/Telekin/UI/PointerProbe.swift` (DEBUG only), started by `--pointer-probe` through the existing `DebugProbes.start` (one added line in `Snapshots.swift`). The app returns from launch before its normal start, as for `--snapshot`, and does nothing else.
- `make probe-ui`: `swift build --product Telekin`, copies `.build/debug/Telekin` into `build/TelekinProbe.app` with the source `Info.plist` (bundle ID `de.kbct.autoforge.telekin.probe`, `LSUIElement` off), ad-hoc signed (`codesign --sign -`: no Apple Development certificate, so no Accessibility entry shared with the real app), then `open -W -n` with a throwaway `CFFIXED_USER_HOME` (`build/probe-home`) and the output in `build/probe-ui.log`; it prints the log and exits non-zero unless it contains `RESULT PASS`. `make clean` removes all of it (all under `build/`).
- Kept as before: counters (`AppKitCounts`, moved with it, the hover test in `HoverProbeTests.swift` still uses them), the three drivers plus idle control, the setup check (`SETUP INVALID` apart from `NO EFFECT`), the `PROBE pointer:` output lines. New last line: `PROBE pointer: RESULT PASS` or `RESULT FAIL` (the bundle's exit code does not travel through `open`).
- Run: `make probe-ui` (takes focus; CLAUDE.md "UI performance" updated).

Duplicated: nothing beyond the one `Info.plist` copy with two `plutil` edits. The old `Tests/TelekinTests/PointerHarnessTests.swift` is deleted (its code lives in `PointerProbe.swift`), so `make test` no longer has a skipped suite.

# Spec proposals

None.

# Questions

None.

# Worth checking

Not verified without running it:
- That a bundle started by `open` becomes active and key (expected: yes, it is a normal regular app; `LSUIElement` off and `.regular` policy both set).
- That the ad-hoc signed debug binary launches (hardened runtime is not requested; Gatekeeper should allow a locally built, unquarantined app).
- Whether the probe starts its sweep after the launch has finished: it is deferred with `DispatchQueue.main.async` from `applicationDidFinishLaunching`, then runs nested run loops of 40 ms per move on the main thread.
- That `CFFIXED_USER_HOME` keeps everything away from the real settings: the probe also uses a previewing Store and never constructs the normal one (as for `--snapshot`, README 1.2.10).
- The release build is untouched (the probe is DEBUG only); not rebuilt here.
