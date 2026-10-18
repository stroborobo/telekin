# Builder rules (from Autoforge)

A copy of `rules/autoforge.md` in `~/src/stroborobo/autoforge`; copied, not
imported, so an unattended run loads it without approval. Change it there and
copy it again; this project's own rules go into its `CLAUDE.md`.

The thinking happens in Bo's Obsidian vault "Braindump" in iCloud
(`~/Library/Mobile Documents/iCloud~md~obsidian/Documents/Braindump`); code
and builds live here, because builds don't belong in iCloud.

## Project

- `README.md`: goal, status, findings. Link the vault note it came from, if
  there is one.
- `flake.nix` and `.envrc` if it needs tools of its own.
- `Makefile` as the single place for its commands. Use real file targets and
  dependencies where they fit, not only phony command lists.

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

- A project built from a vault spec has `spec/`: a snapshot copied by the
  vault's `autoforge_handover.py`. `spec/SOURCE.md` names the vault commit
  and paths. Never edit `spec/`; a new spec version arrives as a new snapshot
  commit.
- The `build` plugin (`/plan`, `/build`, from `~/src/stroborobo/agent-skills`)
  builds from it. Don't run a spec-writing step here: specs are written in
  the vault.
- `spec/` always contains `Decision rules.md` and `Spec defaults.md`; they
  apply wherever the spec is silent. `Decision rules.md` holds the binding
  levels (fixed, decided, open), the order for when rules and results
  conflict, and when to ask; `Spec defaults.md` says where decisions and
  spec updates go, and holds defaults such as strict input.
- Never decide an unclear or contradictory point of the spec in code, unless
  the order in `Decision rules.md` settles it; then decide and report it in
  the `kind: result` file. Otherwise ask back through the vault: write a file
  into the vault's `000 Inbox/`, named
  `YYYY-MM-DD HHmm Autoforge <slug> <short topic>.md` (time from `date`),
  with this frontmatter and one point per paragraph:

  ```
  ---
  type: capture
  created: <ISO timestamp from date>
  via: autoforge
  from: <slug>
  spec-commit: <hash from spec/SOURCE.md>
  kind: question | result | lesson
  ---
  ```

  Don't commit in the vault; its Inbox session processes and commits it. If
  a Claude session named "Inbox" is listed, send it one line with the file
  path.
- When a project is done, write one `kind: result` file the same way: what
  works, what's open, where it lives.
- The project README records the spec commit it was built from.
- Specs in `spec/` are written in German or English and may contain vault
  wikilinks (`[[...]]`). Treat those as hints; the spec is meant to be
  self-contained.

## Commits

- Commit meaningful intermediate steps, not just the finished result. In
  particular, commit a first draft before Bo tests it, so that changes from
  that feedback stay separate.
