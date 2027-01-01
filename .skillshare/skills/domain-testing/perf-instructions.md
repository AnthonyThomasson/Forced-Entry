# Main-thread instructions per frame (Mac)

Side file of `domain-testing` (`perf.md`). A match guard replays the same fight every time, so the instructions its main thread retires are nearly constant where its milliseconds follow the machine's load. The guards only report them (no budget, no verdict); `tools/perf_ab.sh` compares two revisions by them (`perf-nondeterminism.md`).

## The lines

Every guard that prints avg / p95 / max ms per frame prints after them, under `--verbose`, and traces:

`PERF <label> <avg|p95|max> main-thread instructions/frame <n> M (no budget)`

`Perf.within_frames` does it; a guard that judges its frames itself calls `Perf.report_instructions` (`vehicle_fleet_stress`, `match_civilians_stress`, the join/leave guards).

- **Counted:** the main thread's, between the same two points as the frame's ms (`tests/_perf/frame_points.gd`). Not worker threads, waiting, cache misses or rendering: instructions are not milliseconds.
- **Compare only runs with the same flags.** `--verbose` adds main-thread work (the log, the worst-frames counters), and so does recording the fight's fingerprint (`GAME_TEST_FINGERPRINT_DIR`, and every play a `perf/*_replay` test makes of a guard): compare a guard's own plays.

## No counts, or broken

- **No counts** (`PERF <label> main-thread instructions/frame: no counts (<reason>)`, verdicts as ever): off the Mac; windowed (`--windowed`, `--shots`: the counter is never loaded); a run `tools/run_tests.sh` did not start (the editor's GdUnit panel, the in-game runner); frame times `Perf.frame_stats` did not sample.
- **Broken** (a Mac that should count): the test FAILs `the instruction counter is broken: <why>` and prints no number. The system call errs, reads zero, stands still or fails the load-time check, or the library cannot be built or loaded. The counter's first failure lasts the whole process.

## Where it comes from

`tools/frame_counter/`: a GDExtension over macOS's undocumented `thread_selfcounts`, compiled on the machine into the per-user folder by its `build.sh` (the bootstrap's `counter` step, and `tools/run_tests.sh` before a headless Mac process that holds perf tests; its header). `tests/_perf/instruction_counter.gd` is its one reader (ADR 0001, lint `frame_counter_isolation`).

Tests: `perf/frame_instructions` (what is counted), `InstructionCounterTests` in `tools/test_log_gate.py` (lines, no counts, broken counters), `tools/tests/test_run_tests_frame_counter.py` (which process is handed it).

## Spread over five plays

The target: on each match guard, five plays, some under load, spread (max minus min of the per-frame average) under 0.5%. Measured 2026-12-30 at fd69d8ce, Apple M2 Max (macOS 26.5), Godot 4.4.1-stable; a play is one `tools/run_tests.sh --verbose` run of the six. The roads were then 200 / 300 px (before #343).

| `perf/` guard | Avg, plays 1 to 5 (M instructions/frame) | Spread | 1-min load, plays 1 to 5 |
|---|---|---|---|
| `match_5v5_stress` | 80.274, 80.267, 80.291, 80.247, 80.329 | 0.10% | 11, 21, 6, 4, 16 |
| `match_10v10_stress` | 95.559, 95.510, 95.743, 95.659, 95.598 | 0.24% | 12, 20, 6, 3, 16 |
| `match_10v10_opening` | 123.588, 123.904, 123.675, 123.470, 123.736 | 0.35% | 13, 18, 6, 2, 16 |
| `grenade_match_stress` | 77.323, 77.782, 77.408, 77.298, 77.308 | **0.63%** | 14, 15, 6, 2, 16 |
| `match_civilians_stress` | 139.148, 139.320, 139.158, 139.199, 139.145 | 0.13% | 10, 21, 5, 6, 17 |
| `match_npc_vision` | 140.012, 140.252, 140.031, 140.335, 140.215 | 0.23% | 9, 26, 6, 7, 18 |

The `match_civilians_stress` row is of its fight before checkpoints. With them on (#344) the guard plays another fight: five
`--quiet --verbose` plays on 2026-12-31, after #345, read 163.116, 162.939, 163.003, 163.154, 163.028 (spread 0.13%, loads 5 to 6), on roads of 200 / 300 px. At 340 px (#343),
`--quiet` plays on 2027-01-01 read `match_civilians_stress` 153.09 to 153.30 M (6 plays) and `match_10v10_stress` 95.98 to
96.18 M (3 plays).

`grenade_match_stress` is an accepted exception to the 0.5% target (#354, 2026-12-31): the target stands for the others, and a difference under about 1% on this guard can be noise (21 unseeded plays spread 0.84%). Its effects draw from the unseeded global `randf` (blood, scorch marks, the grenade's spoon, dropped items), which moves single frames by several M; seeding it removes the large swings, but is not shown to bring the average under the target.

The counter's own cost in ms is not measured: no quiet window for `tools/perf_ab.sh --ms`.

## The A/B under load

Measured 2027-01-01 (#355) at ff1cc739, Apple M2 Max (12 cores), Godot 4.4.1-stable: `tools/perf_ab.sh`, default guards and options, one run each. A is `HEAD HEAD`. B is `HEAD` against a throwaway commit with a GDScript loop in every frame `Perf.frame_stats` samples (about 251 instructions an iteration), its iterations set by the running guard. Every round played the same fight.

M instructions a frame, medians of the avg. These rounds record the fingerprint: do not compare them with the table above.

| `perf/` guard | A: BASE, TIP, delta | B: BASE, TIP, delta | Planted in B (iterations; share of BASE) |
|---|---|---|---|
| `match_5v5_stress` | 74.655, 74.647, -0.01% | 74.654, 76.200, +2.07% | 1.534 M (6091; 2.05%) |
| `grenade_match_stress` | 72.707, 72.677, -0.04% | 72.607, 74.172, +2.15% | 1.494 M (5932; 2.06%) |
| `match_10v10_stress` | 98.084, 97.959, -0.13% | 98.059, 99.884, +1.86% | 2.014 M (8002; 2.05%) |
| `match_npc_vision` | 147.974, 147.957, -0.01% | 148.179, 151.141, +2.00% | 3.035 M (12072; 2.05%) |

A passed at the 1% bar (exit 0); B failed on all four (exit 1). No load was added; 2 to 8 other Godot were busy. The 1-minute load on the `PERF` lines, each round's own included: 18.0 to 28.1 in A, 13.6 to 31.4 in B.
