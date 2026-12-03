extends RefCounted
## AI domain: a civilian's way along a NavBuilder route (docs/civilians.md): point by point,
## opening a shut door across it (interface 24) from beside its latch and going through by the
## doorway's mouth, round an open leaf the map has not carved yet, bending right past whoever is
## just ahead, and routing afresh when it gets nowhere. `move` writes the character's
## `movement.move_input` and `aim_point`; running or walking is the caller's.

const Doors := preload("res://scenes/ai/civilian/civilian_doors.gd")
const Crowd := preload("res://scenes/ai/civilian/civilian_crowd.gd")
## How near (px) a point of the way counts as reached.
const ARRIVE := 5.0
## A shut door across the way is worked from this near (px) its doorway's middle, from this near
## its latch spot, and its mouth is passed this far (px) either side of it.
const DOOR_NEAR := 56.0
const SPOT_REACH := 16.0
const MOUTH := 28.0
## An open leaf in the way is gone round this far (px) off its free end.
const LEAF_CLEAR := 16.0
## Another this near (px) and within 60 degrees of straight ahead is bent past, by this (rad).
const CLOSE := 28.0
const BEND := 0.9
## How long (s) it walks to the latch spot before it works the door from where it is, and how long
## in all before it gives the door up.
const TO_LATCH := 1.0
const OPEN_WAIT := 3.0
## It gets nowhere when it covers under `CRAWL` px in `STALL` s; after `TRIES` of those it gives up.
const STALL := 0.6
const CRAWL := 10.0
const TRIES := 3

## Whether the way is walked, and whether it was given up.
var done := true
var failed := false
## The way, its next point, and the doors it crosses.
var _path := PackedVector2Array()
var _next := 0
var _doors: Array = []
## What a way routed afresh must pass (`PackedVector2Array -> bool`), if anything.
var _allows := Callable()
## The door being worked, and for how long (s).
var _door: Node2D
var _worked := 0.0
## Where it last made headway, the seconds since, and the times it got nowhere.
var _mark := Vector2.INF
var _still := 0.0
var _stalls := 0


## Walk `route` for `character`. A way it routes afresh when stuck must pass `allows`, when given:
## one that does not fails the dash.
func start(character: Node2D, route: PackedVector2Array, allows := Callable()) -> void:
	_allows = allows
	_stalls = 0
	failed = false
	_lay(character, route)


## One physics frame of the way.
func move(character: Node2D, delta: float) -> void:
	var here := character.global_position
	character.movement.move_input = Vector2.ZERO
	if done or failed:
		return
	if _door == null:
		_door = _door_ahead(here)
		_worked = 0.0
	if _door != null:
		_work_door(character, delta)
		return
	while _next < _path.size() and _reached(here):
		_next += 1
	if _next >= _path.size():
		done = true
		return
	_face(character, _path[_next])
	character.movement.move_input = _past_others(character, here.direction_to(_path[_next]))
	_watch_headway(character, delta)


## Take up `route`.
func _lay(character: Node2D, route: PackedVector2Array) -> void:
	_path = route
	_next = 0
	_door = null
	_mark = Vector2.INF
	done = false
	_doors = character.get_tree().get_nodes_in_group(&"doors").filter(
		func(door: Node2D) -> bool: return Doors.crossed_by(door, route),
	)


## Whether the next point is reached from `here`, or gone by.
func _reached(here: Vector2) -> bool:
	var point := _path[_next]
	return (here.distance_to(point) <= ARRIVE
			or (_next > 0 and (here - point).dot(point - _path[_next - 1]) > 0.0))


## The shut door near `here` that the way on crosses, or null.
func _door_ahead(here: Vector2) -> Node2D:
	var on := PackedVector2Array([here])
	on.append_array(_path.slice(_next, _next + 3))
	for door: Node2D in _doors:
		if (not Doors.is_open(door)
				and here.distance_to(door.leaf_pose(0.0).origin) <= DOOR_NEAR
				and Doors.crossed_by(door, on)):
			return door
	return null


