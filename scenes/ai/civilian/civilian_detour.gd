extends RefCounted
## AI domain: the way a civilian takes straight back to its walkway (docs/civilians.md CV3, CV5,
## CV19). It is the straight line, unless something stands on it. A stopped vehicle it goes round
## by the corners of its outline, however far, and never walks into: with no way round, there is
## none. Something solid it goes round by the shortest way that enters nothing solid, no vehicle
## and no parking lot it keeps off, over the corners of what it meets, if that is no more than
## `LONGER` px longer than the way without it; with none, it goes that way all the same. An
## instance is one way back, taken up at one point: where on an edge it ends (`end_on`), the way
## there (`way`) and the lane a bend round another keeps to while it is walked (`lane`).

const Lane := preload("res://scenes/ai/civilian/civilian_lane.gd")
## A way round something solid is taken only when it is no more than this much (px) longer.
const LONGER := 200.0
## It gives a way round up once the ways it tried have met more rects than this: a solid piece or a
## lot is one, a tower up to two (its wall in the solids, its rooms in the buildings).
const MOST := 12
## A corner it goes round by stands this far (px) past what it keeps off the thing: one on the
## outline, or a hundredth of a px off it, counts as inside it (`Geometry2D.is_point_in_polygon`),
## which would shut every leg from it. One distance for vehicles and solid things.
const PAST := 2.0
## A point of an edge to make for is looked for in steps this long (px).
const STEP := 8.0
## The bounds across the lane of a stretch walked: unbounded.
const WIDTH := 1.0e5

## Where the way is taken up, on what ground, and the lots it keeps off.
var _from: Vector2
var _ground: CivilianGround
var _lots: Array
## The outlines of the stopped vehicles.
var _cars: Array[PackedVector2Array]
## `func(a, b) -> bool`: whether a straight leg goes through no building and across no lot it
## keeps off.
var _allows: Callable
## The lane of the stretch to point `_at` of the way.
var _lane := Lane.new()
var _at := -1


func _init(
	from: Vector2,
	ground: CivilianGround,
	off_lots: bool,
	cars: Array[PackedVector2Array],
	allows: Callable,
) -> void:
	_from = from
	_ground = ground
	_lots = ground.lots if off_lots else []
	_cars = cars
	_allows = allows


## Where the way back to the edge from `a` to `b` ends: `on`, its nearest point, or with something
## on that, the nearest point along it that nothing stands on and the straight walk reaches; with
## no such one, the nearest that no vehicle stands on; INF when vehicles cover it all.
func end_on(a: Vector2, b: Vector2, on: Vector2) -> Vector2:
	var keep := Lane.CLEAR + Lane.ROUND_SPARE + PAST
	var cars := _near(a, b).map(
		func(car: PackedVector2Array) -> PackedVector2Array: return Lane.grown(car, keep))
	# Only a piece by the edge can be on a point of it.
	var by := Rect2(a, Vector2.ZERO).expand(b).grow(Lane.CLEAR + 1.0)
	var solids := _ground.solids.filter(func(rect: Rect2) -> bool: return rect.intersects(by))
	var free := Vector2.INF
	for at in _along(a, b, on):
		if _on_one(at, cars):
			continue
		if _stands_clear(at, solids):
			return at
		if free == Vector2.INF:
			free = at
	return free


## The points to walk to `to`, the last of them `to`; empty when the vehicles leave no way.
func way(to: Vector2) -> PackedVector2Array:
	var cars := _near(_from, to)
	var margin := Lane.CLEAR + Lane.ROUND_SPARE
	var walls := Lane.walls([_from, to], cars, margin)
	var corners := PackedVector2Array()
	for car: PackedVector2Array in cars:
		corners.append_array(Lane.grown(car, margin + PAST))
	# Round the vehicles alone: what a way round all is measured against.
	var round_cars := PackedVector2Array([to])
	if _meet([], round_cars, walls):
		round_cars = _shortest(to, corners, walls, INF)
	if round_cars.is_empty():
		return round_cars
	var round_all := _round_solids(to, round_cars, corners, walls)
	return round_cars if round_all.is_empty() else round_all


## The stretch of `path` to its point `next` as a lane of no bounds among the pieces and vehicles
## by it, so a bend round another goes into none of them (a tower's wall apart) and onto no lot.
func lane(path: PackedVector2Array, next: int) -> RefCounted:
	if next != _at:
		_at = next
		var a := _from if next == 0 else path[next - 1]
		var by := Rect2(a, Vector2.ZERO).expand(path[next]).grow(CivilianTuning.berth * 2.0)
		var near := (_ground.solids + _lots).filter(
			func(rect: Rect2) -> bool:
				return rect.intersects(by) and not rect.has_point(a) and not _is_wall(rect),
		)
		_lane.lay(a, path[next], Vector2(-WIDTH, WIDTH), 0.0, near)
		_lane.block(_cars)
	return _lane


