# Civilians (`scenes/ai/civilian/`)

The district's bystanders: `civilian.tscn` (faction `civilian`, empty-handed, outside `npc_controllers`) with its own
brainless controller, the second sanctioned AI controller beside the GoalController (interface 7). Spec:
`docs/civilians.md` (the calm walk). Tests: `tests/ai/civilian/`.

To an NPC they are never hostile, their steps are no lead, Von is not told of them, and no walk rounds one (none is carved
out of the steering map: group `NavBuilder.UNCARVED`).

| File | Role |
|---|---|
| `civilian_controller.gd` | The character's `control` child: empty hands, the death line, `walk_on` / `head_for` (a test's seam), writes the intent. |
| `civilian_walk.gd` | The walk's state: the edge walked, the next node, pauses, the way back onto the sidewalks. |
| `civilian_lane.gd` | The way along one edge: nearest the kept offset, clear of every solid, within bounds; `sealed` when nothing gets by. |
| `civilian_steer.gd` | Bending round the character just ahead, waiting, never walking into one it touches. |
| `civilian_headway.gd` | Stuck: no headway over the ground for its patience (waits for one that will move on not counted), so it turns back. |
| `civilian_tuning.gd` (`CivilianTuning`) | Pace, pause, stray, way-apart, notice and stall tunables. |

**No AI → World Generation edge:** `MatchBuilder.bind_civilians` (23) reads the walkway graph, the towers' rects and the
streets' solid footprints (the towers' walls among them) and hands them over as plain data.

**Cost.** A leg's way is worked out once per edge from the solid rects, and with no way open again only every 2 s; a
NavBuilder route is asked only to walk out of a building, at most one a physics frame among all civilians; the look for
others is one frame in three.