## Work `_door`: to its latch side, face it and open it fully, then on through its doorway.
func _work_door(character: Node2D, delta: float) -> void:
	var here := character.global_position
	_worked += delta
	if Doors.is_open(_door):
		_through(here)
		return
	if _worked > OPEN_WAIT:
		failed = true
		return
	var middle: Vector2 = _door.leaf_pose(0.0).origin
	var spot: Vector2 = _door.latch_side_spot(here)
	var to := Vector2.INF
	if _worked < TO_LATCH and here.distance_to(spot) > SPOT_REACH:
		to = spot
	elif not character.use.doors.reaches(_door):
		to = _door.leaf_pose(_door.angle()).origin
	_face(character, middle)
	if to != Vector2.INF:
		character.movement.move_input = here.direction_to(to)
	else:
		character.use.doors.open_fully(_door)


## The door is open: go on by the middle of its doorway's mouth, either side.
func _through(here: Vector2) -> void:
	var middle: Vector2 = _door.leaf_pose(0.0).origin
	var into: Vector2 = _door.swing_into
	var side := 1.0 if (here - middle).dot(into) >= 0.0 else -1.0
	var on := PackedVector2Array([here])
	on.append_array(_path.slice(_next))
	var way := PackedVector2Array([middle + into * side * MOUTH, middle - into * side * MOUTH])
	for i in range(1, on.size()):
		if Doors.crossed_by(_door, on.slice(i - 1, i + 1)):
			for point in on.slice(i):
				if point.distance_to(middle) > MOUTH:
					way.append(point)
			if way.size() > 2:
				_round_leaf(_door, way[1], way, 2)
			_path = way
			_next = 0
			break
	_doors.erase(_door)
	_door = null


## `way` (a unit step), bent to the right while another living character is just ahead: two met
## head on each take their own right.
func _past_others(character: Node2D, way: Vector2) -> Vector2:
	var here := character.global_position
	for other: Node2D in Crowd.near(character, CLOSE):
		if (other != character
				and not other.health.is_dead
				and here.distance_squared_to(other.global_position) < CLOSE * CLOSE
				and way.dot(here.direction_to(other.global_position)) > 0.5):
			return way.rotated(BEND)
	return way


## When the leaf of `door`, as it stands, is on the way from `from` through `way` at point `at`:
## drop the points right against it and, where the way still crosses it, put the two points that
## take it round the leaf's free end first. Returns whether `way` changed.
static func _round_leaf(door: Node2D, from: Vector2, way: PackedVector2Array, at: int) -> bool:
	var pose: Transform2D = door.leaf_pose(door.angle())
	var half: Vector2 = pose.x * (door.leaf_size() as Vector2).x * 0.5
	var hinge := pose.origin - half
	var free := pose.origin + half
	if door.is_down() or from.distance_to(pose.origin) > DOOR_NEAR + half.length():
		return false
	var changed := false
	while at < way.size() - 1:
		var on := Geometry2D.get_closest_point_to_segment(way[at], hinge, free)
		if way[at].distance_to(on) >= LEAF_CLEAR:
			break
		way.remove_at(at)
		changed = true
	var tip := free + pose.x * LEAF_CLEAR * 0.5
	if Geometry2D.segment_intersects_segment(from, way[at], hinge, tip) == null:
		return changed
	var face := pose.y * (1.0 if (from - free).dot(pose.y) >= 0.0 else -1.0)
	var past := free + pose.x * LEAF_CLEAR
	way.insert(at, past - face * LEAF_CLEAR)
	way.insert(at, past + face * LEAF_CLEAR)
	return true


## Count the time it gets nowhere; route afresh to the way's end, or give up.
func _watch_headway(character: Node2D, delta: float) -> void:
	var here := character.global_position
	if _mark == Vector2.INF or here.distance_to(_mark) > CRAWL:
		_mark = here
		_still = 0.0
		return
	_still += delta
	if _still < STALL:
		return
	_stalls += 1
	if _stalls >= TRIES:
		failed = true
		return
	_mark = Vector2.INF
	_go_round(character)


## Round an open leaf in the way, else route afresh to the way's end.
func _go_round(character: Node2D) -> void:
	var here := character.global_position
	var rest := _path.slice(_next)
	for door: Node2D in character.get_tree().get_nodes_in_group(&"doors"):
		if _round_leaf(door, here, rest, 0):
			_path = rest
			_next = 0
			return
	var again := NavBuilder.route(NavWorld.map_of(character), here, _path[_path.size() - 1])
	if _allows.is_valid() and not _allows.call(again):
		failed = true
		return
	_lay(character, again)


## Look toward `point`.
func _face(character: Node2D, point: Vector2) -> void:
	var here := character.global_position
	if here.distance_squared_to(point) > 1.0:
		character.movement.aim_point = here + here.direction_to(point) * 100.0
