extends Node
## AI BEHAVIOUR sub-domain — LOCOMOTION. Owns the NavigationAgent3D (`agent`) and turns a target
## point into steering on the character: `move_to()` writes `character.movement.move_input` to
## follow a navigated path around walls and furniture and through doorways. The navmesh (baked by
## the Navigation domain) carves out furniture and rings the house with a walkable outdoor strip, so
## paths route around a piece and reroute through another doorway when one is blocked.
##
## A walk accounts for the characters the NPC KNOWS of (its part `crowd`, locomotion/loco_crowd.gd:
## `bodies`, the perception's contacts, what it sees or saw a moment ago; never a body it has not
## seen), and never walks into one. Civilians are left out of them: the walk goes on into one and
## shoves past, so it is for a civilian to keep out of an NPC's way. A body at rest on the walk is
## gone round, however far round, by the navigation domain's steering map, which has the characters
## at rest carved out too; when that map has no way round (the body seals the only way, or has only
## just stopped and is not carved yet) or the body stands on the destination, the walk stops short
## of it, waits, and re-plans: a free spot near a taken destination, else the caller is told the way
## is blocked (`crowd.take_blocked`) and may choose another walk. Two walkers coming at each other
## do not collide: one gives way (its part `give_way`, loco_give_way.gd). A walk the entry guard
## covers also keeps out of the view of every doorway into a room not clear for passing when it can
## (its part `doors`, loco_doors.gd): on the Navigation domain's avoid map, which has those views
## carved out too, when the route round them is within the cap the perception works out. Every other
## walk is the plain map's (furniture only). Its part `stall` (loco_stall.gd) samples the
## character's progress for the stuck overlay.
##
## Steering always aims at the next navmesh waypoint, so the character's own push physics bulldoze
## furniture sitting on the route without ever tunnelling a wall. It is behaviour's movement tool
## only — it holds no decision or combat state. Falls back to straight-line steering when there is
## no nav agent. It also holds the house's rooms (set each tick by `Behavior`), which the search
## coverage samples a room from; which room a point lies in is the perception's
## (`confinement.room_at`).

## The parts (`walk`, `crowd`, `give_way`, `stall`, `doors`, `leaves`, `aim`).
const Walk := preload("res://scenes/ai/behavior/locomotion/loco_walk.gd")
const Crowd := preload("res://scenes/ai/behavior/locomotion/loco_crowd.gd")
const GiveWay := preload("res://scenes/ai/behavior/locomotion/loco_give_way.gd")
const Stall := preload("res://scenes/ai/behavior/locomotion/loco_stall.gd")
const Doors := preload("res://scenes/ai/behavior/locomotion/loco_doors.gd")
const DoorLeaves := preload("res://scenes/ai/behavior/locomotion/loco_door_leaves.gd")
const Aim := preload("res://scenes/ai/behavior/locomotion/loco_aim.gd")
## How a walk goes (`walk.way`), held on the walk state.
const Way := Walk.Way
## The walk's agent in plan terms: the walk's seam to the nav's 3D (`NavigationAgent3D`).
const Agent := Walk.Agent
## The walk's last-leg rule (`PASS_CLEARANCE`), held once with the doorway geometry that predicts
## it (`AgentEntry.slot_reach`).
const AgentEntry := preload("res://scenes/ai/perception/agent_entry.gd")
## A known character whose smoothed track is slower than this (px/s) is AT REST: it stands where it
## is, and a walk goes round it or stops short of it; any faster one is a walker, given way to
## (`give_way`). A walking pace is 150; a body standing still but jostled by another reads 20 to
## 30.
const REST_SPEED := 40.0
## A walk that passes a body's centre closer than this (px) walks into it. Two bodies touch at 28
## px; the steering map's hole round a body at rest keeps a route about 33 to 35 px off it (body
## radius + `NavBuilder.OBSTACLE_MARGIN` + agent radius). Held on `AgentEntry` (`PASS_CLEARANCE`),
## whose slot prediction walks by the same number (`slot_reach`).
const PASS_CLEARANCE := AgentEntry.PASS_CLEARANCE
## How far along the walk (px) the bodies at rest on it are looked for.
const LOOKAHEAD := 400.0
## A walk held short of a body stands this far (px, centre to centre) from it.
const STOP_GAP := 56.0
## A hold that begins again with the NPC within this many px of where the last one began (that one
## ended under `crowd`'s `HOLD_GAP` s of game time ago) is the same hold going on
## (`crowd.begin_hold`).
const HOLD_MOVED := 16.0
## Seconds between looks for a way round while held (the steering map catches up with a body that
## has just stopped).
const RECHECK := Walk.RECHECK
## A destination moved further than this (px) from the walk's is a new walk.
const NEW_WALK := 8.0

