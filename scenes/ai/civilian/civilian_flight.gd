extends RefCounted
## AI domain: a civilian's flight from shooting (docs/civilians.md): what it heard, where it runs,
## hiding there crouched, and the way back out once all is quiet. The controller feeds it the noises
## (`hear`, `struck`) and asks `move` each physics frame while it is `active`.

enum State {
	CALM,
	SEARCHING,
	RUNNING,
	STRAIGHT,
	HIDING,
	LEAVING,
}

const Search := preload("res://scenes/ai/civilian/civilian_hide_search.gd")
const Spots := preload("res://scenes/ai/civilian/civilian_hide_spots.gd")
const Dash := preload("res://scenes/ai/civilian/civilian_dash.gd")
const WayOut := preload("res://scenes/ai/civilian/civilian_way_out.gd")
## Running straight away, it is held up when it covers under `CRAWL` px in `STALL` s, and looks
## this far (px) ahead for the house and the edge of the ground.
const STALL := 0.3
const CRAWL := 12.0
const AHEAD := 24.0
## The turns (rad) off straight away tried in order when held up, none past a right angle, so it
## never comes nearer the source.
const BENDS: Array[float] = [0.0, 0.8, -0.8, 1.5, -1.5]
## Noises kept from under way: one within `SAME_PLACE` px of another stands for it, `KEPT` at most.
const SAME_PLACE := 96.0
const KEPT := 6
## With no way out of a building, or one it did not get out by, it tries again this long (s) after.
const RETRY := 2.0

## Where the flight stands.
var state := State.CALM
## Where the shooting it flees came from.
var source := Vector2.INF
## Noises not yet heeded: `[point, way]`, `way` the hit's direction, ZERO for a shot or burst.
var _heard: Array = []
## Seconds since anything was heard, and since this flight began.
var _quiet := 0.0
var _age := 0.0
## The walking ground (`civilian_controller.gd` `walk_on`) and the hide spots on it.
var _ground := CivilianGround.new()
var _spots := Spots.new()
var _search: Search
var _dash := Dash.new()
## Running straight away: where it set off, where it last made headway, the seconds since, and
## the turn of `BENDS` it is on.
var _straight := [Vector2.ZERO, Vector2.ZERO, 0.0, 0]
## Noises heard under way that did not turn it, `[from, hit]`, oldest first: judged again once
## `settle_time` has passed, and where it stops. And whether the first of those has been done.
var _kept: Array = []
var _settled := false
## The place the flight under way was turned from (INF: none).
var _left := Vector2.INF
## Seconds before it looks for a way out again.
var _retry := 0.0


## Flee over `ground`, hiding at `spots` (see `civilian_controller.gd` `walk_on`).
func setup(ground: CivilianGround, spots: Spots) -> void:
	_ground = ground
	_spots = spots


## A shot or a burst at `point` was heard.
func hear(point: Vector2) -> void:
	_heard.append([point, Vector2.ZERO])


## It was hit at `point` by something going `way`.
func struck(point: Vector2, way: Vector2) -> void:
	_heard.append([point, way.normalized()])


## Whether it has anything but its calm walk to do.
func active() -> bool:
	return state != State.CALM or not _heard.is_empty()


## One physics frame for `character`; false once it is calm again, to walk on from where it is.
## `walk` is its calm walk (`civilian_walk.gd`), asked the way back out of a building.
func move(character: Node2D, delta: float, walk: RefCounted) -> bool:
	_quiet += delta
	_age += delta
	# A flight starting: its way out is to the nearest sidewalk, whatever the walk had given up.
	if state == State.CALM:
		walk.forget_ways_given_up()
	for noise: Array in _heard:
		_heed(character, noise[0], noise[1])
	_heard.clear()
	if (not _settled
			and _age >= CivilianFlightTuning.settle_time
			and state in [State.SEARCHING, State.RUNNING, State.STRAIGHT]):
		_settled = true
		_turn_to_kept(character)
	character.movement.move_input = Vector2.ZERO
	character.movement.run_input = state in [State.RUNNING, State.STRAIGHT]
	if character.movement.run_input:
		character.posture.set_stance(&"stand")
	match state:
		State.SEARCHING:
			_await_search(character)
		State.RUNNING:
			_run(character, delta)
		State.STRAIGHT:
			_run_straight(character, delta, walk)
		State.HIDING:
			_hide(character, delta, walk)
		State.LEAVING:
			_leave(character, delta, walk)
	return state != State.CALM


## Forget the noises heard and not yet heeded (no frame of it is left to heed them in).
func forget_noises() -> void:
	_heard.clear()


