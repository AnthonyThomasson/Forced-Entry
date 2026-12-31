# Joins and leaves (`perf/match_civilians_come_and_go`, `perf/civilian_join_drawn`)

Side file of `perf.md`. The two guards of `docs/civilians.md` CV17 and CV18. They judge only each join's or leave's own frame and
the two after it, max only (no avg or p95), at `Perf.SMOOTH_MAX_MS` (33.4). Every other measured frame is printed beside them as `plain frames`, with each
kind's median and max and the `join` / `leave` call times, and with `--verbose` the worst frames and what ran in each
(`tests/_perf/churn_probe.gd`). Judge a run only on a quiet machine. When plain frames are over 33.4 too, the run is
undecided: it MAY be the machine, but also a fight's spike or a cost a join defers past the two frames (a nav re-bake). Rerun
quiet and compare, and look at what ran in the slow frame.
Main-thread instructions print beside the ms (a report, no verdict; windowed: `no counts`): the join, leave and plain frames' median and max, and the whole window's avg / p95 / max, join and leave frames included.

- `match_civilians_come_and_go` is headless: the 5v5 with 100 civilians after first contact, joins on drawn spots and at points,
  leaves of calm, fleeing and hiding ones.
- `civilian_join_drawn` is windowed only, run on request: a calm district with 100 civilians under the 3D view, with
  `render_3d_post_cost`'s window probe (every measured frame drawn) and each join at a point seen on screen. Headless reports
  it SKIPPED (`NOT RUN`). Run: `tools/run_tests.sh --windowed --quiet --verbose --id=perf/civilian_join_drawn`.
