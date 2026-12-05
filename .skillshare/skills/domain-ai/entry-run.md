# AI entry: the running entry and `Entry`'s surface

Starting, ending, interrupting and pausing an entry: `scenes/ai/behavior/entry_run.gd` (`EntryRun`, held as `Behavior.entry_run`) over `entry.gd` (`Entry`, held as `entry_run.entry`). Back to `entry.md`.

## `Entry`'s public surface

`setup(loco, perception, coverage, eyes, combat)` and `bind(character)` (once each, from `Behavior.setup` / `bind`), `begin(params) -> bool` (false when the doorway is unknown or no slot is free: the entry is over), `step(delta, gaze_held, hostile_in_view) -> bool` (true when over; the one way the sight facts go in), `end(told)`, `laid(params)` (the slots are laid: only once the nav map is baked), `approach_points()`, `hold_claim_back(held)`, `reset()`, `committed()`, `throwing()`, `take_calls()`, `take_turned()`, `take_thrown()`, `way_blocked()`, `expects_burst(plan)`, `holding_for_go()`, `holds_crouched()`, `debug()`, `debug_view()`. `Entry` is at gdstyle's `max-public-methods` cap.

**`end(told)` is the only writer of phase `done`**, for `Entry` and its parts alike. `told` is `abort`, `done` or none. A step ends only an entry under way, and only one on the air radios it; one whose claim never went out drops its queued calls.

## The lifecycle (`EntryRun`)

It holds `pending` (an adopted ENTER, or a detour, waits a tick, and for its slots to be laid, before `begin`), `paused` (the order a detour swapped out), `held` (a decision held off while the bang's thrower throws), `join_done` (a join whose order ended while it approaches or stacks is told so once, `_join_over`, LD25) and the nav-map wait (`ROUTE_WAIT`).

- `set_leaf` -> `adopt(leaf, take)`: an ENTER is pending; with a detour that `carries(leaf)` still running, the new order is paused behind it.
- `apply` -> `tick(delta, gaze_held, hostile_in_view)`; the `entry` module's `way_blocked()` -> `way_blocked()`.
- The entry guard -> `detour(gate)`, `cancel_detour()` (give the detour up and resume the paused order) and, for an ordered stack's way read, `drop_unheard()` and `wait_for_map(delta, baking)`.
- **A detour pauses the whole `RunningLeaf`** in `paused` and runs a copy of it as the `entry`. Over a running ENTER, `detour()` first ends its entry with an `abort`, and the paused ENTER starts afresh on resume. When the entry ends the paused leaf comes back with its commit timer refilled (a `throw` begins its order again).
- **`interrupt(why)` is the only way anything but the entry and its guard ends it** (the guard uses `cancel_detour`, `detour` and `drop_unheard`). Its callers are `set_leaf` (`&"new_order"`), `fallback()` (`&"no_decision"`) and the evade reflex (`&"evade"`). It drops the paused order, rearms that order's detour doorway, clears `pending` and calls `Entry.end(&"abort")`. `why` is shown in `debug_state()["interrupted"]`; no behaviour reads it.
- Ask which order and phase run through `order()` (`{ primitive, params, paused }`: the paused order's behind a detour), `doing()` (`EntryState.Doing`, one value per phase) and `running()` (pending counts). A pending entry has begun nothing: `doing()` is not yet `APPROACHING`, while `progress()` reads as the approach.

Tests, world-free: `tests/ai/entry_run_suite.gd` (adopt, detour, interrupt, resume), `tests/ai/entry_end_suite.gd` (`end`, `doing()`, the status words).