## The NPC's tunables, handed in by `setup`: how close (px) counts as "arrived" when steering
## straight-line (no nav agent) is its `tuning.pace.arrive_dist`, read live.
var tuning: NpcTuning
## World-space room rects (`{ key, type, rect }`) of the house, set each tick by `Behavior` from the
## controller's inject.
var rooms: Array = []
## The bodies the walk accounts for and the ones at rest on it: gone round, or held short of; see
## loco_crowd.gd.
var crowd := Crowd.new(self)
## Giving way to a walker, keeping off a body, a free spot near a taken destination; see
## loco_give_way.gd.
var give_way := GiveWay.new(self)
## The character's progress, sampled for the stuck overlay; see loco_stall.gd.
var stall := Stall.new(self)
## The walk round the doorway views (E18); see loco_doors.gd.
var doors := Doors.new(self)
## The door leaves on the walk's way, opened or gone through by a clean gap: loco_door_leaves.gd.
var leaves := DoorLeaves.new(self)
## Pointing the agent at the goal only when that can change its path: loco_aim.gd.
var aim := Aim.new()
## The walk's state and its two changes (`walk.set_way`, `walk.replan`); see loco_walk.gd: the
## agent, the plan map, the NPC's body, the destination, the goal and the way.
var walk := Walk.new(crowd, give_way, doors)
## The agent's own arrival distance (px), what a walk arrives within unless it asks for less.
var _reach := 16.0


## Keep the NPC's `npc_tuning`, and resolve + wire the navigation agent. `agent` may be null (then
## everything falls back to straight line steering). The agent starts on the world's own map
## (`walk.plan_map`: furniture only, which points are snapped to and tested on); `walk.set_way`
## moves it to the steering map for a walk that goes round a body at rest.
func setup(agent: NavigationAgent3D, npc_tuning: NpcTuning) -> void:
	tuning = npc_tuning
	if agent == null:
		return
	walk.agent = Agent.new(agent)
	# The agent has not picked its map yet (its own _ready comes after the controller's), so read it
	# off the world its character stands in.
	var body := walk.agent.body()
	if body != null and body.is_inside_tree():
		walk.plan_map = NavWorld.map_of(body)
	crowd.steering_map = NavBuilder.steering_map(walk.plan_map)
	_reach = walk.agent.target_desired_distance


## Hand in the NPC's body. Called once by `Behavior.bind()`.
func bind(character: Node) -> void:
	walk.character = character


## Snap a world point onto the navigation mesh so it is actually reachable — a room's geometric
## centre is often inside furniture (off the navmesh), which would make the nav agent treat it as
## unreachable and wedge the NPC trying to shove toward it. Returns `p` unchanged with no nav agent.
func reachable(p: Vector2) -> Vector2:
	if walk.agent == null:
		return p
	return NavBuilder.snap(walk.plan_map, p)


## Whether world point `p` lies ON the baked navmesh — i.e. walkable floor, not inside a carved
## furniture hole or outside the walkable area — true when the closest navmesh point is within `tol`
## px of `p`. Returns true when there is no agent or the map isn't baked yet (nothing to test
## against), so callers don't over-filter during the first frames. Used to keep search-coverage
## points off furniture.
func on_navmesh(p: Vector2, tol: float = 8.0) -> bool:
	if walk.agent == null:
		return true
	if not NavBuilder.ready(walk.plan_map):
		return true
	return NavBuilder.snap(walk.plan_map, p).distance_to(p) <= tol


