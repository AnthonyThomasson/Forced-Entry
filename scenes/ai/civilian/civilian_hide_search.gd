extends RefCounted
## AI domain: one fleeing civilian's search for a hiding spot (docs/civilians.md), a job worked a
## few units a physics frame from a pool every civilian shares (`serve`), first begun first served.
## Spots are tried nearest first. One qualifies when the source cannot see a body crouched there,
## its NavBuilder route is not too long, never comes nearer the source than the start and keeps out
## of the house, and it stays unseen with the doors of that route open. Of those, the least seen on
## the way wins, the length counted for a little (`CivilianFlightTuning.length_weight`).

const Spots := preload("res://scenes/ai/civilian/civilian_hide_spots.gd")
const Doors := preload("res://scenes/ai/civilian/civilian_doors.gd")
## Units of work: a ray, a navmesh snap, a route, setting the search up.
const RAY := 1
const SNAP := 3
const ROUTE := 12
const SETUP := 12
## A navmesh snap may move a spot this far (px; a room's, off its furniture, `ROOM_PULL`); past
## `MOVED` it is looked at again.
const PULL := 20.0
const ROOM_PULL := 56.0
const MOVED := 3.0
## A route may end this far (px) short of its spot, and come this much (px) nearer the source than
## the start (a corner rounded).
const REACH := 6.0
const SLACK := 4.0
## A body is hidden only when this far (px) either side of it is too.
const SHOULDER := 9.0

## The searches waiting, the physics frame served, and the units spent in it.
static var _queue: Array = []
static var _frame := -1
static var _spent := 0

## Whether it has finished, and the answer: `{ spot, route }`, {} when no spot qualifies. The
## spot of an answer is taken for the body (`civilian_hide_spots.gd`).
var done := false
var found := {}
## What is searched for: `{ body, ground, spots, source, from, map }`.
var _ask := {}
## The spots in reach, as `Vector2(straight distance, index)`, nearest first, and the next one.
var _order := PackedVector2Array()
var _next := -1
## The best score so far, and how many spots have qualified.
var _best := INF
var _qualified := 0


## Search for `body` (a character) fleeing `source` over `ground`, whose hide spots are `spots`.
func _init(body: Node2D, ground: CivilianGround, spots: Spots, source: Vector2) -> void:
	_ask = {
		"body": weakref(body), "ground": ground, "spots": spots, "source": source,
		"from": body.global_position, "map": NavWorld.map_of(body),
	}


## Queue `search`.
static func begin(search: RefCounted) -> void:
	_queue.append(search)


## Give this physics frame's units to the searches waiting. Safe to call at every ask: what is
## spent in a frame stays spent.
static func serve() -> void:
	var frame := Engine.get_physics_frames()
	if frame != _frame:
		_frame = frame
		_spent = 0
	while _spent < CivilianFlightTuning.units_per_frame and not _queue.is_empty():
		var search: RefCounted = _queue[0]
		if not search.done:
			_spent += search.step(CivilianFlightTuning.units_per_frame - _spent)
		if not search.done:
			return
		_queue.pop_front()


## Drop it: nobody wants the answer.
func cancel() -> void:
	done = true
	_queue.erase(self)


## Work spots until `units` are spent or it is done; returns the units spent (a spot in hand runs
## to its end).
func step(units: int) -> int:
	var body := (_ask["body"] as WeakRef).get_ref() as Node2D
	if body == null or not body.is_inside_tree() or body.health.is_dead:
		done = true
		return 0
	if not NavBuilder.ready(_ask["map"]):
		return units
	var spent := 0
	if _next < 0:
		_set_up()
		spent = SETUP
	while not done and spent < units:
		spent += _try_next(body)
	return spent


## Put the spots in reach in order.
func _set_up() -> void:
	var spots: Spots = _ask["spots"]
	var at: PackedVector2Array = spots.of(_ask["ground"])["at"]
	var from: Vector2 = _ask["from"]
	var source: Vector2 = _ask["source"]
	var least := from.distance_squared_to(source)
	for i in at.size():
		var far := from.distance_to(at[i])
		if far <= CivilianFlightTuning.search_radius and at[i].distance_squared_to(source) >= least:
			_order.append(Vector2(far, i))
	_order.sort()
	_next = 0


