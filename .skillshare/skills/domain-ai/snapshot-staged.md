# AI · Snapshot, built in pieces (`agent_snapshot.gd`, `snapshot/snapshot_build.gd`)

`AgentSnapshot.build()` makes the whole snapshot in one call; the same build can run in resumable pieces, for a caller that spreads a decision over several steps or prices what each costs. `snapshot.md` holds the snapshot itself; the **decision job** (`decision-job.md`) is the caller that steps it, one piece per work unit of `DecisionBudget`.

## The build

`AgentSnapshot.begin_build(rooms, goal, activity, gather, freeze := Callable())` returns a `SnapshotBuild` and runs nothing. `step()` runs the next piece, `next_piece()` says which kind it is (`SnapshotBuild.Piece`), `done()` and `result()` end it. `result()` is the `Snapshot` `build()` returns (`snapshot-object.md`). `build()` and `AgentPerception.sense()` just step every piece.

| Piece | Runs | Work |
|---|---|---|
| `START` | once | calls `gather` for the knowledge (a `DecisionKnowledge`), and `freeze` for the entries that go into the snapshot as they stand then; reads the damage taken once (`parts["dmg"]`: the retreat spots, the `hurt` fact and the situation line use it, `staged_build_damage_read_once`); makes the build's own context (`_context`: a `DecisionContext` over the rooms and knowledge, with its own `DecisionCaches`); picks the hostiles to analyse (`_analysed_ids`) |
| `HOSTILE`, `SPOTS`, `FLANKS`, `REST` | a run per hostile given full analysis (`_analyse_step`, a state machine over `parts["half"]`: `pin`, `next`, the line and the fire's accumulator, the sides still to try) | HOSTILE: the hostile pinned once (eye and twin rid, `AgentSnapshot._pinned`, re-checked each piece: one freed or ducked in between is the one the first saw), its line of fire and `FireSpots.begin` (the rings). SPOTS: `FireSpots.spots_step` (the sector spots and the ambush spots). FLANKS: one side a piece (`AgentTactics.flank_side`, the sides `flank_sides_to_try`; a hostile with none goes straight on). REST: advance positions, the analysis, the target's option groups and sections. The cheap `line` entry of every listed-but-unanalysed hostile ahead of it in the contacts' order, and of those after the last analysed one, rides with the HOSTILE piece |
| `AMBUSH` | a chunk a piece | only for an `ambush` order whose doorway's posts are not ranked yet (`SnapshotOrders.ambush_work`): `EntryPosts.AMBUSH_CHUNK` (4 of 80) candidate offsets of the ranking (`ambush_step`), kept when the last is through, so the order option at FINISH finds it (a ranking whose house or tunables changed under its chunks is a mix of two: kept nowhere, `stale`, and the build begins it again; none on an unbaked map, nothing is kept there); a cold ranking is 15 to 23 ms (a chunk 1 unit), the whole in one piece was a 40 ms frame in the grenade match (`ai/combat/ambush_ranking_in_chunks`: the same ranking at any chunk) |
| `RETREAT` | once, with a threat to fall back from (a hostile known, or fire it came from) | the retreat group of the option groups (`_options.retreat_group`, kept in `parts["retreat"]`: the heaviest of the finish's groups), ahead of the finish; without a threat the finish builds it |
| `FINISH` | once | the shared parts, facts, option groups, the sections, then the `Snapshot`, handed the authors, the context, the analysed targets and the stun, which it owns from then on |

The work order is the one-shot build's, so the rays, routes and random draws are the same and a fight does not move. A lazy group, fact or section is not a build piece: it is built when first read (`snapshot-demand.md`), or ahead of the walk by the snapshot's prepare steps (`decision-groups.md`).

## `AgentPerception.begin_sense(goal, activity, engaged_id := 0)`

`sense()` staged: `begin_build` with the perception's `_gather_knowledge` (`learn_by_sight`, the contacts, the callouts, the carried grenades, the order ...) and `_frozen_entries` (a `confinement.copy()`). Both run at the START piece, so `Snapshot.confinement()` is the confinement of the build's start whatever the live one becomes by its end (`perception.md`, the confinement).

## Rules

- What a build is made over is in the `SnapshotBuild` and its `ctx`; the authors hold nothing of a decision (`snapshot-object.md`, the decision context). A build dropped for a new one is freed and never resumed; nothing it did outside itself is undone, and nothing needs to be.
- Completing an older snapshot between the pieces of a held build (the debug overlay, `DecisionRecord.complete()`, the spectator card, a test) is safe: each reads its own `ctx`, and the throws' caches (`ctx.caches.throw_memo`: the throw spots, their candidate points and whether a spot exists, by key) are its own.
- The walked-route memo (`hold_walks`, the doorway views' `begin_decision`) is held by whoever runs pieces together: `build()` / `sense()` for their whole run, the decision job for the pieces it runs in one `advance`. It is never open between frames, so a door turned or a re-bake between frames is never read through it, and never into the planner's walk (`perception-views.md`). A build it drops (a claim over it) is freed, never resumed.
- The radio is read again for a built snapshot as the walk begins, not by a piece: `Snapshot.reread` (`snapshot-object.md`).
- `result()` asserts `done()`.
- Tests: `ai/decision/staged_build_matches_whole` (a stepped build equals `sense()` in facts, sections, options, wording and the walk over it, with an older snapshot completed between every piece, its own context's rooms poisoned; the confinement view is frozen at the start), `ai/decision/staged_build_unanalysed_hostiles` (four hostiles, the third engaged: the line entries between and after the analysed ones, two pieces per analysed hostile), `ai/decision/staged_build_hostile_between_pieces` (a hostile ducked or freed between its two pieces), `ai/combat/ambush_ranking_in_chunks` (the chunks equal the whole; a house changed under them is stale).