## Let go of the spot and the search (it has died or left, or starts a new flight).
func drop(character: Node) -> void:
	state = State.CALM
	_spots.release(character.get_instance_id())
	if _search != null:
		_search.cancel()
		_search = null


## Take in a noise at `point` (a hit's direction `way`): the quiet starts afresh. Calm or walking
## out, it flees it. Hiding, it flees anew from a hit and from a place that can see it. Under way,
## only what `_turns` it does; the rest is kept, to be judged again.
func _heed(character: Node2D, point: Vector2, way: Vector2) -> void:
	_quiet = 0.0
	var hit := way != Vector2.ZERO
	var from := _back_along(character, way) if hit else point
	match state:
		State.CALM, State.LEAVING:
			_flee(character, from)
		State.HIDING:
			if hit or _sees(character, from):
				_flee(character, from)
		_:
			if _turns(character, from, hit):
				_flee(character, from)
			else:
				_kept = _apart_from(from)
				_kept.append([from, hit])
				if _kept.size() > KEPT:
					_kept.pop_front()


## Whether a noise from `from` turns a flight under way: its place can see the civilian (a hit's
## always does) and is well round to another side than the one it flees (`new_side`), once the
## flight has had `settle_time`. A hit from such a side does not wait for that, nor does a place
## close ahead; but not the place it was just turned from, so two close by never hold it.
func _turns(character: Node2D, from: Vector2, hit: bool) -> bool:
	var here := character.global_position
	var turned := absf(here.direction_to(from).angle_to(here.direction_to(source)))
	var round_side := turned > CivilianFlightTuning.new_side
	var urgent := ((hit and round_side) or _close_ahead(character, from, turned)) and (
		from.distance_to(_left) > SAME_PLACE)
	var due := round_side and _age >= CivilianFlightTuning.settle_time
	return (urgent or due) and (hit or _sees(character, from))


## Whether `from`, `turned` round from the place fled, is close ahead (`CivilianFlightTuning`).
func _close_ahead(character: Node2D, from: Vector2, turned: float) -> bool:
	var here := character.global_position
	if here.distance_to(from) > CivilianFlightTuning.ahead_range:
		return false
	var running: Vector2 = character.movement.move_input
	return (turned > CivilianFlightTuning.ahead_turn
			or (running != Vector2.ZERO and absf(running.angle_to(here.direction_to(from)))
				< PI - CivilianFlightTuning.ahead_turn))


## Flee the newest kept noise that turns it now, if one does.
func _turn_to_kept(character: Node2D) -> void:
	for i in range(_kept.size() - 1, -1, -1):
		if _turns(character, _kept[i][0], _kept[i][1]):
			_flee(character, _kept[i][0])
			return


## It has stopped: it hides, unless the place of a noise kept from the way can see it crouched
## here, which it flees.
func _arrive(character: Node2D) -> void:
	state = State.HIDING
	character.movement.run_input = false
	for i in range(_kept.size() - 1, -1, -1):
		if _sees(character, _kept[i][0], BodyHeights.DUCK):
			_flee(character, _kept[i][0])
			return
	_kept.clear()


## The kept noises but those of the place `from`.
func _apart_from(from: Vector2) -> Array:
	return _kept.filter(
		func(noise: Array) -> bool: return from.distance_to(noise[0]) > SAME_PLACE,
	)


## Where a hit going `way` is taken to have come from.
func _back_along(character: Node2D, way: Vector2) -> Vector2:
	var here := character.global_position
	var far := here - way * CivilianFlightTuning.hit_back
	var eye := BodyHeights.eye(BodyHeights.STAND)
	var met := SightRay.hit(
		TwinSpace.space_of(character), PlanSpace.lift(here, eye), PlanSpace.lift(far, eye),
	)
	return far if met.is_empty() else PlanSpace.plan_of(met["position"]) + way * 4.0


## Whether a standing eye at `from` sees the body in `posture` where it is ("": as it is).
func _sees(character: Node2D, from: Vector2, posture := &"") -> bool:
	return SightRay.sees(
		TwinSpace.space_of(character),
		PlanSpace.lift(from, BodyHeights.eye(BodyHeights.STAND)),
		character.global_position,
		BodyHeights.sight_points(
			character.posture.pose() if posture == &"" else posture),
	)


## Start a flight from `from`.
func _flee(character: Node2D, from: Vector2) -> void:
	_left = source if state in [State.SEARCHING, State.RUNNING, State.STRAIGHT] else Vector2.INF
	drop(character)
	_retry = 0.0
	source = from
	_kept = _apart_from(from)
	_age = 0.0
	_settled = false
	state = State.SEARCHING
	_search = Search.new(character, _ground, _spots, from)
	Search.begin(_search)


