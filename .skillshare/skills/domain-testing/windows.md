# Test on Windows

Run a commit's headless checks on the Test device, a Windows machine. How `herdr-tasks` finds it, sends a commit and numbers its exits: the user skill `test-device`, load it first. This file is what this repo adds.

A job whose worktree is already on the Windows machine runs the same commands in place, with no `device run`.

## When

An **OS-sensitive** change: paths, processes, file locks, the shell, the launcher (`decision_server_launcher.gd`), Von boot or stop, `tools/`, `godot_slot.py`. Also before a `harness` ticket's PR, and when the ticket asks. A change that is only gameplay, art or AI stays on the Mac.

## Order

1. The Mac checks are green.
2. The work is committed: `device run` sends `HEAD` (or `--commit <rev>`), never the dirty tree, and the commit under test is ahead of `origin/main`. It travels as a thin bundle when the device's clone holds the commit the Mac's `origin/main` points at. When the clone lacks that commit, or `origin/main` already holds the one under test (nothing left for a thin bundle), the whole history is sent instead, which for this repo is over Herdr's pipe cap: exit 5, `at most 8 MB piped in`. On a commit ahead of `origin/main`, that message means the device's clone needs a fetch: tell the user, whose job the fetch is.
3. `herdr-tasks device`, then the Windows run(s): one `device run`, or two for a full run with `tools/test_log_gate.py` due ("Smallest suite").

## Exits

| Exit | Then |
|---|---|
| 0 | Passed. |
| 1 | A real result: a test failed or timed out. A log ending in a setup message (`Godot binary not found`, `Python >= … not found`, `no test ran, the Von decision server cannot start`) is no result: tell the user. |
| 5 | The device can't be used: stop and tell the user what it printed. It is not a test failure. |
| 6 | Busy: wait and run again. |

`device run` is the only way the commit reaches the device, whatever the exit.

A failure that looks unrelated to the change may be version drift: run `tools/setup/bootstrap.sh --check` in a `device run` and read its `godot`, `venv` and `weights` lines.

## One call

A Windows process start takes seconds, and each call pays for the send, the worktree and the cleanup, so the load check, the tests and the standard pair share one `device run`. Compute the base sha on the Mac and pass the sha (the device's `origin/main` can be stale):

```bash
SHA=$(git merge-base origin/main HEAD)
herdr-tasks device run -- "tools/load_check.sh --import && tools/run_tests.sh --changed=$SHA --summary --jobs=auto"
```

When `tools/` or a `.gd` changed, the **standard pair** (`tools/tool_tests.sh`, `tools/lint.sh`) joins the line, and `--no-lint` keeps lint to one run:

```bash
herdr-tasks device run -- "tools/load_check.sh --import && tools/tool_tests.sh --changed=$SHA && tools/lint.sh && tools/run_tests.sh --no-lint --changed=$SHA --summary --jobs=auto"
```

- **Smallest suite:** `--changed=$SHA`, or `--domain=<d>` when the change maps to one domain. The full `tools/run_tests.sh --summary --jobs=auto` only when the ticket asks or before a `harness` PR. That suite with the pair takes about 46 min on the device and `tools/test_log_gate.py` about 34, together about 90% of `device run`'s 5400 s cap, so a full run with that script due sends it in a second `device run`: `tools/load_check.sh --import && py tools/test_log_gate.py </dev/null`.
- **Von:** its tests replay their recordings, so no server is needed. Live is for a Von ticket only, with `--require-von` (`--include-von` would only skip the tests on a broken setup). It starts the server itself when none answers on port 8000, and first stops, naming the cause, when the device's Von setup is missing or broken.

## Test scripts

The tool test discovery leaves the `tools/test_*.py` scripts out, so the pair never runs them (`tools/test_coverage.py` is a report, not tests). On either machine a script runs when it changed, or when a file it tests changed. Its trigger line says which files:

- `tools/test_log_gate.py`: `log-gate.md`; it tests `tools/godot_slot.py` too.
- `tools/test_gdunit_wrap.py`: `log-gate.md`.
- `tools/test_gdunit_panel.py`: `gdunit-panel.md`.
- `tools/test_play_tests.py`: `in-game-runner.md`.
- A change to the runner (`tools/run_tests.sh`, `scenes/testing/`): the scripts `.skillshare/skills/ticket/harness.md` names for it.

The Mac runs them first, as `"$PYTHON" tools/test_log_gate.py` with `PYTHON` set as at the top of `godot-run` (an agent's `python3` can be too old). On the device each joins the same `device run` line (`py tools/test_log_gate.py </dev/null`; with the full suite, see "Smallest suite"), and its `Ran N tests`, `FAIL:` / `ERROR:` lines join the verdict.

## Read the verdict

A run may take up to 1.5 hours: run it in the background, its output (or `--json`) into a file. Read the totals line, each FAIL / TIMEOUT line with its `bundle:`, and from the pair each `Ran N tests`, `FAIL:` / `ERROR:` and lint `FAIL`, not the whole log (`godot-run`, log-heavy runs). A change that maps to no game test has no totals line: it ends `No changed file maps to any tests`, a pass. A fresh worktree's first import may print bash's `Segmentation fault`, then `NOTE: Godot crashed on the first import ... importing once more`: no failure unless `FAIL: import failed` follows. Pass `--keep` only when those lines can't diagnose it, and say where the kept worktree is.

The **Windows verdict** you report: the commit sha, the command, the exit code, the totals and the failures; after two runs, each one's.

## What stays on the Mac

Only headless checks go to the device: `tools/gcmd.py`, `tools/editor.sh`, `tools/play_tests.sh`, `show-me` and anything `--windowed` stay on the machine you sit at.
