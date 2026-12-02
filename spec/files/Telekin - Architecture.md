# Telekin - Architecture

`Telekin - Spec.allium` says what Telekin does; this document says how the code
is laid out. What a tool can check is data in `Telekin - Architecture.json`,
which `make check` in the repo reads from the spec snapshot; this document holds
the terms, the reasons and the rules only a review checks.

The code has this structure since 1.2.8, reached by a refactoring in six
stages. Every run keeps it: `make check` holds the rules in the JSON, a review
the others. A rule the code doesn't keep is switched off in the JSON
(`active`); none is at the moment.

# Terms

- **Core**: the target `TelekinCore`. Pure logic: state, reducer, decoding,
  device descriptions.
- **Shell**: the target `Telekin`. Everything that touches macOS.
- **Edge**: the part of the shell that calls a system framework (IOKit HID,
  GameController, CoreBluetooth, CGEvent, NSWorkspace, ServiceManagement).
- **Edge line**: a line of code that calls such a framework, or that sets when
  and where such a call runs (a callback's registration, its context pointer, a
  run loop mode, a timer that carries input).
- **Adapter**: one edge object per framework, e.g. `JoyConHID`, `GamepadInput`,
  `ActionOutput`.
- **Composition root**: the one place that creates the adapters and the store
  and wires them (`AppDelegate`).

The Core follows Model-View-Update: `AppState` is the model, an `Event` the
message, `reduce` the update, an `Output` the command the shell runs. Something
that happens later (a timeout) is an `Output` that asks for it and an `Event`
that reports it, named by what it belongs to; the reducer compares that
identity, never the time.

# Modules

Paths and allowed imports are in the JSON (`modules`).

| Module | Holds |
| --- | --- |
| Core | state, events, outputs, reducer, report decoding, device descriptions, settings file |
| Edge | adapters |
| UI | Settings views, overlay view |
| Shell, the rest | composition root, store, log |

# Rules