## Try the next spot; returns the units it cost.
func _try_next(body: Node2D) -> int:
	if (_next >= _order.size()
			or _qualified >= CivilianFlightTuning.enough
			or _order[_next].x * CivilianFlightTuning.length_weight >= _best):
		done = true
		# Taken at once: the next search in the queue may run before this civilian's turn.
		if not found.is_empty():
			(_ask["spots"] as Spots).take(body.get_instance_id(), found["spot"])
		return 0
	var index := int(_order[_next].y)
	_next += 1
	var spots: Spots = _ask["spots"]
	var made := spots.of(_ask["ground"])
	var at: Vector2 = made["at"][index]
	var room: Rect2 = made["rooms"][index]
	if not _unseen(body, at, []):
		return RAY
	var on_map := NavBuilder.snap(_ask["map"], at)
	var cost := RAY * 7 + SNAP
	if (on_map.distance_to(at) > (ROOM_PULL if room.has_area() else PULL)
			or (room.has_area() and not room.has_point(on_map))
			or on_map.distance_to(_ask["source"]) < (_ask["from"] as Vector2).distance_to(
				_ask["source"])
			or (on_map.distance_to(at) > MOVED and not _unseen(body, on_map, []))
			# What a civilian takes is the point on the map, not the spot asked for.
			or spots.taken_by_another(body.get_instance_id(), on_map)):
		return cost
	return cost + _try_route(body, on_map)


## Route to `spot` and weigh it; returns the units it cost.
func _try_route(body: Node2D, spot: Vector2) -> int:
	var route := NavBuilder.route(_ask["map"], _ask["from"], spot)
	var length := NavBuilder.path_length(route)
	if (route[route.size() - 1].distance_to(spot) > REACH
			or length > CivilianFlightTuning.route_cap
			or not keeps_off(
				route, _ask["source"], _ask["from"], (_ask["ground"] as CivilianGround).house)):
		return ROUTE
	var cost := ROUTE
	var shut := Doors.shut_on(body, route)
	if not shut.is_empty():
		var open: Array = []
		for door: Node2D in shut:
			open.append_array(SightRay.exclude_of(door))
		cost += RAY * 7
		if not _unseen(body, spot, open):
			return cost
	var seen := _exposure(body, route)
	cost += int(seen.y) * RAY
	_qualified += 1
	var score := seen.x + length * CivilianFlightTuning.length_weight
	if score < _best:
		_best = score
		found = { "spot": spot, "route": route }
	return cost


## Whether `route` keeps the rule of a flight from `source` begun at `began`: never nearer
## `source` than `began` is, and never into the rect `house` (but to leave it).
static func keeps_off(
	route: PackedVector2Array,
	source: Vector2,
	began: Vector2,
	house: Rect2,
) -> bool:
	var least := began.distance_to(source) - SLACK
	var outside := not house.has_point(began)
	for i in range(1, route.size()):
		var near := Geometry2D.get_closest_point_to_segment(source, route[i - 1], route[i])
		if near.distance_to(source) < least:
			return false
		if outside and _meets(route[i - 1], route[i], house):
			return false
		outside = outside or not house.has_point(route[i])
	return true


## Whether the segment `a` to `b` goes into `rect`.
static func _meets(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	if not rect.has_area():
		return false
	if rect.has_point(a) or rect.has_point(b):
		return true
	var corners := [
		rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y),
	]
	return range(4).any(
		func(k: int) -> bool:
			return Geometry2D.segment_intersects_segment(
				a, b, corners[k], corners[(k + 1) % 4]) != null,
	)


## Whether the source's eye sees nothing of a body crouched at `at`, nor `SHOULDER` px either side
## of it, looking past the twins `open`.
func _unseen(body: Node2D, at: Vector2, open: Array) -> bool:
	var source: Vector2 = _ask["source"]
	var space := TwinSpace.space_of(body)
	var eye := PlanSpace.lift(source, BodyHeights.eye(BodyHeights.STAND))
	var heights := BodyHeights.sight_points(BodyHeights.DUCK)
	var side := source.direction_to(at).orthogonal() * SHOULDER
	for point: Vector2 in [at, at + side, at - side]:
		if SightRay.sees(space, eye, point, heights, open):
			return false
	return true


## `Vector2(px of `route` the source sees a running body on, looks taken)`.
func _exposure(body: Node2D, route: PackedVector2Array) -> Vector2:
	var space := TwinSpace.space_of(body)
	var eye := PlanSpace.lift(_ask["source"], BodyHeights.eye(BodyHeights.STAND))
	var chest := BodyHeights.sight_points(BodyHeights.STAND)[1]
	var every := CivilianFlightTuning.exposure_step
	var seen := 0
	var looks := 0
	var along := every * 0.5
	for i in range(1, route.size()):
		var length := route[i - 1].distance_to(route[i])
		while along < length:
			var point := route[i - 1].move_toward(route[i], along)
			looks += 1
			if SightRay.hit(space, eye, PlanSpace.lift(point, chest)).is_empty():
				seen += 1
			along += every
		along -= length
	return Vector2(seen * every, looks)
