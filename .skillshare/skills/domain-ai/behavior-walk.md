# AI locomotion: the walk state

Side file of `behavior-locomotion.md`: `scenes/ai/behavior/locomotion/loco_walk.gd`, the part `walk`.

`walk` (a `RefCounted`, built `Walk.new(crowd, give_way, doors)`) holds no owner: it holds the sibling parts it changes the walk through, never its Locomotion. It is the one public seam to a walk under way, so no part reads an underscore member of Locomotion (`grep -rnE "[a-z_]+\._[a-z]" scenes/ai/behavior/locomotion*`, ignoring `self.` and `super.`).

- **State** (read by `crowd`, `give_way`, `doors`, `leaves`, `stall`, an entry's approach): `goal` (where the walk is going: the destination, or a free spot beside it), `walk_dest`, `way` (`Way.PLAIN` / `ROUND` / `HELD` / `DOORS`, aliased as `Locomotion.Way`), `agent` (the `loco_agent.gd` seam; null: no nav agent, a straight-line walk), `plan_map` and `character` (handed in by `Locomotion.bind`).
- **Changes:** `set_way(way)` puts the walk on a way and the agent on its map (a hold starts its clocks); `replan(from, on_goal)` is a held walk's re-plan (a free spot beside a taken destination, else `crowd.take_blocked`); `free_way()` is the way a walk with no body in it goes (the avoid map if it has one, else plain); `clear_on(map, from, resting)` is whether a map's route to the goal passes no body at rest.
- Locomotion keeps `_begin` and runs `check`, `check_walking` and `last_stretch` (public, for a test to drive) each frame from `move_to` and `reached`.
- `tests/ai/ai_parts_free_suite.gd` frees it with the NPC (`loco.walk`).
