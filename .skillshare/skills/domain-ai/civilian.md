# Civilians (`scenes/ai/civilian/`)

The district's bystanders: `civilian.tscn` (faction `civilian`, empty-handed, outside `npc_controllers`) with its own
brainless controller, the second sanctioned AI controller beside the GoalController (interface 7). Spec:
`docs/civilians.md` (CV1 to CV7 and CV19 the calm walk, CV8 to CV12 the flight from shooting, CV13 to CV18 who they
are, CV17 and CV18 joining and leaving a match). Tests: `tests/ai/civilian/`.

To an NPC they are never hostile, their steps are no lead, and no walk rounds one (none is carved out of the steering
map: group `NavBuilder.UNCARVED`). Von hears of one only as what blocks a line of fire (the line stays blocked, the
shot held): "a bystander", never its name (`AgentTactics.object_label`). Civilians alone on a line do not make its
target hidden (`line.hidden`), and no grenade is offered whose zone holds one (G17, `perception-grenades.md`). The
faction tag is `Factions.CIVILIAN` (General, 11).

| File | Role |
|---|---|
| `civilian_controller.gd` | `CivilianController`: the character's `control` child: empty hands, the death line, `walk_on` / `head_for` (a test's seam), the static `shut_in(ground, at)` `MatchCivilians` places by, `let_go` (spot, search and noises; death and `MatchCivilians.leave` call it; from then it hears and does nothing), writes the intent. `walk_on(ground, walk_seed, spots)`: the typed ground (`CivilianGround`, only read) and the hide spots of the crowd bound with it (its own when none). |
| `civilian_walk.gd` | The walk's state: the edge walked, the next node, pauses, the way back onto the sidewalks (round the parking lots: the nearest ring edge its straight way reaches across no lot, else the nearest across one; one put on a lot walks out of it; beside edges that are all sealed it takes one past a lot's rim; that leg goes to the first of those edges `civilian_detour.gd` finds a way to, else it waits), the way out from between two seals. |
| `civilian_detour.gd` | The way straight back (CV3, CV19): where on an edge it ends (a point nothing stands on), the way there (round the stopped vehicles near it by their grown outlines, however far; round solids by the shortest way at most 200 px longer than without them, else that way all the same; empty when the vehicles leave none), and the lane a bend round another keeps to (the solids, kept-off lots and vehicles by the stretch; not a tower's wall, nor a piece holding the stretch's start). |
| `civilian_lane.gd` | The way along one edge (or a straight leg): nearest the kept offset, clear of every solid (read by its box in the edge's frame, all four corners), within bounds; `sealed` when nothing gets by. `block` adds the stopped vehicles by outline, each swept as its box (`SPARE` px past the solids' margin, `ROUND_SPARE` going round). Its statics are the outline geometry (`walls`, `rect_walls` for solids, `crosses`, `meets`, `holds_any`, `grown`, `box`, `corners`) and `sampled_in` (a sampled leg against a rect, what the walk bars a way back with). |
| `civilian_lanes.gd` | The walker's lanes over the ground and round the stopped vehicles (CV19): reads `NavWorld.stopped_vehicles` (9) when its version changes, widens to `vehicle_out` only where vehicles alone seal, says whether a change lies on a way (`affects`) or a vehicle bars a flight's step (`bars`), and keeps the ground untouched. |
| `civilian_steer.gd` | Bending round the character just ahead, waiting, never walking into one it touches; `press_on` lifts that for a while. Two waiting for each other with no way by: one turns back (`gives_way`, CV4). |
| `civilian_crowd.gd` | Who is about a point, for the bend and the dash: the group `characters` sorted by x once a physics frame for all civilians (again when its size changes). It answers what a pass over the group would (within reach, in group order) only while nothing moves more than 24 px after the frame's sort (a vehicle strike can reach about 30 px a frame) and none is added in a frame another leaves; a body that does either can be missed, for up to `LOOK_EVERY` (3) frames in the bend and 1 in the dash. |
| `civilian_headway.gd` | Stuck: no headway over the ground for its patience (waits behind one pausing not counted), so it turns back. Held about one spot for `hold_cap`, by anything: turns back and presses on. |
| `civilian_tuning.gd` (`CivilianTuning`) | Pace, pause, stray, escape, vehicle reach, way-apart, notice, stall and hold tunables. |
| `civilian_flight.gd` | The flight's states (calm, searching, running, straight, hiding, leaving), what a noise does in each (under way: an early hit or a place close ahead turns it at once; one that does not is kept and judged again), the quiet clock. The controller feeds it `shot`, `explosion` and its own `hit` (10), pre-filtered by distance. |
| `civilian_hide_search.gd` | One search as a job: the spots in reach tried nearest first against the rules of CV9; `serve()` shares `units_per_frame` among all of them, first in first out. |
| `civilian_hide_spots.gd` | `CivilianHideSpots`: one crowd's hide spots: the places of its ground (along sidewalks, in rooms), made on the first ask, and the spots taken, so two keep apart. One object for all of a match's civilians (`MatchCivilians`); the ground holds nothing of it. |
| `civilian_way_out.gd` | The way out of a building, for the flight and the calm walk: breadcrumbs of the way in (the controller notes them each frame), one NavBuilder route a physics frame among all civilians, taken only when it gets there, else back by the crumbs; the two alternate on a retry. |
| `civilian_dash.gd`, `civilian_doors.gd` | The way along a NavBuilder route: doors in it opened (24, duck-typed), open leaves gone round, people bent past, a fresh route when stuck. |
| `civilian_flight_tuning.gd` (`CivilianFlightTuning`) | Hearing range, quiet spell, search, budget and re-flight tunables. |

**The ground** is World Generation's `CivilianGround` (1), the one type of it the AI names: the walkway graph, the
towers' rects, the parking lots' rects (a calm civilian walks round a lot, CV1, CV5), the streets' solid footprints (the
towers' walls among them) and, for a flight, the other towers' room rects, the house's rect (a lone house's: its rooms'
bounds) and the district's. The AI only reads it. `MatchCivilians.populate` (23) reads it
(`CivilianGround.of`, with Navigation's furniture footprints and obstacle margin), keeps it for those who join, and
hands it on with the match's one hide-spots object.

**A civilian that left** is freed while others may still hold it: an event it posted is heeded on a listener's later
tick. Ask `is_instance_valid` before `is` (`perception_hearing.gd`'s footfall).

**Cost.** A leg's way is worked out once per edge from the solid rects, and with no way open again only every 2 s; a
NavBuilder route is asked to walk out of a building at most one a physics frame among all civilians, and a civilian
with no way out asks again only every 2 s (a walk out that gets no further may route afresh, as any run's does); the
look for others is one frame in three and reads the few about it (`civilian_crowd.gd`), never the whole group; the way
out of a building measures the buildings again only once the civilian has gone as far as the last measure left room
for. A flight's ray, snap and route work is capped per frame for all civilians together (`units_per_frame`), so a
crowd fleeing at once queues instead of spiking a frame; the spot list is built once per crowd.

Each civilian is a whole character, so what scales with a district is anything done for every walker every frame, and
any pass over every character from each civilian or each perception. Its scene is in the group `coarse_body` (limbs
worked out less often: `domain-character`, its body side file) and NPC sight skips civilians
(`perception-bookkeeping.md`). Guards: `perf/match_civilians_stress` (a 5v5 with 100, some walking, some fleeing);
joining and leaving (CV17, CV18): `perf/match_civilians_come_and_go`, and drawn, windowed on request,
`perf/civilian_join_drawn`.
