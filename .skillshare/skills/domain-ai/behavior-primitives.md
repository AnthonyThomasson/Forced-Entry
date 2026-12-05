# AI primitive modules

One module per primitive, `scenes/ai/behavior/primitives/<name>.gd`: each primitive's own steps and state and its answers to the shared rules. Loaded by name (`RunningLeaf.named`; `hold`'s for a name with none), one per adopted leaf (`task.module`). `Behavior.setup` has `RunningLeaf.warm()` load them all, listed from the folder (`ResourceLoader.list_directory`, which names them `.gd` in an exported build too) and recorded in `RunningLeaf.warmed`, so none compiles mid-game. Entered from `behavior.md`, whose table says what each primitive does.

No shared rule switches on a primitive's name: it asks the running leaf's module (`task.module(behavior)`) one of a fixed set of questions, whose base answers are a primitive that does nothing special. A new primitive is a file of its name in `primitives/` and a node in `decision_tree.gd` (`ai/primitive_loader_suite` fails on a name written with no file).

## The question set

- `primitive.gd`: its life (`begin`, `step`, `resume`, `ongoing`, `wants_decision`), its walk (`walking`, `way_blocked`), and `committed`, `needs_target`, `every_frame`, `progress`, `runs_entry`, `primed`, `offered_target`, `give_up_lost_target`, `poll_throw`, `defers_evade`, `ignored_body`.
- `parts/primitive_gait.gd` (`gait`): `posture`, the walk's `may_run`, `walk_is_fight`, `leash_waits`, and a run's `run_destination`, `asks_run`, `run_near`, `sprinting`, `catches_up`.
- `parts/primitive_gaze.gd` (`gaze`): `own`, `resting`, `door`.
- `parts/primitive_guard.gd` (`guard`): `covers`, `keeps_out`, `enters`, `avoid_entering`. `parts/guarded_walk.gd` is the guard part of a primitive whose every walk is covered.
- `parts/primitive_readout.gd` (`readout`): `covering`, `reached_lead`, `combat`, `throw_plan`, `entry_debug`, `entry_view`. A primitive walking to its leaf's `point` puts `_destination()` in its `combat` (`requested_point`, `point`, otherwise null), which the targets overlay draws (`debug.md`).

## The walk

**`walking()`** is the one answer, per stage, that the walk's rules read: an order stopping it (LD6), the sealed way, the entry guard (E9), keeping out of doorway views (E18), the leash break (LD23) and running (`behavior-policy.md`, `entry-guard.md`). Each rule keeps its own filter, and a primitive opts out of one with an answer; but the entry guard and the doorway views take in only a primitive whose guard part says so (`covers`, `keeps_out`; `melee` and `follow` take no such part).

| Module | `walking()` | Its walk's opt-outs and own answers | Beyond the walk |
|---|---|---|---|
| `move.gd` | Not arrived, or covering the room | `may_run` not a room search; `walk_is_fight` under COMBAT; guarded walk, `enters` only until arrived | `needs_target`; rests unless covering; `covering`, `reached_lead`, reads out its destination |
| `engage.gd` | Always (the walk in and the repositions) | `may_run` not in position; `walk_is_fight`; guarded walk | `needs_target`; crouches in position; own gaze there; reads out its destination |
| `melee.gd` | Always | `walk_is_fight`; not `leash_waits`; not covered; runs at `engage_pos` | `needs_target`, `ignored_body`; own gaze |
| `interact.gd` | To its object: not using it, it is there, out of reach | `may_run` false; guarded walk | Own gaze; `service` (the interaction in hand) |
| `hold.gd` | Never | | Crouches fighting in place; rests |
| `reload.gd` | Never | | Crouches fighting in place; rests |
| `entry.gd` | The approach | `may_run` false; not `leash_waits`; keeps out, never covered, `avoid_entering`; its own `way_blocked` (every phase) | `committed`, `every_frame`, `runs_entry`, `poll_throw`, `defers_evade`; own gaze; crouches on a frag slot; entry read-outs |
| `throw.gd` | The walk to the throw spot | `may_run` false; covers a leaf with `walk`; its own `way_blocked` (the walk and the closing aim) | `resume`, `committed`, `every_frame`, `offered_target`, `give_up_lost_target`, `poll_throw`, `defers_evade`; `throw_plan` |
| `defend.gd` | Not at the post, or pushed `DEFEND_DRIFT` off it | Guarded walk | Crouches fighting at the post; rests on `door_pos` |
| `ambush.gd` (extends `defend.gd`) | As `defend` | As `defend` | `primed`; crouches at the post |
| `follow.gd` | Not at its spot | Its own `way_blocked` (stands where held); runs to the live spot, asks to, `catches_up` | `ongoing`, never on the cadence |

Tests: `ai/primitive_loader_suite`, `ai/primitive_readout_suite` (the destination read-out), `ai/walk_rules_suite` (every rule over every primitive's stages), `ai/follow_primitive_suite`; their stand-ins are `tests/_ai/walk_probe.gd` and `walk_stand_ins.gd`.
