extends RefCounted
## AI domain: a civilian's way out of a building (docs/civilians.md CV12): the way it went in
## (breadcrumbs of where it has been since it was last clearly outdoors), and one NavBuilder route a
## physics frame among all civilians. A route is a way out only when it gets there: the map can seal
## a place the civilian walked into (the leaf of the door it opened is carved at its open stop), and
## then the way it came is the way back.

## Breadcrumbs are this far apart (px): less than parts two places with a wall or a leaf between.
const STEP := 12.0
## The way it went in starts afresh while it is further than this (px) from every building.
const CLEAR := 32.0
## A route gets there when it ends this near (px) where the map puts its goal.
const REACH := 6.0

## The physics frame a civilian last asked for a route in.
static var _routed_on := -1

## Where it has been, oldest first.
var _trail := PackedVector2Array()
## The ways out asked for since it was last clearly outdoors.
var _tries := 0


## Whether this physics frame's one route is still to be asked.
static func slot_free() -> bool:
	return _routed_on != Engine.get_physics_frames()


## Whether `route`, asked of `map` to `goal`, ends there rather than short of it.
static func gets_there(map: RID, route: PackedVector2Array, goal: Vector2) -> bool:
	return route[route.size() - 1].distance_to(NavBuilder.snap(map, goal)) <= REACH


## It stands at `here`, among `buildings` (rects).
func note(here: Vector2, buildings: Array) -> void:
	if not buildings.any(func(body: Rect2) -> bool: return body.grow(CLEAR).has_point(here)):
		_trail = PackedVector2Array([here])
		_tries = 0
		return
	if not _trail.is_empty() and here.distance_to(_trail[_trail.size() - 1]) < STEP:
		return
	# Back where it has been: what it walked since is no part of the way out.
	for i in _trail.size():
		if here.distance_to(_trail[i]) < STEP:
			_trail.resize(i + 1)
			return
	_trail.append(here)


## A way from `here` out of the `buildings` to `goal`, taking the frame's route: that route when it
## gets there, else back the way it came; every second ask the other first, the one before having
## been walked into something. Empty with neither.
func way(map: RID, here: Vector2, goal: Vector2, buildings: Array) -> PackedVector2Array:
	_routed_on = Engine.get_physics_frames()
	_tries += 1
	var route := NavBuilder.route(map, here, goal)
	if not gets_there(map, route, goal):
		route = PackedVector2Array()
	var back := _back(buildings)
	var first := route if _tries % 2 == 1 else back
	var other := back if _tries % 2 == 1 else route
	return other if first.is_empty() else first


## The way it came, from here back; empty when that began indoors.
func _back(buildings: Array) -> PackedVector2Array:
	if (_trail.is_empty()
			or buildings.any(func(body: Rect2) -> bool: return body.has_point(_trail[0]))):
		return PackedVector2Array()
	var out := _trail.duplicate()
	out.reverse()
	return out