## Stand where it is until its search is done, then set off.
func _await_search(character: Node2D) -> void:
	character.movement.aim_point = source
	Search.serve()
	if not _search.done:
		return
	var found: Dictionary = _search.found
	_search = null
	if found.is_empty():
		_go_straight(character)
		return
	# A way routed afresh keeps the rule the one chosen did.
	var began := character.global_position
	var fled := source
	var house := _ground.house
	_dash.start(
		character,
		found["route"],
		func(way: PackedVector2Array) -> bool: return Search.keeps_off(way, fled, began, house),
	)
	state = State.RUNNING


## Set off straight away from the source.
func _go_straight(character: Node2D) -> void:
	var here := character.global_position
	_straight = [here, here, 0.0, 0]
	state = State.STRAIGHT


## Run to the spot. One it cannot get to: it hides where it is if out of sight, else runs straight
## away.
func _run(character: Node2D, delta: float) -> void:
	_dash.move(character, delta)
	if _dash.done:
		_arrive(character)
	elif _dash.failed:
		if _sees(character, source):
			_spots.release(character.get_instance_id())
			_go_straight(character)
		else:
			_arrive(character)


## No spot to be had: away from the source, bending round what holds it up, until it has run far
## enough or there is no way on.
func _run_straight(character: Node2D, delta: float, walk: RefCounted) -> void:
	var here := character.global_position
	_straight[2] += delta
	if here.distance_to(_straight[1]) > CRAWL:
		_straight[1] = here
		_straight[2] = 0.0
	elif _straight[2] >= STALL:
		_straight[2] = 0.0
		_straight[3] += 1
	var away := source.direction_to(here)
	if away == Vector2.ZERO:
		away = -character.facing
	while (_straight[3] < BENDS.size()
			and _barred(character, away.rotated(BENDS[_straight[3]]), walk)):
		_straight[3] += 1
	if (_straight[3] >= BENDS.size()
			or here.distance_to(_straight[0]) >= CivilianFlightTuning.straight_run):
		_arrive(character)
		return
	var way := away.rotated(BENDS[_straight[3]])
	character.movement.move_input = way
	character.movement.aim_point = here + way * 100.0


## Whether the step `way` of `character` goes into the house, off the district or against a stopped
## vehicle (`walk` reads those).
func _barred(character: Node2D, way: Vector2, walk: RefCounted) -> bool:
	var here := character.global_position
	var ahead := here + way * AHEAD
	var house := _ground.house
	var bounds := _ground.bounds
	return ((house.has_point(ahead) and not house.has_point(here))
			or (bounds.has_area() and bounds.has_point(here) and not bounds.has_point(ahead))
			or walk.vehicle_ahead(character, ahead))


## Crouched and still, watching where it came from, until the quiet spell is over and it can set
## off (`_set_off`).
func _hide(character: Node2D, delta: float, walk: RefCounted) -> void:
	var quiet := _quiet >= CivilianFlightTuning.quiet_time
	if quiet and _set_off(character, delta, walk):
		return
	character.posture.set_stance(&"crouch")
	if not quiet:
		character.movement.aim_point = source


## Stand and be done with hiding: calm outdoors, indoors out by the way `walk` gives. False while
## there is none, or no room to stand; indoors it asks again no sooner than `RETRY`.
func _set_off(character: Node2D, delta: float, walk: RefCounted) -> bool:
	var out := PackedVector2Array()
	var indoors: bool = walk.is_indoors(character.global_position)
	if indoors:
		_retry -= delta
		if _retry > 0.0 or not walk.may_ask(character):
			return false
		_retry = RETRY
		out = walk.way_out(character)
		if out.is_empty():
			return false
	if not character.posture.set_stance(&"stand"):
		return false
	_spots.release(character.get_instance_id())
	if not indoors:
		state = State.CALM
		return true
	# It walks out by the doors; the calm walk takes it from the sidewalk.
	var map := NavWorld.map_of(character)
	var goal := out[out.size() - 1]
	_dash.start(
		character,
		out,
		func(way: PackedVector2Array) -> bool: return WayOut.gets_there(map, way, goal),
	)
	state = State.LEAVING
	return true


## Walk out of the building, at its own pace. One that is not out at the end of it, or gets no
## further, hides where it is, takes that spot and tries again in a while.
func _leave(character: Node2D, delta: float, walk: RefCounted) -> void:
	character.posture.set_stance(&"stand")
	_dash.move(character, delta)
	character.movement.move_input *= walk.pace()
	if not (_dash.done or _dash.failed):
		return
	if walk.is_indoors(character.global_position):
		_retry = RETRY
		_spots.take(character.get_instance_id(), character.global_position)
		state = State.HIDING
	else:
		state = State.CALM
