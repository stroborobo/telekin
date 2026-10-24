# Builder rules (from Autoforge)

A copy of `rules/autoforge.md` in `~/src/stroborobo/autoforge`, kept current
by `autoforge update`; copied, not imported, so an unattended run loads it
without approval. Don't edit it here: change the template there, with a
changelog entry, and run `autoforge update`. This project's own rules go into
its `CLAUDE.md`.

The thinking happens in Bo's Obsidian vault "Braindump" in iCloud
(`~/Library/Mobile Documents/iCloud~md~obsidian/Documents/Braindump`); code
and builds live here, because builds don't belong in iCloud.

## Project

- `README.md`: goal, status, findings. Link the vault note it came from, if
  there is one.
- `flake.nix` and `.envrc` if it needs tools of its own.
- `Makefile` as the single entry point for the project's commands; Nix and
  other tools sit behind its targets. Use real file targets and dependencies
  where they fit, not only phony command lists.
- A project that can be put to use by a command gets `make install` for it.
  One that can't (a userscript that can only be pasted) gets no `install`
  target; its README says how instead.

## Tools

- CLI tools need the direnv shell: if a tool is not on PATH, run it as
  `direnv exec <dir> <command> [args...]`.
- Nix only sees files tracked by git: `git add` a new `flake.nix` before
  using it.

## Code

- Every program has an explicit entry point: a plain `main()` function,
  called once at the end of the file. No other top-level statements, and no
  implicit entry points such as Swift's `@main`. In Swift, a program built
  from several files keeps that call in `main.swift`.

## Specs from the vault

- A project built from a vault spec has `spec/`: a snapshot copied from the
  vault by `autoforge handover`. `spec/SOURCE.md` names the vault commit and paths. Never edit `spec/`; a
  new spec version arrives as a new snapshot commit.
- The `build` plugin (`/estimate`, `/plan`, `/build`, from
  `~/src/stroborobo/agent-skills`) works from it. Don't run a spec-writing step here: specs are written in
  the vault.
- `spec/` always contains `Decision rules.md` and `Spec defaults.md`; they
  apply wherever the spec is silent. `Decision rules.md` holds the binding
  levels (fixed, decided, open), the order for when rules and results
  conflict, and when to ask; `Spec defaults.md` says where decisions and
  spec updates go, and holds defaults such as strict input.
- The project README records the spec commit it was built from.
- Specs in `spec/` are written in German or English and may contain vault
  wikilinks (`[[...]]`). Treat those as hints; the spec is meant to be
  self-contained.

## Runs

A run is the work on one spec snapshot with one task, named in the prompt
that starts it:

- **estimate** (`/estimate`): try the core tools for about ten minutes and
  report what is unclear, infeasible, or would make the build much simpler.
  It runs while the spec is still being reviewed, like a request for
  comments.
- **implement** (`/plan`, then `/build auto`): plan and build the snapshot.

Rules for every run:

- Before anything becomes a question: decide what `spec/Decision rules.md`
  settles, and look up missing facts yourself (docs, source code, a quick
  probe). Ask only what needs knowledge from the vault or Bo's intent.
  Never decide an unclear or contradictory point in code when the Decision
  rules don't settle it; it goes under *Questions*.
- Nothing you try is thrown away: probes, spikes and experiments live under
  `probe/` in this repo, each with a line in `probe/README.md` saying what
  it showed, and are committed. Code from `probe/` reaches the real code
  only test-first.
- Every run ends with exactly one report, committed in `reports/`. The run's
  last message starts with the report's absolute path; if the prompt names
  a calling session, also send it that path with SendMessage. Don't write
  into the vault: the session that started the run copies the report there.
- Done is final: the run's done message (the last message and, with a
  calling session, the SendMessage) closes the run; after it, the run's
  report is never changed, because the vault may already hold its copy.
- Work that follows in the same session (Bo tests and asks for a fix) is a
  follow-up run: its own report with its own timestamp in the file name
  and `created`, `operation` for what it did, a *Result* that names the
  earlier report's file, its own commit, and its own done message to the
  same calling session.

## Report

File: `reports/YYYY-MM-DD HHmm <slug> build - <what happened>.md`, time
from `date`, for example `2026-10-24 1700 mudpic build - tagging built`.
`<slug>` is the repo's directory name, the same value as `project:`
(`telekin`, `mudpic`). `build` is the fixed word after it, so a name reads
`<slug> build - …`, never `build build`. The part after ` - ` is required:
a few English words on the outcome, not the operation alone
("implement" or "estimate" says nothing), with no `/`, `:` or `#`. A
follow-up run names its own outcome. Nothing personal in the report: the
repo may become public one day. Write "None." under an empty section.

```
---
type: report
description: <one sentence: the release note, what a user notices; for estimate: what was tried>
created: <ISO datetime with offset from date, unquoted, e.g. 2026-10-21T14:05:00+02:00>
via: autoforge
project: <slug>
operation: <estimate | implement>
spec-commit: <hash from spec/SOURCE.md; both, oldest first, if a new snapshot arrived during the run>
agent: claude/<model id of the session, e.g. claude-opus-5-5>
---

# Result

<first line: the release note, what a user notices; for estimate: what was tried>

What works, what is open, where it lives (paths, commands, `probe/` items).

# Spec proposals

## <short title>
- Where: <spec file and section or rule>
- Proposal: <the change>
- Reason: <why>

# Questions

## <short question>
From: <spec file and section>. One or two lines of context.
- [ ] A: <option>
- [ ] B: <option>

# Worth checking

- <each decision you made yourself per the Decision rules, and why>
```

- Quote `description` in double quotes when it contains `: ` or ` #` or
  starts with a special character, so the YAML stays valid.
- `operation` is `estimate` or `implement`, nothing else.

## Commits

- Commit meaningful intermediate steps, not just the finished result. In
  particular, commit a first draft before Bo tests it, so that changes from
  that feedback stay separate.
