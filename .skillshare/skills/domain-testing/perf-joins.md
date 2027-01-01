# Joins and leaves (`perf/match_civilians_come_and_go`, `perf/civilian_join_drawn`)

Side file of `perf.md`. The two guards of `docs/civilians.md` CV17 and CV18. They judge only each join's or leave's own frame and
the two after it, max only (no avg or p95), at `Perf.SMOOTH_MAX_MS` (33.4). Every other measured frame is printed beside them as `plain frames`, with each
kind's median and max and the `join` / `leave` call times, and with `--verbose` the worst frames and what ran in each
(`tests/_perf/churn_probe.gd`). An ms verdict holds only on a quiet machine. When plain frames are over 33.4 too, the run is
undecided: it MAY be the machine, but also a fight's spike or a cost a join defers past the two frames (a nav re-bake). Rerun
quiet and compare, and look at what ran in the slow frame.
Where main-thread instructions are counted, the worst join frame and the worst leave frame are each judged on them against
a ceiling, and on the ms only in a quiet run (`perf-instructions.md`); windowed there are no counts. The per-offset, plain
frames' and whole window's counts are a report.

- `match_civilians_come_and_go` is headless: the 5v5 with 100 civilians after first contact, joins on drawn spots and at points,
  leaves of calm, fleeing and hiding ones.
- `civilian_join_drawn` is windowed only, run on request: a calm district with 100 civilians under the 3D view, with
  `render_3d_post_cost`'s window probe (every measured frame drawn) and each join at a point seen on screen. Headless reports
  it SKIPPED (`NOT RUN`). Run: `tools/run_tests.sh --windowed --quiet --verbose --id=perf/civilian_join_drawn`.
