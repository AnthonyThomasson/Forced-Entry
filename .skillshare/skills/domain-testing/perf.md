# Performance tests (domain `perf`, `tests/perf/`)

Regression guards for speed and runaway object counts, one folder, one browser section, one selector. They are ordinary
tests that load other domains, so they live apart from them. Read `tests/perf/*_test.gd` for the loads: a
whole-match guard built as Main builds one (5v5, 5v5 with 100 civilians, 10v10, and a 10v10 with the player's view on an NPC), a re-bake landing in a 5v5 match, a grenade fight (P1) and burst (P2) (`docs/grenades.md`,
"Performance"), an NPC crowd, automatic fire, hit overload, a crowd's deaths, a furniture pile, and one-shot work (nav
re-bake, world-gen of houses and of a district, the sound library's cold render). The re-bake and world-gen guards run on a district; the re-bake
guard times a whole planning and ring bake (150 ms), `rebake_now`'s main-thread part (60 ms) and a `steering_only` one (10 ms).

- **Run:** `tools/run_tests.sh --domain=perf --quiet --summary` (add `--verbose` for the `PERF` lines). The pre-commit hook
  leaves the domain out (`--skip-domain=perf`): its frame-time budgets fail on a busy machine, so run it on its own before
  a push that touches a per-frame path. The default run holds it back from the shards and runs it alone last;
  `--changed` adds it when a scene they exercise changes (`affected()` in `tools/run_tests.sh`) or `tests/_perf/` changes.
- **A run that was not `--quiet` says so.** The gate waits only for a *busy* other Godot: an engine process (editor, test run,
  game) over `busy_cpu` percent of a core across `busy_sample_s` (`tools/perf_quiet.conf`); `godot-mcp` servers and idle
  editors do not hold it. If you run ungated (`uptime` under 6, none of your Godot busy), quote the
  `(load <x>, <n> busy Godot)` tails and never call it a `--quiet` run (`perf-district.md`).
- **Judge only a result not marked `loaded`:** `--quiet` waits for a quiet machine and marks a result `loaded` when it
  gave up (`runner-flags.md`); a `loaded` red or green says nothing about the code. Every `PERF` line ends with
  `(load <x>, <n> busy Godot)`, so a number read from a log carries the state of its machine.

## The standard

A match runs without frame loss, so every frame-based test holds `Perf.SMOOTH_AVG_MS` (16.7, one 60 fps frame),
`SMOOTH_P95_MS` (20) and `SMOOTH_MAX_MS` (33.4, two frames) through `Perf.within_frames(t, label, stats)`, at the scale of
the largest match (twenty characters), with no looser tail.
Two exceptions, through their own `P95_MS` (`MAX_MS`) passed to `within_frames` as `p95_limit` (`max_limit`); averages stay 16.7.
`grenade_match_stress`: p95 25 and worst frame 37, by the user's decisions on #195 (item 4, rule 13); its worst frame reads 27-31 ms
in single runs but 34.75-36.02 inside the full perf run, at the standard's 33.4. `match_civilians_stress`: p95 21.5, by the user on #297 (`perf-district.md`).
`render_3d_post_cost` is a windowed-only budget guard (headless skips it): the 3D view's frames on a fixed camera
route at 1152x648 and 2560x1440 hold the same standard. It fails if, for any sampled frame, `Engine.get_frames_drawn()`
did not move or `DisplayServer.window_can_draw()` was false at either end of it (a window that shows nothing would read
cheap; the counter alone also moves on draws that only free GPU resources). `window_can_draw()` is false when the window
is minimized, and on macOS also when it is fully covered; on Windows a covered window reads true. The test needs
`--fixed-fps` (`tools/run_tests.sh`): the in-game runner paces to the clock, so there it can fail (when two samples
share one main-loop iteration).
Join/leave guards judge event frames' max only, no avg/p95: `perf-joins.md`.
One-shot work (`Perf.time_ms`) keeps a `const` budget at the
top of its test, about 4x the baseline stated in the comment above it. `Perf.within` prints `PERF <label> <value>
(budget <limit>)`, traces it and fails the check with the value. Counts (nodes, pools) are asserted tightly.