## Read-only: the pathing state behind the current move, for the AI's `debug_state()` snapshot. Uses
## only side-effect-free agent reads — notably NOT `get_next_path_position()`, which advances the
## agent's path index and so would perturb movement if called out of band by an observer. `next` is
## therefore read off the path array at the live index instead.
func debug_state() -> Dictionary:
	if walk.agent == null:
		return { "agent": false }
	var path: PackedVector2Array = walk.agent.get_current_navigation_path()
	var idx: int = walk.agent.get_current_navigation_path_index()
	# Points go out as [x, y] int pairs: JSON (how an observer serializes this) has no Vector2, and
	# pixel precision is ample for diagnosis.
	return {
		"agent": true,
		"target": _point(walk.agent.target_position),
		"reachable": walk.agent.is_target_reachable(),
		"finished": walk.agent.is_navigation_finished(),
		"next": _point(path[idx]) if idx < path.size() else [],
		"way": ["plain", "round", "held", "doors"][walk.way],
		"held_for": snappedf(crowd.held_for, 0.01) if walk.way == Way.HELD else 0.0,
		"last_leg": crowd.last_leg,
		"giving_way": give_way.yield_id != 0,
	}


## The walk the nav agent is following: `{ path: PackedVector2Array, index: int }` (the waypoints
## and the one it is heading for), or {} with no agent or no path. Read after `move_to`, so it is
## the walk that was just steered.
func path_ahead() -> Dictionary:
	if walk.agent == null:
		return {}
	var path: PackedVector2Array = walk.agent.get_current_navigation_path()
	if path.size() < 2:
		return {}
	return { "path": path, "index": walk.agent.get_current_navigation_path_index() }


## A world point as a JSON-safe [x, y] int pair.
func _point(p: Vector2) -> Array:
	return [int(p.x), int(p.y)]


## Whether the NPC has reached `point`: the walk there is done (at the point, or at the free spot it
## took near it when a body stands on the point), or within `tuning.pace.arrive_dist` straight-line
## with no agent.
## Never while the walk is held short. `within` (px) asks for a closer arrival than the agent's own
## (`move_to`).
func reached(point: Vector2, within := 0.0) -> bool:
	if walk.agent != null:
		_begin(point, within)
		aim.at(walk.agent, walk.goal, tuning.pace.reask_frames)
		_last_stretch()
		return (walk.way != Way.HELD and walk.agent.is_navigation_finished()
				and not leaves.detouring())
	return walk.character.global_position.distance_to(point) < tuning.pace.arrive_dist


## Steer `character.movement.move_input` toward `dest` along a navigated path (around walls and
## furniture, through doorways) by heading for the next navmesh waypoint each frame, accounting for
## the characters the NPC knows of (`crowd.bodies`):
## - a body at rest on the walk is gone round by the steering map, whatever the detour, when that
##   map has a way round it (`Way.ROUND`); with none (it seals the way, or the map has not caught up
##   with it yet) or with the body standing on the destination, the walk is held short of it
##   (`STOP_GAP`), waits, and re-plans (`_check`, `walk.replan`);
## - a walker coming at the NPC is given way to, unless the NPC has the right of way
##   (`give_way.apply`).
## Bodies the NPC does not know of are not accounted for: furniture physically on the route (a piece
## shoved off its baked hole) is shoved aside by the character's own push physics. Falls back to
## plain straight-line steering when there is no agent. `within` (px, 0 = the agent's own arrival
## distance) makes the walk end closer to `dest`: a spot others stand beside (a stack slot), where a
## stride short is on the next one.
func move_to(dest: Vector2, within := 0.0) -> void:
	if walk.agent == null:
		var straight: Vector2 = dest - walk.character.global_position
		walk.character.movement.move_input = (Vector2.ZERO
				if straight.length() < tuning.pace.arrive_dist
				else straight.normalized())
		return
	_begin(dest, within)
	aim.at(walk.agent, walk.goal, tuning.pace.reask_frames)
	_last_stretch()
	give_way.kept_off = false
	give_way.yielding = false
	if walk.agent.is_navigation_finished() and walk.way != Way.HELD:
		walk.character.movement.move_input = Vector2.ZERO
		return
	# Always steer toward the next navmesh waypoint — never the raw destination, which can lie
	# across a wall. `next` is wall-safe, and for an unreachable target it steps toward the closest
	# reachable point.
	var next := walk.agent.get_next_path_position()
	if _check():
		# The walk changed map or goal: steer by its new path.
		next = walk.agent.get_next_path_position()
	if leaves.work(crowd.step):
		return  # A door in the way is being opened: the walk waits for it.
	var here: Vector2 = walk.character.global_position
	if walk.way == Way.ROUND:
		next = crowd.step_to(here, next)  # Out of its own carved footprint first.
	var desired: Vector2 = next - here
	desired = desired.normalized() if desired.length() > 0.001 else Vector2.ZERO
	if (walk.way == Way.HELD
			and (here.distance_to(crowd.blocker) <= STOP_GAP
			or walk.agent.is_navigation_finished())):
		desired = Vector2.ZERO  # Held: stand short of the body, waiting for it to move.
	elif doors.waiting():
		desired = Vector2.ZERO  # The way round the held stack's room is still being baked.
	walk.character.movement.move_input = desired
	give_way.apply()
	give_way.keep_off()