| # | Rule | Checked by |
| --- | --- | --- |
| R1 | The Core is free of platform frameworks. | JSON: `imports` of `core` |
| R2 | The Core has no global mutable state. | compiler (Swift 6 mode); JSON: `forbidden` of `core` closes the escape hatches |
| R3 | Only `reduce` changes `AppState`. | compiler: the setters are internal to the Core |
| R4 | Whatever the user or a device causes is an `Event`; whatever the shell must do is an `Output`. Decisions are in the Core: the shell reduces, saves, performs and talks to macOS. | a Core test per flow and per decision; review |
| R5 | Views send events and read state. They call no system API. | JSON: `imports` of `ui` |
| R6 | An adapter that hands itself to a C callback lives as long as the app; per-device data lives inside it as values. Sources and timers that carry input run in the common run loop modes. | review; the smoke list |
| R7 | Outside the Edge and the views, the shell calls no system framework: the composition root wires, the store reduces, saves, performs and publishes. | JSON: `imports` of `shell` |
| R8 | A hidden window does no work: while Settings is closed, no event re-evaluates or lays out its views; on reopening they show the current state at once (AD-7 stays: no view rebuild). A view body runs no system query (such as the running apps or app icons), also not through a closure handed to the view; lists and icons are read when they can change and given to the views as values. Measured on 1.4.1: with Settings closed, every controller input re-rendered the hidden window, ~60 % CPU while a stick moves. | a test that counts the Store's notifications to the views while Settings is hidden; the type (`AppDirectory` has no function-typed property); Telekin's CPU while a stick moves with Settings closed, on the smoke list; review |
| R9 | Live input is not view state: while Settings is open, an event that changes only held inputs, tap candidates, running mappings or stick positions tells the views nothing; a running input recording shows live input and is told. Whether the views hear of a change is decided by a Core function that compares the state with the live-input fields left out; anything else counts as a change, so a new field over-notifies rather than goes missing. While Settings is closed that function is not called at all (R8). Measured on 1.4.2 with a virtual pad (WoW-shaped input): Settings open 16–23 % CPU against about 2 % closed; a prototype of this rule 1.6–1.9 %. | a Store test: Settings open, 200 alternating presses and releases (mapped, unmapped, stick directions) leave the view notifications unchanged, a press during a recording notifies, a recording's start and end notify; Core tests of the comparison, its recording branch included; the load probe on the smoke list |
| R10 | One rule, one place: what a mapping's chain means for it (applies, replaced and by which mappings, duplicate, conflict on move or copy) is computed by one pure Core function per device type and scope, from the chain alone (modifiers + input by equality, Spec 1.5.0 `same_chain`). The reducer (scope: the app in front) and the views (scope: the shown part) read its result; nothing else restates these predicates, and "in scope" (`for_app = nil or for_app = scope`) is one helper. Computed fresh per call, no cache: a stale answer would fire the wrong key. Names follow the spec's Terms (chain, not place). | Core tests of the function on the cases the spec's examples name, the old tests on duplicates, replacement and move/copy conflicts kept green; a grep check or review finds no second copy of the predicates in `Sources/` |
| R11 | Menus are values: what a menu offers (its items' titles and order, which are enabled, the event each one sends) is described by a Core function, as `InputMenu` already is. The view turns each item into a control and adds no title, condition or event of its own. This covers every menu the app shows: the row's context menu (UI `context_menu`), the input menu, the key menu, the effect menu and the modifier keycap menu, their record and remove items included, and the menu bar menu wherever it decides something. Tests check our features, not the platform: that SwiftUI shows a button in a menu and calls its action is relied on, not tested; a snapshot or a live check of a menu would test exactly that. | Core tests of each menu's description: titles, order, enabled state, the event per item; review finds no `Button` in a menu view built outside such a description |

# Checks

`make check` reads `spec/files/Telekin - Architecture.json` and fails with a
non-zero exit, naming file, line and rule, when a rule is broken.

- Every Swift file under `Sources/` belongs to the module with the longest
  matching `path`; a file that belongs to none fails the check, and so does a
  module whose folder is missing.
- `imports`: every `import` in the module's files must name a module in
  `allowed`. The module is the first name after `import`: `IOKit.hid` counts
  as `IOKit`.
- `forbidden`: the `text` must not occur in the module's files.
- `active: false`: the rule isn't checked yet; the check prints it as inactive,
  so it stays visible. `note` says what it waits for.
- A key the checker doesn't know fails the check: a rule is never skipped
  silently.

# Decisions

- **AD-1** A refactoring leaves the rules of the Allium spec unchanged; the
  structure is fixed here and handed over with the snapshot.
  - Why: the spec is the yardstick that tells a refactoring from a change.
  - Rejected: structure in Allium (it has no notation for modules); one rough
    rebuild outside the builder (the shell has no tests); regenerating the app
    from the spec (bit tables and measured workarounds exist only in the code).
- **AD-2** Tests come before moves. The pure part of an adapter moves to the
  Core unchanged and gets tests; only then is it restructured. The tests build
  their reports by hand, as the decoder's tests do.
  - Why: the shell has no tests today, and the platform's own behaviour is
    already proven by daily use.
  - Rejected: tests from recorded reports (recording needs a person with a
    controller, and adds nothing for logic that only moves).
- **AD-3** Folders inside the shell, not more targets.
  - Why: an import allowlist per folder checks the same rule.
  - Rejected: a `TelekinUI` target (every view type would turn `public` for one
    rule a text search checks).
- **AD-4** Input labels and symbols are state per device type, set by an event
  when a device connects.
  - Why: a view can't observe a registry, and the Core stays pure.
  - Rejected: `DeviceLabels.shared`.
- **AD-5** `Input` becomes an enum; the settings file keeps its format (`name`,
  `stick`, `stickID`).
  - Rejected: a version 3 of the file (a migration without a gain for the user).
- **AD-6** One adapter per framework, alive as long as the app.
  - Why: this is what makes the raw context pointer of a C callback safe, and it
    is how the code works today.
  - Rejected: an object per device as callback context (it dies on disconnect
    while a callback may still fire); an `AsyncStream` bridge (press and release
    would cross an asynchronous hop, for no gain).
- **AD-7** Measured workarounds stay as they are. The code's comments carry the
  measurements.
  - lazy rows and the two-step follow scroll; rows that don't see live input;
    the device page reused for every controller; no view rebuild on reopening
    Settings; the slider without `step`; the sidebar lock; the window's style
    set before its view; the activation order on opening.
- **AD-8** Checkable rules are data, read by `make check` from the snapshot; a
  rule's check is switched on (`active`) with the handover that makes the rule
  true.
  - Why: a rule written as a sentence and again as a script is one fact in two
    places.
  - JSON, because Foundation reads it and the repo's tools are Swift scripts
    without dependencies; a `note` field stands in for comments.
  - Rejected: YAML (needs a parser the repo doesn't have).
- **AD-9** Edge lines are moved, not rewritten. A refactoring's report lists
  every edge line it changed, with the reason.
  - Why: unchanged edge lines keep what daily use has proven; the diff shows
    that they are unchanged, which a test by hand can't.

- **AD-10** The row Settings follows (`layers.follow_row`) is an `Output`: the
  reducer says which row and whether "Choose Action" gets the focus, the Store
  publishes it for the list.
  - Why: it is a command that happens once, not something that is true; as
    state it would need a counter to make the same row count again, and every
    view that reads the state would see it change.
  - Rejected: Follow as part of `AppState`.

# Smoke list

By hand with real controllers, only for the points whose edge lines changed;
edge lines that only moved are checked in the diff instead. It checks the
wiring, not macOS.

- A button sends its key; the stick moves the pointer.
- With Telekin's menu bar menu open, the stick still moves the pointer.
- Disconnect and reconnect: no crash, Home LED off, battery overlay.
- A gamepad button fires with a game in front.
- Quit while a mapped key is held: the key is released.
- Settings closed, a stick held moving: Telekin's CPU stays low; Settings
  reopened: it shows the current devices and selection at once.
- Load probe with a virtual Xbox pad (OpenJoystickDriver, `ojd virtual feed`,
  WoW-shaped feed with `holdMilliseconds: 8` on every frame, never Menu or a
  stick button): 60 s with Settings closed and 60 s open; both stay at or
  below about 3 % CPU. With Settings open, the recording sheet still
  follows live input.

# Open

- `KeyRecorderField` starts an event tap from inside a view: edge code in the UI
  folder.
- Previews may build states that internal setters no longer allow (not read).
