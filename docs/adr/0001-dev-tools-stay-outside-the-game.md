# Dev tools stay outside the game

A dev tool that studies the game (the runtime coverage tool, `tools/coverage/`) lives under `tools/` and is a one-way
dependency: it knows the project's layout, and the project never names it. It works on a throwaway copy of the tree,
kept in the gitignored `artifacts/tmp/` that Godot, the lint and the repo-wide tools never read, where it may rewrite
scripts and register its own autoload, and leaves the real tree byte-identical. The game never
naming it is enforced by a project lint rule (`coverage_isolation`, `tools/lint_rules/`), so deleting the tool breaks
nothing but the docs that describe it.

## The instruction counter

The Mac perf guards count main-thread instructions, which macOS tells only to the process that retires them, so this
tool cannot study the game from outside. It is a native GDExtension (`tools/frame_counter/`, under a `.gdignore`):
compiled on the machine into the per-user folder, never committed as a binary, and loaded at run time, by its path, by one
reader among the perf test helpers (`tests/_perf/`). That reader is the one exception to "the project never names it" (the
rule's `ALLOW` entry); `scenes/`, `addons/`, `project.godot` and every other test stay clean, enforced by the
`frame_counter_isolation` lint rule. No `.gdextension` file lies in the project, so the editor, the import and an export never see it. Deleting the tool
leaves the game whole and the reader with a counter it cannot load, which it reports.

## Consequences

The tool hooks into the game dynamically, from inside the copy: its probe starts a match by emitting the setup window's
`start_requested(config)`, ends it at the MatchHUD's `match_ended`, and reads the running game test suite's current
entry and its test's context (its public `open_entry` / `open_ctx`, ending a test's hits at the context's `finished`),
all duck-typed. Those hooks are not `architecture` interfaces, so a rename in the game can break them unannounced; the
probe checks each one and fails loudly (an error, a failure file, exit code 3) rather than record a run that measured
nothing. A rule is a text scan: it cannot stop a tool
writing into the real tree at run time, so the tool checks the tree's hash after each run and fails if it changed.

## Considered options

- **Command-line arguments read by Main** (e.g. a flag that starts a match and records it): Main would name the tool,
  so the game would depend on it and the lint rule would need an exception, and a flagged start would skip the path a
  real click takes (the wait for the Von server).
- **Driving the game over the dev command server (`gcmd` over TCP):** a port and a socket client for every parallel
  game process, and the match would start through the command server's code instead of the setup window's, so the
  measured start would not be a real one.