**The standard is never loosened to fit a slower game:** make the game faster, or state in the test why one load is
heavier than a match. A budget moves only by the user's decision on a ticket (#195 for `grenade_match_stress`, #297 for `match_civilians_stress`'s p95).
Update the "before" numbers in a test's comment only when its load changes.

## The helper (`tests/_perf/perf_probe.gd`, `const Perf := preload(...)`)

- **Measured:** wall-clock ms per frame (`Perf.frame_stats` → avg / p95 / max): the main-loop iteration a frame ran in.
  Headless `--fixed-fps` steps one physics frame an iteration, so this is the CPU cost; rendering is not covered. Also
  `Perf.time_ms` and exact counts (`Perf.nodes()`, `Despawner.count()`, blood-pool caps). A Mac also reports main-thread instructions (`perf-instructions.md`).
- **The match guards share one match and warm-up:** `configure_match(s, per_side)` declares it (the downtown district
  `MATCH_SEED` with `MATCH_PLAN` as its centre house, pinned to the largest plan so a catalogue change never shrinks it; `s.declared_match`;
  scripted Von; callouts, vision and pursuit on; `worldgen.doors` off until #178 and #159 make the entry door-aware, the way the older AI
  tests on a generated house are), `warm_until_contact(t, label, characters)` runs `MATCH_WARMUP_S` then
  `await_contact` (at most `MATCH_CONTACT_WITHIN`, 30 s: the invaders start in the street) and `require`s contact (a shot fired and some NPC
  knowing a hostile), and `MATCH_LOGS` is their `allowed_logs` (the re-bake's nav lines).
- **What the player's view costs is held as a difference** (`perf/match_npc_vision_relative`: one 10v10 in one process, blocks of frames
  with the view on and off, interleaved, since two plays of a match differ by far more than the view costs): `perf-vision-cost.md`.
  State since #195: `perf/match_10v10_stress`, `match_10v10_opening` and `match_5v5_stress` pass; `grenade_match_stress` passes at its
  p95 of 25 and worst frame of 37 (budgets moved, above); `match_npc_vision` is red pending #223. None is skipped or tagged. History: ADR 0017; gates the district moved: `perf-district.md`.
  What one NPC costs a frame (measured, #195): `perf-npc-cost.md`. A match's opening (`perf/match_10v10_opening`, from the first
  sighting or shot) and the worst-frames report `--verbose` prints for every frame guard: `perf-opening.md`.
- **A wall-clock budget belongs here and nowhere else:** the lint rule `timing_in_perf` fails a `Time.get_ticks_usec()`
  under `tests/` outside `tests/perf/` and `tests/_perf/`.

## Rendered too

`tools/run_tests.sh --windowed --domain=perf` (or `--id=`) measures the same tests with the render in each frame. The two
grenade guards frame the whole fight with the test camera, locked, as a player's screen would show it, so every body is
drawn; headless (a 64 px viewport) they size the root viewport to the project's window first. 

**Windowed keeps the same budgets:** no looser number; what a window costs is fixed at its
cause, each fix pinned to the old pixels or bytes by a windowed-only test (`tests/vision/vision_mask_3d_windowed_test.gd`). The sound
library's pre-warm renders on a worker thread (`domain-audio`); a sound was the only first use that hitched a fight in the frame logging of #195 (`domain-audio`).

## Comparing revisions, finding what costs

- **Compare two revisions with `tools/perf_ab.sh BASE TIP`, never by one run or a sim length:** it plays both in interleaved rounds on
  scratch worktrees, drops a `loaded` round, refuses ("fights differ from frame N") unless every round played the same fight, and
  prints the medians and the delta against `--bar`. A change that must not change the fight (a speed-up) uses that default; one
  that changes it on purpose (a later decision, a late cone) uses `--different-fights` (10 rounds, 2 at least; each side must replay its own
  fight, BASE and TIP need not; avg held to `--bar`; the report says "different fights"). How it reads: `perf-nondeterminism.md`;
  the fingerprint: `perf-fingerprint.md`.
- **Finding what costs, and gotchas** (attribute by timing, a lambda's ints, `nav.rebake`, cold world-gen, headless sound, per-piece callbacks, a speed-up pinned to the plain algorithm): `perf-gotchas.md`.
