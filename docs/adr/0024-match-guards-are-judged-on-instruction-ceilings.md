# The frame guards are judged on instruction ceilings, on a Mac

**Context.** The headless frame-loop perf guards judged wall-clock ms per frame, so a loaded machine turned them red. A
guard replays the same fight every run, so the instructions its main thread retires are nearly constant where its ms follow
the load (`domain-testing` (`perf-instructions-measured.md`)).

**Decision** (#356). On a Mac, each of the 15 headless frame-loop guards passes or fails on main-thread instructions per
frame against its own ceilings (`tests/_perf/instruction_ceilings.gd`). Its ms are judged too only in a `--quiet` run whose
gate got a quiet machine; where nothing counts instructions (Windows, a window, the editor's panel) the ms are judged in
every run, as before. The ms budgets do not change.

**The rule.** A ceiling is today's ms budget times the guard's instructions per ms of that metric (avg, p95, max). It is
worked out per sample over ten quiet samples of the guard; the ceiling is the median of the ten (the mean of the middle
two), rounded down to a whole M. The fleet's two figures over the idle lot use the fleet's rolling average rate; the
join and leave checks use the come-and-go window's worst-frame rate. A ceiling moves only by recalibration or the user's
decision.

**Calibration.** 2027-01-01, commit 5ec450d1 (on main's 8740af31, #374), Apple M2 Max (12 cores), macOS 26.5,
Godot 4.4.1-stable.

Samples were kept **per guard**, not per whole play: a guard's part of a play counted when the guard's process was not
marked `loaded` and every one of its own `PERF` lines read a load under 6 and `0 busy Godot`. It also counted only if no
premise failed; a FAIL on ms or on a ceiling alone still counts. None was dropped for a failed premise alone this time.
Other work ran on the Mac, so after each play only the guards that still lacked ten were played again. Of 14 plays, each
guard got its ten samples and **52 guard-samples were discarded**, all from the first four: 15 marked `loaded` (a gate
that timed out), which also saw busy Godot and a load of 6 or over; 17 with busy Godot and a load of 6 or over; 12 with
busy Godot alone; 8 with a load of 6 or over alone. The kept samples' lines read loads of 2.1 to 5.4. Six earlier whole
plays at adc483fb were thrown away when #374 landed. The last play ran only 7 of the 15 guards in its process: of their
23 figures, 19 were inside the range of the other nine samples and 4 were outside it by 0.08 % at most.

No ms figure in a kept sample was over its budget. One discarded sample (1 to 5 busy Godot) read 33.95 ms against 33.40 on
the viewed NPC guard's worst frame; its ten quiet samples read 21.86 to 24.45.

| `PERF` label | metric | ms budget | median ms | count, M: median (lowest to highest) | M per ms: median (range) | ceiling, M |
|---|---|---|---|---|---|---|
| 5v5 match | avg | 16.7 | 7.42 | 73.7 (73.6 to 73.8) | 9.93 (9.82 to 10.37) | 165 |
| 5v5 match | p95 | 20 | 10.91 | 114.7 (113.6 to 115.8) | 10.56 (10.25 to 10.98) | 211 |
| 5v5 match | max | 33.4 | 19.32 | 244.4 (244.1 to 244.8) | 12.65 (11.93 to 13.00) | 422 |
| 10v10 match | avg | 16.7 | 9.98 | 96.0 (95.9 to 96.2) | 9.62 (9.41 to 10.08) | 160 |
| 10v10 match | p95 | 20 | 14.98 | 160.8 (157.6 to 162.2) | 10.82 (10.09 to 11.34) | 216 |
| 10v10 match | max | 33.4 | 19.03 | 215.8 (210.1 to 220.7) | 11.43 (10.27 to 11.78) | 381 |
| 10v10 opening | avg | 16.7 | 13.14 | 124.0 (123.9 to 124.2) | 9.43 (9.35 to 9.81) | 157 |
| 10v10 opening | p95 | 20 | 17.70 | 158.5 (158.3 to 158.7) | 8.95 (8.79 to 9.44) | 178 |
| 10v10 opening | max | 33.4 | 22.64 | 277.5 (277.1 to 277.7) | 12.26 (11.52 to 13.34) | 409 |
| grenades in a 5v5 match | avg | 16.7 | 7.29 | 71.2 (71.1 to 71.2) | 9.76 (9.67 to 10.14) | 162 |
| grenades in a 5v5 match | p95 | 25 | 12.70 | 124.8 (123.1 to 125.7) | 9.85 (9.55 to 10.20) | 246 |
| grenades in a 5v5 match | max | 37 | 22.87 | 211.7 (210.7 to 213.8) | 9.31 (8.58 to 9.87) | 344 |
| civilian match | avg | 18 | 14.87 | 153.1 (153.0 to 153.3) | 10.30 (10.13 to 10.53) | 185 |
| civilian match | p95 | 23.5 | 20.57 | 203.6 (203.1 to 203.8) | 9.89 (9.77 to 9.94) | 232 |
| civilian match | max | 33.4 | 24.76 | 246.5 (240.4 to 251.4) | 9.84 (8.75 to 10.84) | 328 |
| 10v10 match, viewed NPC | avg | 16.7 | 13.27 | 146.4 (146.2 to 146.6) | 11.03 (10.91 to 11.18) | 184 |
| 10v10 match, viewed NPC | p95 | 23 | 18.82 | 213.3 (210.7 to 215.1) | 11.30 (10.97 to 11.59) | 259 |
| 10v10 match, viewed NPC | max | 33.4 | 23.09 | 255.1 (253.3 to 271.6) | 11.27 (10.40 to 11.83) | 376 |
| come and go join | max | 33.4 | 26.36 | 261.5 (260.7 to 262.4) | 11.29 (10.32 to 12.30) | 376 |
| come and go leave | max | 33.4 | 20.44 | 210.0 (209.7 to 210.9) | 11.29 (10.32 to 12.30) | 376 |
| vehicle fleet rolling | avg | 16.7 | 5.39 | 60.3 (60.3 to 60.4) | 11.18 (11.07 to 11.51) | 186 |
| vehicle fleet rolling | p95 | 20 | 6.75 | 72.1 (72.0 to 72.2) | 10.70 (10.29 to 11.37) | 213 |
| vehicle fleet rolling | max | 33.4 | 7.26 | 72.5 (72.4 to 72.8) | 9.98 (9.63 to 10.17) | 333 |
| vehicle fleet rolling over the idle lot | avg | 4 | 1.98 | 25.8 (25.8 to 25.9) | 11.18 (11.07 to 11.51) | 44 |
| vehicle fleet resting over the idle lot | avg | 4 | 2.55 | 31.1 (31.0 to 31.2) | 11.18 (11.07 to 11.51) | 44 |
| ambush order | avg | 16.7 | 2.15 | 21.0 (21.0 to 21.0) | 9.75 (9.58 to 9.98) | 162 |
| ambush order | p95 | 20 | 3.12 | 30.4 (30.2 to 30.5) | 9.73 (8.77 to 10.41) | 194 |
| ambush order | max | 33.4 | 27.98 | 416.8 (416.5 to 418.1) | 14.91 (14.60 to 15.13) | 498 |
| npc crowd | avg | 16.7 | 5.60 | 60.8 (60.8 to 60.8) | 10.85 (10.76 to 11.01) | 181 |
| npc crowd | p95 | 20 | 10.04 | 123.5 (123.2 to 123.6) | 12.30 (11.99 to 12.73) | 246 |
| npc crowd | max | 33.4 | 12.96 | 157.4 (157.1 to 158.9) | 12.14 (11.13 to 13.00) | 405 |
| gunfire | avg | 16.7 | 5.35 | 58.5 (58.5 to 58.5) | 10.93 (10.75 to 11.45) | 182 |
| gunfire | p95 | 20 | 7.46 | 79.3 (79.2 to 79.4) | 10.62 (10.50 to 11.26) | 212 |
| gunfire | max | 33.4 | 8.96 | 91.8 (91.6 to 92.0) | 10.25 (7.48 to 11.37) | 342 |
| hit overload | avg | 16.7 | 5.48 | 59.0 (58.9 to 59.1) | 10.78 (10.33 to 11.55) | 179 |
| hit overload | p95 | 20 | 6.85 | 63.4 (63.1 to 63.8) | 9.27 (9.13 to 10.59) | 185 |
| hit overload | max | 33.4 | 7.25 | 65.0 (64.4 to 65.8) | 8.98 (8.65 to 10.12) | 299 |
| idle crowd | avg | 16.7 | 1.69 | 16.7 (16.7 to 16.8) | 9.92 (9.75 to 10.08) | 165 |
| crowd fall | avg | 16.7 | 3.00 | 46.0 (46.0 to 46.0) | 15.32 (15.13 to 15.43) | 255 |
| crowd fall | p95 | 20 | 4.42 | 69.0 (69.0 to 69.1) | 15.63 (15.26 to 15.90) | 312 |
| crowd fall | max | 33.4 | 11.01 | 212.8 (212.7 to 213.0) | 19.33 (18.88 to 19.59) | 645 |
| furniture pile moving | avg | 16.7 | 0.90 | 8.1 (8.1 to 8.1) | 9.02 (8.63 to 9.23) | 150 |
| furniture pile moving | p95 | 20 | 3.76 | 46.6 (46.4 to 46.7) | 12.35 (10.81 to 13.04) | 247 |
| furniture pile moving | max | 33.4 | 5.25 | 58.3 (58.0 to 59.2) | 11.24 (10.44 to 12.10) | 375 |
| furniture pile resting | avg | 16.7 | 0.37 | 1.0 (0.9 to 1.0) | 2.57 (2.48 to 2.62) | 42 |
| frag and stun burst | avg | 16.7 | 2.65 | 31.1 (31.1 to 31.2) | 11.78 (11.32 to 11.89) | 196 |
| frag and stun burst | p95 | 20 | 3.92 | 41.4 (41.4 to 41.5) | 10.58 (9.86 to 11.83) | 211 |
| frag and stun burst | max | 33.4 | 8.57 | 87.4 (86.8 to 89.6) | 10.19 (9.36 to 10.50) | 340 |

The two `over the idle lot` rows are differences (the frame over the idle lot), held at the fleet's rolling average rate;
their median ms and counts are the differences'. The join and leave rows are held at the come-and-go window's worst-frame
rate; their ms and counts are the worst join and leave frame's.

**Consequences.**

- A ceiling is as loose as its ms budget. The nearest ceiling to a guard's highest count is 12 % over it (10v10 opening
  p95); 26 of the 48 are over twice it, and the resting furniture pile's 42 M is 43 times its count. The 5v5 match's
  average ceiling is 165 M against 73.8 M.
- Only a quiet run sees what the count leaves out: time waiting, work on other threads (work moved to a worker lowers the
  count), cache misses and rendering. Instructions are not milliseconds.
- The counts of one guard's ten samples spread by at most 2.4 % on an average, and by up to 7.1 % on a worst frame (the
  viewed NPC's).
- Under load a few counts move more than that. In the loaded plays below the furniture pile's average read 8.11 to 8.78 M
  while it moved (8.11 to 8.13 quiet) and 0.71 to 0.93 M at rest (0.95 to 0.97 quiet), both far under their ceilings.
- The ceilings come from `--verbose` runs, whose log and counters are main-thread work too; how much a run without it
  retires less was not measured.
- **Known limit (#375): the gate looks only before the process starts.** A `--quiet` run that passes it and then shares the
  machine still judges ms. Measured on 2027-01-01 with the final table (`--domain=perf --quiet`, load 3.7 as it started,
  16 as it ended): 47 passed and 5 failed, on ms only. The civilian match failed with avg 18.66 ms against 18.00, p95
  25.63 against 23.50 and max 34.35 against 33.40, its instructions under the ceilings (153.0 of 185 M, 203.6 of 232,
  239.0 of 328); the viewed NPC guard with avg 17.20 against 16.70 and p95 25.30 against 23.00, likewise (146.3 of 184 M,
  212.4 of 259, max 258.1 of 376). The other three are ms-only tests.
- Windows, and every run without counts, judges ms as before. **Windows was not run** (the user's decision): that path is
  covered only by the Mac's no-counts tests.

**Recalibrate** when Godot's version or the hardware changes, when the user moves an ms budget, and, for the vehicle fleet,
when a physics change moves its instruction counts. A slower game is no reason: do not loosen a ceiling to fit it.

At one clean commit, play the command below until every guard has ten samples by the rule under **Calibration**,
dropping from `--id` the guards that have theirs. A sample counts only if no premise failed; a FAIL on ms or on a ceiling
alone still counts (none was dropped for a failed premise alone in the calibration above):

```
tools/run_tests.sh --quiet=30 --verbose --no-lint --id=perf/match_5v5_stress,perf/match_10v10_stress,perf/match_10v10_opening,perf/grenade_match_stress,perf/match_civilians_stress,perf/match_npc_vision,perf/vehicle_fleet_stress,perf/ambush_order_stress,perf/npc_crowd_stress,perf/automatic_fire_stress,perf/hit_overload_stress,perf/crowd_deaths_stress,perf/furniture_pile_stress,perf/grenade_burst_stress,perf/match_civilians_come_and_go
```

Then, per checked figure and per sample, `budget × M / ms`, from the two `PERF` lines of that label and metric (`<label>
<metric> ms/frame <ms> (budget <b>)` and `<label> <metric> main-thread instructions/frame <M> M`). The come-and-go
window's rate is its `come and go max ms/frame <ms> (the window, no budget)` line against its max instructions line.
Ceiling = floor(median of the ten, the mean of the middle two).

## Loaded plays

Ten plays of the 15 guards with the final table, at da8bd6ca, not quiet (`--verbose`, no `--quiet`), beside the other
work on the Mac plus busy shell loops of the calibration's own, as many as held the load near 16 or more (0, 5, 0, 0, 0,
1, 0, 0, 3, 0 a play). The `PERF` lines read loads of 10.7 to 35.5. **Every guard gave the same verdict all ten times:
PASS.** On ms, every play would have failed: 4 to 8 guards a play were over a budget, 52 of the 150 guard-plays (ambush
order, 10v10 opening and the civilian match in all ten, the viewed NPC guard in nine).

| `PERF` label | metric | count under load, M | ceiling, M | highest ms (budget) | plays over budget |
|---|---|---|---|---|---|
| 5v5 match | avg | 73.7 to 73.8 | 165 | 12.04 (16.7) | 0 |
| 5v5 match | p95 | 112.9 to 116.8 | 211 | 16.96 (20) | 0 |
| 5v5 match | max | 244.1 to 244.7 | 422 | 200.88 (33.4) | 4 |
| 10v10 match | avg | 96.1 to 96.3 | 160 | 14.28 (16.7) | 0 |
| 10v10 match | p95 | 154.4 to 162.9 | 216 | 23.09 (20) | 4 |
| 10v10 match | max | 205.4 to 224.2 | 381 | 45.32 (33.4) | 2 |
| 10v10 opening | avg | 124.1 to 124.4 | 157 | 19.99 (16.7) | 8 |
| 10v10 opening | p95 | 158.3 to 159.2 | 178 | 28.34 (20) | 10 |
| 10v10 opening | max | 277.4 to 278.4 | 409 | 103.89 (33.4) | 5 |
| grenades in a 5v5 match | avg | 71.4 to 71.8 | 162 | 11.29 (16.7) | 0 |
| grenades in a 5v5 match | p95 | 123.8 to 125.7 | 246 | 20.69 (25) | 0 |
| grenades in a 5v5 match | max | 211.3 to 215.4 | 344 | 252.00 (37) | 4 |
| civilian match | avg | 153.2 to 153.4 | 185 | 20.14 (18) | 8 |
| civilian match | p95 | 203.5 to 205.6 | 232 | 29.26 (23.5) | 10 |
| civilian match | max | 241.5 to 253.0 | 328 | 69.68 (33.4) | 6 |
| 10v10 match, viewed NPC | avg | 146.2 to 146.5 | 184 | 17.78 (16.7) | 5 |
| 10v10 match, viewed NPC | p95 | 208.5 to 216.7 | 259 | 26.90 (23) | 9 |
| 10v10 match, viewed NPC | max | 253.7 to 264.8 | 376 | 39.78 (33.4) | 1 |
| come and go join | max | 260.7 to 261.3 | 376 | 31.00 (33.4) | 0 |
| come and go leave | max | 209.6 to 210.3 | 376 | 29.42 (33.4) | 0 |
| vehicle fleet rolling | avg | 60.4 to 60.5 | 186 | 7.07 (16.7) | 0 |
| vehicle fleet rolling | p95 | 72.2 to 72.9 | 213 | 9.35 (20) | 0 |
| vehicle fleet rolling | max | 72.6 to 73.4 | 333 | 19.72 (33.4) | 0 |
| vehicle fleet rolling over the idle lot | avg | 25.9 to 26.1 | 44 | 2.85 (4) | 0 |
| vehicle fleet resting over the idle lot | avg | 31.1 to 31.4 | 44 | 3.44 (4) | 0 |
| ambush order | avg | 20.8 to 21.0 | 162 | 4.42 (16.7) | 0 |
| ambush order | p95 | 30.3 to 30.5 | 194 | 6.68 (20) | 0 |
| ambush order | max | 416.6 to 419.8 | 498 | 204.81 (33.4) | 10 |
| npc crowd | avg | 60.6 to 60.8 | 181 | 7.36 (16.7) | 0 |
| npc crowd | p95 | 123.2 to 123.5 | 246 | 13.65 (20) | 0 |
| npc crowd | max | 157.1 to 157.4 | 405 | 20.97 (33.4) | 0 |
| gunfire | avg | 58.5 to 58.6 | 182 | 7.48 (16.7) | 0 |
| gunfire | p95 | 79.3 to 79.5 | 212 | 11.15 (20) | 0 |
| gunfire | max | 91.8 to 92.1 | 342 | 30.00 (33.4) | 0 |
| hit overload | avg | 59.0 to 59.3 | 179 | 10.50 (16.7) | 0 |
| hit overload | p95 | 63.2 to 64.0 | 185 | 20.31 (20) | 1 |
| hit overload | max | 64.5 to 66.4 | 299 | 60.80 (33.4) | 1 |
| idle crowd | avg | 16.6 to 16.8 | 165 | 2.00 (16.7) | 0 |
| crowd fall | avg | 45.8 to 46.0 | 255 | 3.79 (16.7) | 0 |
| crowd fall | p95 | 68.9 to 69.1 | 312 | 6.33 (20) | 0 |
| crowd fall | max | 212.6 to 213.2 | 645 | 14.70 (33.4) | 0 |
| furniture pile moving | avg | 8.1 to 8.8 | 150 | 1.05 (16.7) | 0 |
| furniture pile moving | p95 | 46.7 to 51.4 | 247 | 4.99 (20) | 0 |
| furniture pile moving | max | 58.5 to 62.9 | 375 | 9.10 (33.4) | 0 |
| furniture pile resting | avg | 0.7 to 0.9 | 42 | 0.35 (16.7) | 0 |
| frag and stun burst | avg | 31.1 to 31.2 | 196 | 3.32 (16.7) | 0 |
| frag and stun burst | p95 | 41.4 to 41.6 | 211 | 5.50 (20) | 0 |
| frag and stun burst | max | 86.5 to 89.6 | 340 | 14.23 (33.4) | 0 |

## The planted regression

Never committed: at da8bd6ca, `perf/match_5v5_stress` with an empty loop of 1,000,000 iterations in every measured frame
(a callable handed to `Perf.frame_stats`), not a quiet run, 5 busy Godot. It FAILed on instructions: avg **177.700 M**
over 165, p95 **217.616 M** over 211 (max 348.968 M of 422), its ms printed `not judged` (avg 14.95, p95 19.86, max 28.28,
all inside budget). With the loop removed it PASSed, straight after under the same other work: avg 73.761 M, p95 114.309,
max 244.988.

## The ms-only tests and the whole perf domain

2027-01-01, the same machine, beside other work. **No quiet run of the whole perf domain was made** with the final table:
the user decided to go on without one.

- `perf/nav_snap_repeat_stress`, quiet: 6.45 ms here and 6.55 on origin/main (8740af31), against 8.00.
- `perf/parked_vehicles_cost` on origin/main, quiet: PASS, 0.10 ms added by 20 vehicles (budget 0.20) and 0.18 among
  civilians (budget 0.30).
- The same here: 0.09, but 0.34 over 0.30 among civilians with 1 busy Godot on that line, so not a quiet result. A second
  play, `loaded` (the gate waited 30 minutes in vain, 2 to 6 busy Godot): PASS, 0.13 and 0.07. This branch changes no game
  code.
- `--domain=perf --quiet`, the run of the known limit above: 47 passed, 5 failed on ms only, 2 windowed tests skipped;
  load 3.7 as it started, 16 as it ended. No instruction ceiling failed. The failures: `match_civilians_stress` and
  `match_npc_vision` (figures above), `nav_plan_ring_stress` 8.56 against 8.00, `nav_snap_repeat_stress` 9.11 against
  8.00, and `parked_vehicles_cost` 0.37 against 0.30.

## The samples

Each rate's ten pairs, `ms/M`, in play order. A ceiling is the median of `budget × M / ms` over a line's ten.

```
5v5 match avg: 7.42/73.773 7.46/73.588 7.43/73.588 7.51/73.731 7.40/73.693 7.11/73.752 7.40/73.589 7.41/73.690 7.46/73.562 7.43/73.676
5v5 match p95: 10.82/114.747 11.16/115.790 10.94/113.633 10.94/115.638 10.88/114.825 10.45/114.733 10.80/114.268 11.07/114.598 11.10/113.723 10.78/114.108
5v5 match max: 18.85/244.288 18.81/244.503 19.40/244.237 19.97/244.396 18.86/244.106 19.76/244.817 19.24/244.361 20.50/244.492 20.01/244.356 19.11/244.189
10v10 match avg: 9.96/96.101 10.20/95.966 9.95/96.000 10.10/96.194 9.92/95.941 9.53/96.110 10.00/95.945 10.06/96.034 10.00/95.956 9.84/96.051
10v10 match p95: 15.63/157.761 15.65/161.943 14.89/161.926 15.47/157.550 14.28/161.885 14.40/159.400 15.06/162.032 15.40/162.246 14.63/159.447 14.17/159.636
10v10 match max: 19.32/215.725 20.62/211.677 20.69/217.535 19.35/219.611 18.61/214.114 18.56/215.746 18.62/216.039 18.24/210.087 20.03/215.886 18.74/220.675
10v10 opening avg: 13.26/124.001 13.19/123.940 13.26/124.183 13.13/123.938 12.66/124.154 13.15/123.990 12.97/123.964 13.01/123.993 13.09/123.916 13.16/124.032
10v10 opening p95: 17.82/158.558 17.56/158.585 17.99/158.611 18.01/158.350 16.82/158.710 17.16/158.303 17.77/158.499 17.80/158.403 17.64/158.277 17.40/158.646
10v10 opening max: 22.85/277.659 21.24/277.526 23.27/277.668 22.42/277.442 23.51/277.376 23.18/277.485 22.38/277.135 22.09/277.632 24.05/277.132 20.81/277.583
grenades in a 5v5 match avg: 7.37/71.237 7.22/71.222 7.29/71.219 7.24/71.192 7.02/71.194 7.30/71.147 7.36/71.240 7.31/71.206 7.31/71.178 7.27/71.211
grenades in a 5v5 match p95: 13.04/124.552 12.70/125.013 12.69/125.145 12.29/124.403 12.28/125.299 12.67/125.694 12.78/123.110 12.96/124.770 12.76/124.756 12.46/124.213
grenades in a 5v5 match max: 21.62/213.379 22.85/211.903 22.38/212.760 23.35/212.752 22.89/213.760 23.79/211.362 22.62/211.496 24.57/210.740 22.18/210.760 23.21/211.553
civilian match avg: 14.82/153.132 15.01/153.181 14.71/153.259 14.74/153.335 14.54/153.085 15.13/153.232 14.85/153.105 14.95/153.138 14.90/153.124 14.88/153.032
civilian match p95: 20.61/203.597 20.49/203.763 20.58/203.605 20.54/203.645 20.82/203.322 20.59/203.676 20.46/203.071 20.69/203.323 20.56/203.451 20.51/203.573
civilian match max: 27.47/240.441 25.71/251.444 26.07/242.625 24.11/250.480 25.07/245.804 26.17/247.221 24.45/241.569 24.38/250.142 23.07/250.081 23.79/243.933
10v10 match, viewed NPC avg: 13.18/146.458 13.43/146.541 13.11/146.578 13.26/146.410 13.26/146.414 13.20/146.396 13.28/146.267 13.28/146.226 13.39/146.496 13.28/146.374
10v10 match, viewed NPC p95: 18.95/212.695 18.75/211.171 18.95/214.806 19.46/213.507 18.63/213.174 18.70/214.291 18.89/210.703 18.55/215.078 18.61/214.761 19.05/213.092
10v10 match, viewed NPC max: 22.09/260.059 22.75/255.816 21.86/258.699 22.25/253.753 24.45/254.354 24.05/271.558 24.09/254.086 23.43/253.341 23.85/268.109 22.24/253.748
come and go max: 24.07/296.174 26.36/296.864 25.40/298.048 29.04/299.603 26.36/298.096 28.27/298.976 27.01/296.515 25.08/298.662 26.67/298.611 24.89/296.935
vehicle fleet rolling avg: 5.27/60.323 5.31/60.360 5.24/60.318 5.45/60.356 5.37/60.318 5.40/60.338 5.40/60.307 5.41/60.347 5.39/60.336 5.42/60.319
vehicle fleet rolling p95: 6.38/72.131 6.63/72.163 6.34/72.103 6.91/72.151 6.37/72.033 7.01/72.157 6.98/72.065 6.86/72.142 6.86/72.245 6.64/72.112
vehicle fleet rolling max: 7.13/72.546 7.26/72.496 7.17/72.510 7.27/72.467 7.18/72.797 7.33/72.493 7.26/72.622 7.53/72.486 7.42/72.370 7.35/72.583
ambush order avg: 2.18/20.977 2.19/20.982 2.17/20.978 2.13/20.966 2.15/20.953 2.15/20.973 2.10/20.964 2.14/20.958 2.16/20.963 2.14/20.970
ambush order p95: 3.32/30.473 3.15/30.432 3.23/30.410 2.93/30.495 3.47/30.440 3.10/30.351 3.01/30.513 3.00/30.221 3.44/30.423 2.97/30.422
ambush order max: 27.94/416.578 28.03/418.074 28.03/417.989 28.15/416.680 27.59/416.719 27.57/417.104 27.80/416.649 27.96/416.954 28.62/417.746 28.01/416.528
npc crowd avg: 5.52/60.793 5.59/60.800 5.59/60.798 5.54/60.800 5.63/60.780 5.65/60.776 5.61/60.777 5.63/60.795 5.57/60.794 5.63/60.791
npc crowd p95: 9.95/123.637 10.11/123.590 10.16/123.407 9.69/123.400 10.19/123.195 9.98/123.498 10.29/123.394 9.91/123.550 9.93/123.514 10.09/123.394
npc crowd max: 12.80/157.390 14.14/157.398 12.46/157.427 12.69/157.401 13.13/157.473 13.48/158.877 12.56/157.387 13.54/157.305 12.09/157.201 13.95/157.139
gunfire avg: 5.38/58.506 5.11/58.519 5.22/58.493 5.20/58.485 5.44/58.482 5.41/58.492 5.32/58.479 5.35/58.512 5.40/58.453 5.35/58.486
gunfire p95: 7.48/79.307 7.05/79.380 7.34/79.323 7.22/79.244 7.55/79.264 7.50/79.325 7.55/79.244 7.51/79.232 7.44/79.174 7.39/79.304
gunfire max: 12.26/91.741 8.20/91.609 8.14/91.809 8.07/91.745 9.42/91.740 8.59/91.869 9.25/91.907 9.23/91.724 8.69/91.760 9.59/91.976
hit overload avg: 5.45/59.106 5.54/59.053 5.49/59.008 5.59/58.943 5.11/59.024 5.50/59.082 5.35/58.977 5.47/59.106 5.39/59.093 5.71/58.994
hit overload p95: 6.71/63.523 6.92/63.180 6.83/63.297 6.89/63.441 5.96/63.097 6.87/63.708 6.62/63.174 6.88/63.433 6.59/63.395 6.89/63.753
hit overload max: 7.18/64.633 7.34/65.129 7.24/64.667 7.19/64.407 6.41/64.872 7.37/65.210 7.29/65.798 7.25/65.617 7.14/64.729 7.55/65.305
idle crowd avg: 1.69/16.771 1.69/16.767 1.66/16.736 1.67/16.746 1.69/16.750 1.69/16.739 1.70/16.744 1.72/16.774 1.66/16.741 1.66/16.741
crowd fall avg: 3.04/46.002 3.03/46.017 2.98/45.968 3.00/45.954 2.98/45.964 2.98/45.972 3.00/45.981 3.01/45.970 3.00/45.966 3.00/45.986
crowd fall p95: 4.47/69.023 4.52/68.975 4.35/69.040 4.44/69.071 4.35/68.998 4.34/69.019 4.41/69.023 4.42/68.953 4.43/69.038 4.40/69.041
crowd fall max: 11.12/212.819 11.28/212.974 10.92/212.737 11.01/212.724 11.14/212.673 10.97/212.751 10.86/212.699 11.14/212.756 11.01/212.872 11.01/212.820
furniture pile moving avg: 0.88/8.126 0.89/8.112 0.90/8.123 0.94/8.116 0.90/8.113 0.89/8.111 0.91/8.123 0.93/8.110 0.91/8.123 0.90/8.124
furniture pile moving p95: 3.65/46.518 3.65/46.685 3.82/46.641 4.29/46.365 3.59/46.641 3.77/46.413 3.93/46.446 3.76/46.605 3.78/46.543 3.58/46.698
furniture pile moving max: 5.38/58.264 4.89/58.919 5.38/58.062 5.56/58.040 4.88/58.088 5.29/59.112 5.23/59.160 5.26/58.006 4.88/58.265 4.83/58.453
furniture pile resting avg: 0.37/0.948 0.37/0.951 0.38/0.952 0.38/0.956 0.37/0.960 0.37/0.971 0.37/0.948 0.37/0.965 0.37/0.951 0.39/0.966
frag and stun burst avg: 2.75/31.127 2.65/31.151 2.62/31.147 2.65/31.140 2.71/31.148 2.64/31.149 2.63/31.160 2.62/31.152 2.67/31.146 2.63/31.158
frag and stun burst p95: 3.88/41.461 4.20/41.421 4.15/41.423 3.55/41.406 3.96/41.470 3.50/41.419 4.04/41.477 3.65/41.371 4.03/41.392 3.55/41.384
frag and stun burst max: 9.18/87.224 8.39/87.463 9.28/86.880 8.37/87.219 8.64/87.680 8.92/87.345 8.86/89.629 8.51/87.622 8.48/86.775 8.38/87.973
```

