# Performance guards on the district (#182)

Side file of `domain-testing` (`perf.md`). The match guards moved from a lone house to a downtown district (`Perf.configure_match`),
and the standard of `perf.md` stands (`SMOOTH_*` is untouched; no guard is skipped or tagged). The exceptions are the gates below, which moved on the district premise with the user's sign-off (recorded in the brief of the review-fix task), and each test header says why it is heavier than the house.

## Gates moved on the district premise

A district match is a different load from a house (nine towers and their streets, a nav map of about 800 polygons against 130, the
invaders starting in the street), so these gates moved. Each was signed off by the user.

- `Perf.MATCH_CONTACT_WITHIN` 20 → 30 s: the sides are in contact 6 to 30 s into a district match (the invaders walk in from the street).
- `perf/match_5v5_stress` timeout 40 → 50 s, for the same wait.
- `perf/bake_and_path_stress` `REBAKE_BUDGET_MS` 12 → 150 and `QUERY_BUDGET_MS` 10 → 60: it measures the planning re-bake of a district whole
  (~57 ms, a house ~2.5) and 300 queries on a map of ten times the polygons. The synchronous re-bake became a test seam; what a frame
  pays was held by the new `ASYNC_BUDGET_MS` (60, starting an async re-bake) and `STEERING_BUDGET_MS` (15, a steering re-bake of the one to
  four tiles a character stops in).
- `perf/bake_and_path_stress` `STEERING_BUDGET_MS` 15 → 10 (#192, 2026-11-07): the steering re-bake of a tick read about 5.5 ms and now reads
  2.52 and 2.58 ms (a tick cuts only the pieces that moved), so the budget is set again at about 4x.
- `perf/bake_and_path_stress` (#280, 2026-12-01; signed off by the user on #280, both guards): that seam is gone, and two planning guards
  stand. `WHOLE_BUDGET_MS` 150: the whole planning and ring bake in the call (`NavSource`, `NavRing`; nothing assigned), about 128 ms, so
  judge it on a quiet machine only. `REBAKE_BUDGET_MS` 150 → 60, the budget `ASYNC_BUDGET_MS` (removed) had: `rebake_now`'s main-thread
  part, about 21 ms. `STEERING_BUDGET_MS` and `QUERY_BUDGET_MS` stay.
- `perf/match_civilians_stress` `P95_MS` 20 → 21.5 (#297, 2026-12-02; the user's decision; avg 16.7 and max 33.4 stay): with curbside parking the
  match's contact comes at 6.9 s (24.3 s with curbs off), so the 300-frame window covers the opening's fight (deaths, ragdoll steps, a
  grenade) in the wider curbs-on world: p95 19.6 to 20.75 against 18.8 to 19.4. Over 1200 frames of the same match avg / p95 read 13.6 /
  18.8 against 14.3 / 18.7 to 18.9, one 300-frame chunk 16.4 to 21.5 in either world; 100 civilians alone (900 frames) 7.7 to 7.9 / 9.2 to
  9.5 against 7.9 / 9.5; a ragdoll step 0.40 to 0.42 ms against 0.33 to 0.37. So it is the window, not a slower world; 21.5 is the worst
  read plus 0.75 ms.
- `perf/match_civilians_stress` and `perf/grenade_match_stress` run with straight lots (`worldgen.lot_angles` off, #296; every number
  above is of straight lots). With angled lots and curbs together the first's sides lie in ambush and no shot is fired in 90 s, and the
  second's fight bursts a frag beside its undying thrower: 40 fragments into one body, about 21 ms of a 43 ms frame (worst budget 37).
- `SMOOTH_AVG_MS`, `SMOOTH_P95_MS`, `SMOOTH_MAX_MS`, every vision budget and the house budgets of `perf/generate_houses_stress` did not move.

The dated runs, profiles and spikes that followed (#190, #192 and its extensions) are history: [ADR 0017](../../../docs/adr/0017-district-perf-measurement-history.md).