## Start a walk to `destination` (or to the doorway `leaves.redirect` sends it by first), arriving
## within `within` px (0 = the agent's own distance), unless it is the walk under way (a destination
## that drifts a few px, a target being followed, carries the walk on).
func _begin(destination: Vector2, within := 0.0) -> void:
	# A way that runs through a door given up on goes by another doorway first.
	var dest := leaves.redirect(destination)
	var reach := within if within > 0.0 else _reach
	if walk.agent.target_desired_distance != reach:
		walk.agent.target_desired_distance = reach
	if walk.walk_dest != Vector2.INF and dest.distance_to(walk.walk_dest) <= NEW_WALK:
		if walk.goal == walk.walk_dest:
			walk.goal = dest
		walk.walk_dest = dest
		if (walk.goal != walk.walk_dest
				and crowd.taker(
					crowd.at_rest(walk.walk_dest, PASS_CLEARANCE),
					walk.walk_dest,
				) == Vector2.INF):
			# Done at the free spot beside it, and nobody stands on the destination now: on to it
			# (`_check` is not run once a walk is over).
			walk.goal = walk.walk_dest
		return
	walk.walk_dest = dest
	walk.goal = dest
	crowd.blocked = false
	doors.decided = false
	doors.map = RID()
	crowd.last_leg = false
	walk.set_way(Way.PLAIN)


## A walk round the doorway views whose avoid map ends short of the goal walks the last stretch on
## the plain map: a goal by a view's edge (a stack slot beside the doorway) is off that map, which
## keeps the body its radius out of the view, and `walk_route` takes a route that ends within
## `AgentDoorViews.AVOID_REACH` of it. Without it the walk would be over where the avoid route ends.
## So does a walk round bodies at rest whose steering map ends short of a goal no body stands on (a
## stack slot between two that are taken lies inside their carved margins): the rest is walked plain
## (`crowd.last_leg`), held short of a body on it; held, it looks again every `RECHECK` for a way
## round: one that ends at the goal, or a new last leg whose plain way passes clear of every known
## body at rest (`crowd.goes_round` with `held_leg`), so it never takes one the body holding it, or
## another, stands on.
func _last_stretch() -> void:
	var agent := walk.agent
	var here: Vector2 = walk.character.global_position
	if walk.way not in [Way.DOORS, Way.ROUND] or not agent.is_navigation_finished() \
			or here.distance_to(walk.goal) <= agent.target_desired_distance:
		return
	if walk.way == Way.DOORS:
		doors.map = RID()  # Decided: no way round for the rest of this walk.
	elif crowd.taker(crowd.at_rest(walk.goal, PASS_CLEARANCE), walk.goal) == Vector2.INF:
		crowd.last_leg = true
	else:
		return  # A body stands on the goal: the hold and the free spot beside it are `_check`'s.
	walk.set_way(Way.PLAIN)
	aim.at(walk.agent, walk.goal, tuning.pace.reask_frames)


## Whether the plain way from where the NPC stands to `p` passes the body the walk is held short of
## (closer than `PASS_CLEARANCE` and than it stands to it now, `crowd.first_on`): the hold seals `p`
## too.
## False while the walk is not held.
func seals(p: Vector2) -> bool:
	if walk.way != Way.HELD or crowd.blocker == Vector2.INF or walk.character == null:
		return false
	var from: Vector2 = walk.character.global_position
	var route := PackedVector2Array([from, p])
	if walk.agent != null and NavBuilder.ready(walk.plan_map):
		route = NavBuilder.route(walk.plan_map, from, p)
	return crowd.first_on(from, route, 0, [crowd.blocker], INF) != Vector2.INF


