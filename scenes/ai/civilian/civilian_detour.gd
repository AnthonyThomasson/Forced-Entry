extends RefCounted
## AI domain: a civilian's straight way round stopped vehicles, taken off the walkway graph
## (docs/civilians.md): from corner to corner of their boxes. All static.

const Lane := preload("res://scenes/ai/civilian/civilian_lane.gd")
## A corner it goes round by stands this far (px) past what it keeps off a vehicle.
const PAST := 2.0
## A point of an edge to make for is looked for in steps this long (px).
const STEP := 16.0


## The shortest way from `from` to `to` that crosses none of the vehicles `cars` (world outlines),
## by legs `allows` (`func(a, b) -> bool`) passes round their corners; `[to]` when the straight walk
## is clear, empty when there is no way. The points after `from`. Only the vehicles near the
## straight line are looked at.
static func way(
	from: Vector2,
	to: Vector2,
	cars: Array[PackedVector2Array],
	allows: Callable,
) -> PackedVector2Array:
	var near := _near(from, to, cars)
	var walls := Lane.walls(from, near, Lane.CLEAR + Lane.ROUND_SPARE)
	if not _barred(from, to, walls):
		return PackedVector2Array([to])
	var points := PackedVector2Array([from, to])
	for car: PackedVector2Array in near:
		points.append_array(Lane.grown(car, Lane.CLEAR + Lane.ROUND_SPARE + PAST))
	return _shortest(points, walls, allows)


## `on`, or the nearest point to it of the edge from `a` to `b` that stands off every one of `cars`;
## INF when none does.
static func clear_point(
	a: Vector2,
	b: Vector2,
	on: Vector2,
	cars: Array[PackedVector2Array],
) -> Vector2:
	var keep := Lane.CLEAR + Lane.ROUND_SPARE + PAST
	var kept: Array = _near(a, b, cars).map(
		func(car: PackedVector2Array) -> PackedVector2Array: return Lane.grown(car, keep))
	var covered := func(point: Vector2) -> bool:
		return kept.any(
			func(car: PackedVector2Array) -> bool:
				return Geometry2D.is_point_in_polygon(point, car))
	if not covered.call(on):
		return on
	var along := a.direction_to(b)
	for k in range(1, ceili(a.distance_to(b) / STEP) + 1):
		for side: float in [1.0, -1.0]:
			var point := Geometry2D.get_closest_point_to_segment(on + along * side * k * STEP, a, b)
			if not covered.call(point):
				return point
	return Vector2.INF


## Whether the step from `from` to `to` goes against any of the vehicles `cars` (world outlines).
static func blocked(from: Vector2, to: Vector2, cars: Array[PackedVector2Array]) -> bool:
	var keep := Lane.CLEAR + Lane.ROUND_SPARE
	return _barred(from, to, Lane.walls(from, _near(from, to, cars), keep))


## Whether the way through the points `path` enters `outline`.
static func meets(path: PackedVector2Array, outline: PackedVector2Array) -> bool:
	for i in range(1, path.size()):
		if Lane.crosses(path[i - 1], path[i], outline):
			return true
	return false


## The corners of `rect`, as an outline.
static func corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y),
	])


## The vehicles of `cars` within a detour's reach of the line from `a` to `b`.
static func _near(a: Vector2, b: Vector2, cars: Array[PackedVector2Array]) -> Array:
	var span := Rect2(a, Vector2.ZERO).expand(b).grow(CivilianTuning.vehicle_out)
	return cars.filter(
		func(car: PackedVector2Array) -> bool: return span.intersects(Lane.box(car)))


## Whether the segment from `a` to `b` enters any of `walls`.
static func _barred(a: Vector2, b: Vector2, walls: Array[PackedVector2Array]) -> bool:
	return walls.any(
		func(wall: PackedVector2Array) -> bool: return Lane.crosses(a, b, wall))


## Whether a leg from `a` to `b` crosses none of `walls` and `allows` passes it.
static func _passes(
	a: Vector2,
	b: Vector2,
	walls: Array[PackedVector2Array],
	allows: Callable,
) -> bool:
	return not _barred(a, b, walls) and allows.call(a, b)


## The shortest way from `points[0]` to `points[1]` by way of the others, no leg of it across
## `walls` or failing `allows`: the points after the first, empty when there is none.
static func _shortest(
	points: PackedVector2Array,
	walls: Array[PackedVector2Array],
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
			if through < far[i] and _passes(points[at], points[i], walls, allows):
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
