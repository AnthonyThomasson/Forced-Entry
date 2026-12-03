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
## What is taken off the room measured round a clear place (px), against rounding.
const SLIP := 0.01

## The physics frame a civilian last asked for a route in.
static var _routed_on := -1

## Where it has been, oldest first.
var _trail := PackedVector2Array()
## The ways out asked for since it was last clearly outdoors.
var _tries := 0
## Where it was last measured clear of every building, and how far (px) from there it stays so:
## `note` is asked every physics frame of every civilian, most of them well out in the street.
var _clear_at := Vector2.INF
var _clear_by := 0.0


## Whether this physics frame's one route is still to be asked.
static func slot_free() -> bool:
	return _routed_on != Engine.get_physics_frames()


## Whether `route`, asked of `map` to `goal`, ends there rather than short of it.
static func gets_there(map: RID, route: PackedVector2Array, goal: Vector2) -> bool:
	return route[route.size() - 1].distance_to(NavBuilder.snap(map, goal)) <= REACH


## It stands at `here`, among `buildings` (rects, the same ones on every call).
func note(here: Vector2, buildings: Array) -> void:
	if here.distance_to(_clear_at) < _clear_by or _measure_clear(here, buildings):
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


## Whether `here` is further than `CLEAR` from every one of `buildings`, and if so how far it can
## go from here and still be.
func _measure_clear(here: Vector2, buildings: Array) -> bool:
	var room := INF
	for body: Rect2 in buildings:
		var grown := body.grow(CLEAR)
		if grown.has_point(here):
			return false
		room = minf(room, here.distance_to(here.clamp(grown.position, grown.end)))
	_clear_at = here
	_clear_by = room - SLIP
	return true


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
