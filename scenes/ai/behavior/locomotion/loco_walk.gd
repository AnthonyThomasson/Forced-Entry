extends RefCounted
## AI BEHAVIOUR sub-domain — LOCOMOTION's walk state, its part `walk`: what a walk under way is
## (`goal`, `walk_dest`, `way`) and what it is walked with (`agent`, `plan_map`, `character`), held
## once for the parts (`crowd`, `give_way`, `doors`, `leaves`, `stall`) to read, and the two changes
## to it that need those parts: `set_way` (put the walk on a way and its map) and `replan` (a held
## walk's re-plan). It holds the parts it works through, never its Locomotion, so it holds no owner.
## One per Locomotion.

## How a walk goes: on the plain map; round a body at rest by the steering map; held short of a
## body; or round the doorway views by the avoid map.
enum Way {
	PLAIN,
	ROUND,
	HELD,
	DOORS,
}

## Seconds between looks for a way round while held (the steering map catches up with a body that
## has just stopped).
const RECHECK := 0.25
## The walk's agent in plan terms: the seam to the nav's 3D (`NavigationAgent3D`).
const Agent := preload("res://scenes/ai/behavior/locomotion/loco_agent.gd")

## Pathfinding agent, or null (the walk steers straight).
var agent: Agent
## The world's navigation map: furniture only, what points are snapped and tested on.
var plan_map: RID
## The NPC's body, handed in once by `Locomotion.bind`: what a walk steers.
var character: Node
## The destination of the walk under way (INF: none yet).
var walk_dest := Vector2.INF
## Where the walk is going: the destination, or a free spot near it when a body stands on it.
var goal := Vector2.INF
## How the walk goes (`Way`).
var way: int = Way.PLAIN
## The parts a change of way works through.
var _crowd: RefCounted
var _give_way: RefCounted
var _doors: RefCounted


func _init(crowd: RefCounted, give_way: RefCounted, doors: RefCounted) -> void:
	_crowd = crowd
	_give_way = give_way
	_doors = doors


## Put the walk on `to` and the agent on that way's map; a hold starts its clocks.
func set_way(to: int) -> void:
	if to == Way.HELD and way != Way.HELD:
		_crowd.begin_hold()
	elif to != Way.HELD and way == Way.HELD:
		_crowd.hold_left = GameClock.frame()
	if to != way and (to == Way.HELD or to == Way.ROUND):
		_crowd.recheck_in = RECHECK
	if to != Way.HELD:
		_crowd.blocker = Vector2.INF
	if to != Way.ROUND:
		_crowd.step_out = Vector2.INF
	way = to
	var want := plan_map
	if to == Way.ROUND and _crowd.steering_map.is_valid():
		want = _crowd.steering_map
	elif to == Way.DOORS and _doors.map.is_valid():
		want = _doors.map
	if want.is_valid() and agent.get_navigation_map() != want:
		agent.set_navigation_map(want)


## The way a walk goes when no body is in it: round the doorway views when it has been given the
## avoid map, else the plain way.
func free_way() -> int:
	return Way.DOORS if _doors.map.is_valid() else Way.PLAIN


## The held walk re-plans: a body standing on the goal sends it to the nearest free spot near the
## destination; any other hold (a body sealing the only way) tells the caller
## (`crowd.take_blocked`), who may choose another walk.
func replan(from: Vector2, on_goal: bool) -> void:
	if on_goal:
		var spot: Vector2 = _give_way.free_spot(from)
		if spot != Vector2.INF:
			goal = spot
			_crowd.last_leg = false
			set_way(free_way())
			return
	_crowd.blocked = true


## Whether `map` (synchronized) has a route from `from` to the goal that passes no known body at
## rest (`resting`) closer than `WalkModel.PASS_CLEARANCE`, all the way and not only the first
## `LOOKAHEAD` px: a body just past that on the route would be met a few strides on, and the walk
## would be sent round again.
func clear_on(map: RID, from: Vector2, resting: Array) -> bool:
	if not NavBuilder.ready(map):
		return false
	return _crowd.first_on(from, NavBuilder.route(map, from, goal), 0, resting, INF) == Vector2.INF
