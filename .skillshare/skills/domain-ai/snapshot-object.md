# AI · The `Snapshot` object and the decision context (`snapshot/snapshot.gd`, `snapshot/decision_context.gd`)

Side file of `snapshot.md`: what `build()` / `sense()` return, how it is read, and where a decision's authors find what they are built over.

## `Snapshot` (`class_name`)

It owns one decision's `facts`, global `sections`, each analysed hostile's sections, option groups (a hostile's under `options()["per_target"][id]`), gun name and frozen confinement, and what the rest is built over: the context, the analysed targets and whether a stun can be thrown. `AgentSnapshot` builds it; a test hand-makes one with `Snapshot.new(parts)` (any of `facts`, `sections`, `sections_per_target`, `options`, `gun`, `confinement`), which holds only what it is given.

What a walk rarely reads is built when first read: the snapshot asks its own builder, `SnapshotDemand` (`snapshot-demand.md`), for the value and keeps it. Eager or lazy is private, and only `Snapshot` makes or reaches the builder, over a `SnapshotAuthors` record (`snapshot_authors.gd`: the options, sections and throws authors, the claim ledger, the tactics; `AgentSnapshot.setup()` fills one for all its snapshots).

| Call | What it does |
|---|---|
| `fact(name)` | the fact, worked out now if lazy; false for none |
| `group(name, target := GLOBAL)` | hostile `target`'s group of that name first, else the global one, built now if lazy; `{}` for none |
| `section(name, target := GLOBAL)` | the same for a state section; `""` for none |
| `complete()` | builds everything still missing (what an eager build holds); idempotent |
| `arm(on)`, `missing()` | the stall, below |
| `prepare(root)`, `steps_for(need)` | what is built ahead of a walk, and a stalled group, as one priced stepper (`decision-groups.md`) |
| `reread(callouts)` | the radio read again, below |
| `refuse(confinement)` | an order that cannot be carried out: fact `ordered` false, and `confinement` replaces the frozen copy |

The planner reads through `fact`, `group`, `section`, `gun()` and `confinement()`; the job changes a built snapshot only through these methods. The views `facts()`, `sections()`, `sections_per_target()`, `analysed()`, `options()`, `gun()`, `confinement()`, `context()`, `targets()` (each analysed hostile's `{ t, a }`) and `built()` (the groups built on demand) show what is held now, for the equality tests, `ZoneList` and the debug reads. They hand out the snapshot's own objects. All are read only, except that a test also sets a decision up through `context()` (poisoned rooms, no tactics cache). Tests read a snapshot through them, never its builder.

## The stall (`arm`, `missing`)

While a driven walk's level runs, the planner has the snapshot armed. A `group` or `section` read that would have to build a heavy group (a grenade throw group, also through `exposure`) returns empty, and the first one is noted: `missing()` is its `{ name, id }`. The planner puts the level back, keeps the need on its walk (`DecisionWalk.need`, read as `DecisionPlanner.stalled()`), and the job builds it by `steps_for(need)`. An unarmed read builds; a built value never stalls. `arm()` forgets what was noted, whichever way it is set. `begin` disarms, and so does the end of a walk, so a `decided` handler reads built values.

## `reread(callouts)`

Makes again what the snapshot made of the radio when the calls differ from those the build read: the flank sides' `held_by` with the options and sections made from them, the hostile group's allies, `stack_has_stun`. It reads and writes only the snapshot's own state. The job calls it as its prepare stage ends, the last thing before the walk, so a claim radioed during the build or the stage is seen (`ai/decision/claim_seen_as_the_walk_begins`, `claim_seen_during_throw_piece`).

The leads and entries built ahead are forgotten when what they read of the radio (`GroupReads`, `snapshot/group_reads.gd`: the allies' combat calls without their ages, and for the entries the ledger's slot claims, noted as each begins) differs now (`Snapshot._forget_stale_groups`; the leads go with the entries while a stun can be thrown, whose rooms they leave out), so two NPCs bound for one doorway never pick one slot (`claim_seen_by_entries_during_throw_piece`). A claim that puts a stun in the stack (the stun changed) drops the leads the same way (`_forget_leads`; `group_piece_matches_whole`). The walk builds a forgotten group whole as it reads it: a lump, rare, since it takes a doorway claim or a combat call in the few frames the stage lasts.

## The decision context

`DecisionContext` (`class_name`) is what one build's snapshot is built over, each a typed field: `self_pos`, `self_id`, `space`, `map`, `world` (the `World2D`), `exclude`, the contacts' `hostiles` and `allies`, `callouts`, each hostile's `fronts` and `analyses` (written by the FINISH piece, read by `reread`), the house `rooms`, `knowledge` (a `DecisionKnowledge` split by topic into `world` (`WorldKnowledge`) and `combat` (`CombatKnowledge`), filled by `AgentPerception._gather_knowledge` at the build's START; the engaged hostile is `knowledge.combat.engaged_id`, the leader's order `knowledge.combat.order`, a `SquadOrder` or null) and `caches` (`DecisionCaches`, `decision_caches.gd`: `covered_from`, the tactics geometry's `tactics_cache`, null to compute everything plain, and the throws' `throw_memo`). `AgentSnapshot._context` makes one per build. An author reads the one a call hands it and keeps nothing of a decision, so an older snapshot completed between the pieces of a newer build reads its own. A new thing a decision's authors read is a field on `WorldKnowledge` or `CombatKnowledge`.

After the START the radio's calls are `ctx.callouts` alone (`reread` writes there, not into the knowledge). A test hand-makes a context with `tests/_ai/decision_context_probe.gd` (`blank()`, `at(body)`: no tactics cache).
