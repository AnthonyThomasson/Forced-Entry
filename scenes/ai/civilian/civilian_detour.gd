extends RefCounted
## AI domain: a civilian's straight way round stopped vehicles, taken off the walkway graph
## (docs/civilians.md): from corner to corner of their boxes. All static.

const Lane := preload("res://scenes/ai/civilian/civilian_lane.gd")
## A corner it goes round by stands this far (px) past what it keeps off a vehicle.
const PAST := 2.0
## A point of an edge to make for is looked for in steps this long (px).
const STEP := 16.0


## The shortest way from `from` to `to` that crosses none of the vehicles `cars` (world rects), by
## legs `allows` (`func(a, b) -> bool`) passes round their corners; `[to]` when the straight walk is
## clear, empty when there is no way. The points after `from`.
static func way(
	from: Vector2,
	to: Vector2,
	cars: Array[Rect2],
	allows: Callable,
) -> PackedVector2Array:
	var boxes := _boxes(from, cars)
	if not _barred(from, to, boxes):
		return PackedVector2Array([to])
	var points := PackedVector2Array([from, to])
	for car in cars:
		var round_it := car.grow(Lane.CLEAR + Lane.SPARE + PAST)
		points.append_array(PackedVector2Array([
			round_it.position,
			Vector2(round_it.end.x, round_it.position.y),
			round_it.end,
			Vector2(round_it.position.x, round_it.end.y),
		]))
	return _shortest(points, boxes, allows)


## `on`, or the nearest point to it of the edge from `a` to `b` that stands off every one of `cars`;
## INF when none does.
static func clear_point(a: Vector2, b: Vector2, on: Vector2, cars: Array[Rect2]) -> Vector2:
	var keep := Lane.CLEAR + Lane.SPARE + PAST
	var covered := func(point: Vector2) -> bool:
		return cars.any(func(car: Rect2) -> bool: return car.grow(keep).has_point(point))
	if not covered.call(on):
		return on
	var along := a.direction_to(b)
	for k in range(1, ceili(a.distance_to(b) / STEP) + 1):
		for side: float in [1.0, -1.0]:
			var point := Geometry2D.get_closest_point_to_segment(on + along * side * k * STEP, a, b)
			if not covered.call(point):
				return point
	return Vector2.INF


## Whether the way through the points `path` enters `box`.
static func meets(path: PackedVector2Array, box: Rect2) -> bool:
	for i in range(1, path.size()):
		if _crosses(path[i - 1], path[i], box):
			return true
	return false


## What no leg may cross, seen from `from`: each of `cars` with what is kept off it, its bare box
## for one that stands within that margin, and nothing for one it stands within.
static func _boxes(from: Vector2, cars: Array[Rect2]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for car in cars:
		var kept := car.grow(Lane.CLEAR + Lane.SPARE)
		if not kept.has_point(from):
			out.append(kept)
		elif not car.has_point(from):
			out.append(car)
	return out


## Whether the segment from `a` to `b` enters any of `boxes`.
static func _barred(a: Vector2, b: Vector2, boxes: Array[Rect2]) -> bool:
	return boxes.any(func(box: Rect2) -> bool: return _crosses(a, b, box))


## Whether the segment from `a` to `b` enters `box`.
static func _crosses(a: Vector2, b: Vector2, box: Rect2) -> bool:
	if box.has_point(a) or box.has_point(b):
		return true
	var corners := PackedVector2Array([
		box.position, Vector2(box.end.x, box.position.y), box.end,
		Vector2(box.position.x, box.end.y),
	])
	for i in corners.size():
		var side: Vector2 = corners[(i + 1) % corners.size()]
		if Geometry2D.segment_intersects_segment(a, b, corners[i], side) != null:
			return true
	return false


## Whether a leg from `a` to `b` crosses none of `boxes` and `allows` passes it.
static func _passes(a: Vector2, b: Vector2, boxes: Array[Rect2], allows: Callable) -> bool:
	return not _barred(a, b, boxes) and allows.call(a, b)


## The shortest way from `points[0]` to `points[1]` by way of the others, no leg of it across
## `boxes` or failing `allows`: the points after the first, empty when there is none.
static func _shortest(
	points: PackedVector2Array,
	boxes: Array[Rect2],
	allows: Callable,
) -> PackedVector2Array:
	var far := PackedFloat32Array()
	far.resize(points.size())
	far.fill(INF)
	far[0] = 0.0
	var came := PackedInt32Array()
	came.resize(points.size())
	var open := range(points.size())
	while not open.is_empty():
		var at: int = open[0]
		for i: int in open:
			if far[i] < far[at]:
				at = i
		if far[at] == INF or at == 1:
			break
		open.erase(at)
		for i: int in open:
			var through := far[at] + points[at].distance_to(points[i])
			if through < far[i] and _passes(points[at], points[i], boxes, allows):
				far[i] = through
				came[i] = at
	var out := PackedVector2Array()
	if far[1] == INF:
		return out
	var step := 1
	while step != 0:
		out.append(points[step])
		step = came[step]
	out.reverse()
	return out
