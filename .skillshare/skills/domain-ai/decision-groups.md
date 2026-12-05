# AI · The decision job's prepare stage (`prepare_steps.gd`, `group_steps.gd`, `group_build.gd`)

Side file of `decision-job.md` (split out to keep it under the 8192-byte cap). The prices are `decision-prices.md`'s.

A level that first reads a lazy group (`snapshot-demand.md`) pays the whole build inside one `advance()`: `leads` 2.3 ms mean and 7.4 max (a stun in the stack pulls `entries` in, 1.6), a hostile's `grenade_throws` 0.7 mean and 4.8 max. The job builds ahead of the walk what it reads anyway, a unit of work a step, into the snapshot, so the planner finds it built.

## The stepper (`PrepareSteps`)

`Snapshot.prepare(root)` and `Snapshot.steps_for(need)` hand out one stepper (`snapshot/prepare_steps.gd`): `next_kind()` says what the next step is (`PrepareSteps.Kind`: `GROUP_UNIT`, `GROUP_FINISH`, `THROW_BLOCK`, `THROW_RANK`, `THROW_ROUTE`, `DONE`), `step()` runs it. `prepare`'s runs, in order: the groups the root reads (with `root` only), the `grenade_ready` search, the throws it found. `steps_for` is the one run of its group. Each is null for a hand-made snapshot, `steps_for` also for a built group.

A run is asked of the snapshot only as its turn comes: its free work (a count, `grenade_ready` false with no grenade, the clear-lob rays, a group's begin) happens inside the `next_kind()` that reaches it. A run's kind the stepper cannot map is `UNMAPPED`: it has no price, never ends the run.

## `GroupBuild` and the authors

An option group is built in steps (`GroupBuild`, `snapshot/group_build.gd`): **units** (one `Callable` each) and one free **finish** that puts what they made into the group (the sort, the cap, the summary). `next_kind()` says `Kind.UNIT`, `FINISH` or `DONE`; `step()` runs one; `run()` runs all. The one-shot `lead_group` / `entry_group` (`SnapshotOptions`) and `grenade_group` / `shots_grenade_group` (`SnapshotThrows`) are `begin_*().run()`, so the one-shot and the stepped build are one code path and the work order (rays, routes, snaps, random draws) is the same.

| Group | Units, in the one-shot's order | Finish |
|---|---|---|
| `leads` | one per lost hostile (its route, and a moving one's heading), one per point heard (gunfire, then footsteps), the shots' origin (under fire, no hostile known), the allies' combat calls together | drop a lead checked since, sort by age, cap, `lead_pos`, summary |
| `entries` | one per doorway (`_entry_pick`: geometry, the slot claimed, the route) | sort (a suspect room first, then nearest), cap, wording |
| a hostile's `grenade_throws` / the shots' | one per grenade kind carried, each ahead of by scan units (`SnapshotThrows._scanned`: a block of `ThrowSpots.block_size` 48 raw throw-spot candidates, ended early once it has done `ThrowSpots.block_work` 80 of `ThrowSpots.work()` (a count in quarter-units: four for each count of `GrenadeArc.work` (it counts every sweep or level cast, a remembered one again) and one for each raw candidate tested); the throw spot itself is stepped, `SnapshotThrows._wayed`: the rank, then a route a step, each candidate through the cheap tests asking the planner, a unit that returns true runs again first (`GroupBuild.step`); the shots' unit goes aim by aim) | summary |

## The stage (`DecisionJob`, `Stage.PREPARE`)

After the refusal step the job takes `prepare(_entry == &"root")` in hand. The entry is read at the claim: a fight or an order starts deeper and never reads the leads. Its runs are still spoken of as three pieces (the tests' names):

- **Group piece:** `entries` (only while a stun can be thrown, which hands the leads the entries' rooms to leave out) then `leads`, each stored as it ends. A group already built is skipped, also one that came to be built while its steps were in hand (a reader of everything).
- **Throw piece:** the `grenade_ready` search (`snapshot-demand.md`).
- **Grenade piece,** only when the search found a throw: the throws of the hostile (or the shots' origin) it found one at, one grenade kind a step, each step charged the planner work it did beyond its unit (`DecisionBudget.charge`, `work_unit`). The sources the search went through before that one, and every source when it found none, are the empty group (no planner call), read by the walk as built.

The throws at another hostile are built when the walk reads them: the driven level stalls (`snapshot-object.md`), the job's `Stage.STALL` builds the group by `steps_for` a priced step at a time (the same group as the whole build's) and the level runs again. A read that built it whole was 120 ms in one frame in `perf/grenade_match_stress`.

As the stage ends the job calls `Snapshot.reread`, the last thing before the walk: what it makes again and which groups built ahead it forgets is `snapshot-object.md`.

**Wasted units, rare:** a decision that starts at the root can walk from a deeper node (`combat`) when the NPC sees a hostile in between; the groups were built for nothing. The cost is the units spent, no wrong answer.

**Still built whole, when the walk reads it:** `search_rooms`, `explore`, `interactions` and `rooms`; the grenade throws of every hostile but the one the search found a throw at; the `odds` and `exposure` sections (the text, cheap); a group `reread` forgot. Not in this stage at all: the per-NPC fixed cost, the escape search and the cone (`decision-prices.md`).

Each step holds the walked-route memo (`open()`) as any lazy read does. Every kind is priced (`DecisionJob.step_cost_of`; an unknown kind fails loudly). `_cursor.kind` (`Cursor`, `decision_job.gd`) holds the kind the steps last said, so noting the next cost never asks them again outside the pool.

Tests: `ai/decision/prepare_steps_in_order` (the runs in order, nothing worked out before a step is asked for, no root groups below the root), `ai/decision/throw_groups_built_before_the_walk` (the throws at the found hostile built before the walk; the sources the search passed, or all when none was found: empty groups equal to the whole build's, no planner call), `ai/decision/walk_stalls_on_an_unbuilt_group` (a level that reads a group not built stalls on it, its steps build it, and no step of the walk asks the arc planner), `walk_stalled_level_equals_undriven_walk`, `ai/decision/group_piece_matches_whole` (paces 1, 2 and 1000, an older snapshot completed between batches, with and without a stun, the shots' origin; the leads forgotten as a stun is read on the radio; a group built whole while a build is in hand is built once), `claim_seen_during_group_piece` (a claim radioed during the group piece is in the walk's snapshot), `claim_seen_by_entries_during_throw_piece` (a slot claim and a combat call during the throw piece are in the walk's entries and leads), `decision_job_pieces_suite` (the stage's steps, the claims read after the last, a decision below the root builds no root groups, a job cancelled in the stage asks no more), `decision_job_suite` (every kind priced).
