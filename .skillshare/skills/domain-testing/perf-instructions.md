# Main-thread instructions per frame (Mac)

Side file of `domain-testing` (`perf.md`). A match guard replays the same fight every time, so the instructions its main
thread retires are nearly constant where its milliseconds follow the machine's load: on a Mac a headless frame-loop guard
passes or fails on them, and `tools/perf_ab.sh` compares two revisions by them (`perf-nondeterminism.md`).

## The two verdicts

- **Counts, the run not quiet** (a headless Mac process of `tools/run_tests.sh`): each ms-per-frame check's instructions
  are judged against its ceiling. The ms are printed `(budget <n>, not judged)` and traced, and cannot fail the guard. A
  `--quiet` run whose gate gave up is this case; its results keep the `loaded` mark.
- **Counts, a quiet run** (`--quiet`, the gate got a quiet machine: the wrapper sets `FE_PERF_QUIET=1` for that process
  alone): both are judged, and either fails the guard. The gate looks only before the process starts, so a run the machine
  fills up during still judges ms (#375, ADR 0024).
- **No counts** (below): the ms are judged in every run.
- **Broken counter** (below): the guard FAILs naming it.

Premises and counts (contact made, the viewed invader alive, node growth, decisions asked) fail in all four.

`Perf.within_frame` is the one place that decides; `within_frames`, the civilians, fleet, crowd deaths and furniture pile
guards and `churn_probe.gd` go through it. Judged so: the six match guards (5v5, 10v10, 10v10 opening, grenade,
civilians, viewed NPC), civilians come-and-go, vehicle fleet, ambush order, NPC crowd, automatic fire, hit overload,
crowd deaths, furniture pile, grenade burst. One-shot, worker-thread and cost-comparison tests (`match_npc_vision_relative`,
`parked_vehicles_cost`, `nav_rebake_lands_in_a_match`) keep `Perf.within`: ms in every run. The windowed
`render_3d_post_cost` and `civilian_join_drawn` go through `within_frame` and stay on ms because a windowed run has no
counts.

## Ceilings

`tests/_perf/instruction_ceilings.gd`, keyed by the `PERF` line's label and metric; a difference carries what it is over
(`vehicle fleet rolling over the idle lot`). A check with no entry FAILs naming it. A ceiling is the ms budget at
calibration times the guard's instructions per ms of that metric in quiet `--verbose` samples (the median of ten),
rounded down to a whole M. The fleet over the idle lot uses the fleet's rolling average rate; join and leave use the
come-and-go window's worst-frame rate (its `max ms/frame <n> (the window, no budget)` and max instructions lines). A
ceiling moves only by recalibration or the user's decision. The figures behind each, when to recalibrate and the
commands: ADR 0024.

A ceiling is as loose as its ms budget: a guard far inside its budget can cost several times more and stay under its
ceiling. Only a quiet run sees waiting, worker threads, cache misses and rendering.

## The lines

Under `--verbose`, and traced:

`PERF <label> <avg|p95|max> ms/frame <n> (budget <b>)`, ending `, not judged)` when it is not

`PERF <label> <avg|p95|max> main-thread instructions/frame <n> M (ceiling <c> M)`

A figure no check judges (the join and leave window, the idle lot, the resting fleet) ends `(no budget)`, and a check with
no entry `(no ceiling)`. `tools/perf_ab.sh` counts the instruction lines of all three endings, and reads the ms lines
judged or not. `tools/perf_ab.sh` compares one label per test, the first with a budgeted ms line. For the fleet guard
that is the rolling figures: it reports no idle lot or resting figure and does not read the `over the idle lot` lines.

- **Counted:** the main thread's, between the same two points as the frame's ms (`tests/_perf/frame_points.gd`). Not worker threads, waiting, cache misses or rendering: instructions are not milliseconds.
- **Compare only runs with the same flags.** `--verbose` adds main-thread work (the log, the worst-frames counters), and so does recording the fight's fingerprint (`GAME_TEST_FINGERPRINT_DIR`, and every play a `perf/*_replay` test makes of a guard): compare a guard's own plays.

## No counts, or broken

- **No counts** (`PERF <label> main-thread instructions/frame: no counts (<reason>)`, the ms judged): off the Mac; windowed (`--windowed`, `--shots`: the counter is never loaded); a run `tools/run_tests.sh` did not start (the editor's GdUnit panel, the in-game runner); frame times `Perf.frame_stats` did not sample.
- **Broken** (a Mac that should count): the test FAILs `the instruction counter is broken: <why>` and prints no number. The system call errs, reads zero, stands still or fails the load-time check, or the library cannot be built or loaded. The counter's first failure lasts the whole process.

## Where it comes from

`tools/frame_counter/`: a GDExtension over macOS's undocumented `thread_selfcounts`, compiled on the machine into the per-user folder by its `build.sh` (the bootstrap's `counter` step, and `tools/run_tests.sh` before a headless Mac process that holds perf tests; its header). `tests/_perf/instruction_counter.gd` is its one reader (ADR 0001, lint `frame_counter_isolation`).

Tests: `perf/frame_instructions` (what is counted), `InstructionCounterTests` in `tools/test_log_gate.py` (verdicts, lines, no counts, broken counters), `tools/tests/test_run_tests_frame_counter.py` (which process is handed it), `QuietVariableTests` in `tools/tests/test_run_tests_quiet.py` (which is told it is quiet).

## Measured

The spread over five plays (target under 0.5%) and the A/B under load: `perf-instructions-measured.md`. The ceilings' samples,
the ten loaded plays and the planted loop: ADR 0024.
