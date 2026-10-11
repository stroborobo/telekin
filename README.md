# Telekin

A macOS menu bar app that turns input from Joy-Cons into actions on the Mac: key combinations, mouse clicks, mouse movement, scrolling and Mission Control.
First use: F12 for dictation in Claude Code from a button, so work doesn't need keyboard or mouse.
Bo sets up every mapping himself in Settings.

Built from the spec in `spec/` (vault note `200 Activities/Developer/Telekin/telekin.allium`, vault commit `0a34c58`).
Plan and tasks: `tasks/plan.md`, `tasks/todo.md`.

## Status

In progress: walking skeleton (menu bar with Settings, About, Quit).

## Commands

```sh
make test      # unit tests (Swift Testing)
make app       # build and sign build/Telekin.app
make run       # run the built app, log to build/app.log
make install   # copy into /Applications and start it
make stop      # quit the running app
```

Signing needs Bo's Apple Development certificate (Personal Team in Xcode) and Apple's WWDR G3 intermediate in the keychain, see `experiments/joycon-f12`.

## Entscheidungen

- Swift package with a pure core (`TelekinCore`: the spec's rules and the Joy-Con decoding) and a thin app shell (`Telekin`: IOKit, CGEvent, AppKit, SwiftUI); tests only on the core.
- Explicit `main()` in `main.swift` with a hand-built `NSApplication`, no `@main` and no SwiftUI `App`; SwiftUI only inside the Settings window.