## The way to `to` round what is solid as well as the vehicles (`corners` and `walls` theirs), no
## more than `LONGER` px longer than `round_cars`, the way round those alone. Empty when nothing
## solid is on that way, or there is none such.
func _round_solids(
	to: Vector2,
	round_cars: PackedVector2Array,
	corners: PackedVector2Array,
	walls: Array[PackedVector2Array],
) -> PackedVector2Array:
	var longest := LONGER + _from.distance_to(round_cars[0])
	for i in range(1, round_cars.size()):
		longest += round_cars[i - 1].distance_to(round_cars[i])
	var solids := _kept_off(_ground.solids + _ground.buildings, to, longest)
	var met: Array[PackedVector2Array] = []
	if not _meet(met, round_cars, solids):
		return PackedVector2Array()
	var all := solids + _kept_off(_lots, to, longest)
	while met.size() <= MOST:
		var points := corners.duplicate()
		for wall in met:
			points.append_array(Lane.grown(wall, PAST))
		var round_all := _shortest(to, points, walls + met, longest)
		if round_all.is_empty() or not _meet(met, round_all, all):
			return round_all
	return PackedVector2Array()


## Of `rects`, those a way to `to` no longer than `longest` could reach, as what a body's centre
## keeps out of: grown by the lane's `CLEAR`, but not where that would hold either end; none of
## those that hold one as they are.
func _kept_off(rects: Array, to: Vector2, longest: float) -> Array[PackedVector2Array]:
	var reach := Rect2(_from, Vector2.ZERO).expand(to).grow(longest * 0.5)
	var near := rects.filter(func(rect: Rect2) -> bool: return rect.intersects(reach))
	return Lane.rect_walls([_from, to], near, Lane.CLEAR)


## Whether `point` is inside one of the vehicles' kept outlines `cars`.
func _on_one(point: Vector2, cars: Array) -> bool:
	return cars.any(
		func(car: PackedVector2Array) -> bool:
			return Geometry2D.is_point_in_polygon(point, car))


## The points of the edge from `a` to `b` to try, nearest `on` first: `on`, then every `STEP` px
## from it each way and the end itself, none twice.
static func _along(a: Vector2, b: Vector2, on: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array([on])
	for k in range(1, ceili(a.distance_to(b) / STEP) + 1):
		for end: Vector2 in [a, b]:
			if on.distance_to(end) > (k - 1) * STEP:
				out.append(on.move_toward(end, k * STEP))
	return out


## Whether none of `solids` is on `point` and the straight walk there goes where it may.
func _stands_clear(point: Vector2, solids: Array) -> bool:
	var at := PackedVector2Array([point])
	return (not solids.any(
			func(rect: Rect2) -> bool:
				return Lane.holds_any(Lane.corners(rect.grow(Lane.CLEAR)), at))
			and _allows.call(_from, point))


## Whether `rect` is the wall of a building: it goes round the whole of one.
func _is_wall(rect: Rect2) -> bool:
	return _ground.buildings.any(func(room: Rect2) -> bool: return rect.encloses(room))


## Whether a straight leg from `a` to `b` goes into none of `walls` and is allowed.
func _open_leg(a: Vector2, b: Vector2, walls: Array[PackedVector2Array]) -> bool:
	# The walls first: they are cheap, and `_allows` samples the leg.
	return (not walls.any(
			func(wall: PackedVector2Array) -> bool: return Lane.crosses(a, b, wall))
			and _allows.call(a, b))


## The vehicles within a detour's reach of the line from `a` to `b`.
func _near(a: Vector2, b: Vector2) -> Array:
	var span := Rect2(a, Vector2.ZERO).expand(b).grow(CivilianTuning.vehicle_out)
	return _cars.filter(
		func(car: PackedVector2Array) -> bool: return span.intersects(Lane.box(car)))


## Add to `met` each of `walls` the way `path` goes into. Whether any was added.
func _meet(
	met: Array[PackedVector2Array],
	path: PackedVector2Array,
	walls: Array[PackedVector2Array],
) -> bool:
	var had := met.size()
	var at := _from
	for point in path:
		for wall in walls:
			if Lane.crosses(at, point, wall) and not met.has(wall):
				met.append(wall)
		at = point
	return met.size() > had


## The shortest way to `to` over `corners` that goes into none of `walls`, is allowed and is no
## longer than `longest`: its points after the start; empty when there is none. A*.
func _shortest(
	to: Vector2,
	corners: PackedVector2Array,
	walls: Array[PackedVector2Array],
	longest: float,
) -> PackedVector2Array:
	var points := PackedVector2Array([_from, to])
	points.append_array(corners)
	# The length to each point, the point before it on the way there, and whether it is done with.
	var far := PackedFloat64Array()
	far.resize(points.size())
	far.fill(INF)
	far[0] = 0.0
	var via := PackedInt32Array()
	via.resize(points.size())
	var done := PackedByteArray()
	done.resize(points.size())
	while true:
		var at := _next(points, far, done, longest)
		if at < 0:
			return PackedVector2Array()
		if at == 1:
			break
		done[at] = 1
		for i in points.size():
			var length := far[at] + points[at].distance_to(points[i])
			if done[i] == 1 or length >= far[i] or length + points[i].distance_to(to) > longest:
				continue
			if _open_leg(points[at], points[i], walls):
				far[i] = length
				via[i] = at
	var out := PackedVector2Array()
	var back := 1
	while back != 0:
		out.insert(0, points[back])
		back = via[back]
	return out


## The point reached and not done with by which the second of `points` may be nearest, no further
## than `longest`; -1 for none.
static func _next(
	points: PackedVector2Array,
	far: PackedFloat64Array,
	done: PackedByteArray,
	longest: float,
) -> int:
	var at := -1
	var best := longest
	for i in points.size():
		if done[i] == 0 and far[i] < INF and far[i] + points[i].distance_to(points[1]) <= best:
			best = far[i] + points[i].distance_to(points[1])
			at = i
	return at