## Check the walk against the bodies at rest the NPC knows of, once a physics frame: the first one
## on its path ahead (within `LOOKAHEAD`), or one standing on its goal, and choose the way. True
## when the walk's map or goal changed.
## - On the plain map or round the doorway views, a body on the path is gone round by the steering
##   map when that map has a way round it that clears every known body (`crowd.goes_round`); with
##   none,
##   or a body on the goal, the walk is held short of it.
## - Going round, a body on the steering path (one that map has not carved yet) holds the walk the
##   same way; a walk that keeps out of the doorway views goes back to the avoid map once its route
##   there passes no known body (looked at every `RECHECK` s), so going round a body does not take
##   it through the views for the rest of the walk.
## - Held, the walk goes on its free way (`walk.free_way`: the avoid map for a walk that keeps out
##   of the doorway views, else the plain map) once nothing known is on it, or round once the
##   steering map has a way round (looked for every `RECHECK` s); after `crowd`'s `WAIT` s it
##   re-plans (`walk.replan`; `crowd.check_held`).
func _check() -> bool:
	var frame := Engine.get_physics_frames()
	if frame == crowd.checked_frame:
		return false
	crowd.checked_frame = frame
	var delta := crowd.step
	var from: Vector2 = walk.character.global_position
	var resting := crowd.at_rest(from, LOOKAHEAD + PASS_CLEARANCE)
	var was_map := walk.agent.get_navigation_map()
	var was_goal := walk.goal
	doors.update(delta)
	if walk.goal != walk.walk_dest and crowd.taker(resting, walk.walk_dest) == Vector2.INF:
		walk.goal = walk.walk_dest  # The destination is free again.
	var blocker := crowd.taker(resting, walk.goal)
	var on_goal := blocker != Vector2.INF
	if not on_goal:
		var path: PackedVector2Array = walk.agent.get_current_navigation_path()
		blocker = crowd.first_on(
			from,
			path,
			walk.agent.get_current_navigation_path_index(),
			resting,
		)
	match walk.way:
		Way.PLAIN, Way.ROUND, Way.DOORS:
			_check_walking(from, resting, blocker, on_goal, delta)
		Way.HELD:
			crowd.check_held(from, resting, blocker, on_goal, delta)
	return walk.agent.get_navigation_map() != was_map or walk.goal != was_goal


## `_check` for a walk under way (plain, round or round the doorway views): a body on its path
## (`blocker`) is gone round by the steering map when it can be, else holds the walk; a walk round a
## body that keeps out of the doorway views goes back to the avoid map once its route there is
## clear (and, for a held stack's member, does not go into the room it keeps out of: the map was
## given from where it was, not from here), and one whose route round now goes into the room a held
## stack's member keeps out of (the map has carved the walker itself since, D38) back to its free
## way, to be held or gone round anew.
func _check_walking(
	from: Vector2,
	resting: Array,
	blocker: Vector2,
	on_goal: bool,
	delta: float,
) -> void:
	if blocker != Vector2.INF:
		if not on_goal and not crowd.last_leg and crowd.goes_round(from, resting):
			walk.set_way(Way.ROUND)
		else:
			walk.set_way(Way.HELD)
			crowd.blocker = blocker
	elif walk.way == Way.ROUND:
		crowd.recheck_in -= delta
		if crowd.recheck_in <= 0.0:
			crowd.recheck_in = RECHECK
			if _doors_clear(from, resting):
				walk.set_way(Way.DOORS)
			elif crowd.step_out == Vector2.INF and doors.enters_kept_out(crowd.steering_map):
				# The steering map has carved the walker since (its own body at rest): its route
				# round now goes into the room it keeps out of. Its free way again, looked at anew.
				walk.set_way(walk.free_way())


## Whether a walk round a body may go back to the avoid map from `from`: the map's route is clear
## of the bodies at rest `resting` and does not take a held stack's member into the room it keeps
## out of (the map was given from where the walk was, not from here).
func _doors_clear(from: Vector2, resting: Array) -> bool:
	return (doors.map.is_valid() and walk.clear_on(doors.map, from, resting)
			and not doors.enters_kept_out(doors.map, from))
