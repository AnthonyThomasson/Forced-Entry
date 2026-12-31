# Joins and leaves (`perf/match_civilians_come_and_go`, `perf/civilian_join_drawn`)

Side file of `perf.md`. The two guards of `docs/civilians.md` CV17 and CV18. They judge only each join's or leave's own frame and
the two after it, at `Perf.SMOOTH_MAX_MS` (33.4). Every other measured frame is printed beside them as `plain frames`, with each
kind's median and max and the `join` / `leave` call times, so a red run shows whether the join or the machine was slow
(`tests/_perf/churn_probe.gd`). Judge a run only on a quiet machine: plain frames over 33.4 too are the machine's.

- `match_civilians_come_and_go` is headless: the 5v5 with 100 civilians after first contact, joins on drawn spots and at points,
  leaves of calm, fleeing and hiding ones.
- `civilian_join_drawn` is windowed only, run on request: a calm district with 100 civilians under the 3D view, with
  `render_3d_post_cost`'s window probe (every measured frame drawn) and each join at a point seen on screen. Headless reports
  it SKIPPED (`NOT RUN`). Run: `tools/run_tests.sh --windowed --quiet --verbose --id=perf/civilian_join_drawn`.
