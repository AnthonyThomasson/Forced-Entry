# Main-thread instructions per frame (Mac)

Side file of `domain-testing` (`perf.md`). A match guard replays the same fight every time, so the instructions its main thread retires are nearly constant where its milliseconds follow the machine's load. Reported only: no budget, no verdict.

## The lines

Every guard that prints avg / p95 / max ms per frame prints after them, under `--verbose`, and traces:

`PERF <label> <avg|p95|max> main-thread instructions/frame <n> M (no budget)`

`Perf.within_frames` does it; a guard that judges the three itself calls `Perf.report_instructions` (`vehicle_fleet_stress`). `tools/perf_ab.sh` reads the ms lines alone.

- **Counted:** the main thread's, between the same two points as the frame's ms (`tests/_perf/frame_points.gd`). Not worker threads, waiting, cache misses or rendering: instructions are not milliseconds.
- **Compare only runs with the same flags.** `--verbose` adds main-thread work (the log, the worst-frames counters), and so does recording the fight's fingerprint (`GAME_TEST_FINGERPRINT_DIR`, and every play a `perf/*_replay` test makes of a guard): compare a guard's own plays.

## No counts, or broken

- **No counts** (`PERF <label> main-thread instructions/frame: no counts (<reason>)`, verdicts as ever): off the Mac; windowed (`--windowed`, `--shots`: the counter is never loaded); a run `tools/run_tests.sh` did not start (the editor's GdUnit panel, the in-game runner); frame times `Perf.frame_stats` did not sample (`render_3d_post_cost`).
- **Broken** (a Mac that should count): the test FAILs `the instruction counter is broken: <why>` and prints no number. The system call errs, reads zero, stands still or fails the load-time check, or the library cannot be built or loaded. The counter's first failure lasts the whole process.

## Where it comes from

`tools/frame_counter/`: a GDExtension over macOS's undocumented `thread_selfcounts`, compiled on the machine into the per-user folder by its `build.sh` (the bootstrap's `counter` step, and `tools/run_tests.sh` before a headless Mac process that holds perf tests; its header). `tests/_perf/instruction_counter.gd` is its one reader (ADR 0001, lint `frame_counter_isolation`).

Tests: `perf/frame_instructions` (what is counted), `InstructionCounterTests` in `tools/test_log_gate.py` (lines, no counts, broken counters), `tools/tests/test_run_tests_frame_counter.py` (which process is handed it).

## Spread over five plays

The target: on each match guard, five plays, some under load, spread (max minus min of the per-frame average) under 0.5%. Not measured yet; the table goes here.
