extends RefCounted
## AI domain: where a civilian walks along one edge of its walkway (docs/civilians.md): the way
## nearest the offset it keeps to that never brings its body against anything solid and never takes
## its centre past the bounds either side of the edge's line. The edge is cut across where each
## solid begins and ends, so every stretch between two cuts has open intervals that are the same
## all along it: a way that steps from interval to overlapping interval is clear all the way.

## What the body's centre keeps off a solid's footprint past the footprint's own margin (px,
## `NavBuilder.OBSTACLE_MARGIN`): with it, a body's radius and a px of air. A body touching a
## solid it walks beside is slowed to a crawl by it.
const CLEAR := 9.0
## What it keeps off a stopped vehicle past that, walking by it and going round it: its feet swing
## out past its body, a vehicle they brush rolls and is then no obstacle, and going round, it turns
## toward the vehicle's corners. Walking by takes little, so a vehicle at the curb moves no one.
const SPARE := 3.0
const ROUND_SPARE := 9.0
## It takes this far (px) along the edge to move across to its offset and back.
const LEAD := 40.0
## A way keeps this far (px) inside an open interval.
const SLIP := 0.25
## One standing this far (px) short of where a way opens is only in the margin round something, not
## shut off by it.
const PINCH := 12.0
## What a px of the way spent off the kept offset costs, against a px moved across.
const OFF_COST := 0.02

## Whether the last `way` met something with no way past it.
var sealed := false
## How far (px) on from where it stands the last `way` gets before what seals it.
var got := 0.0
## How far across the line it may go (x the least, y the most) and the offset it keeps to.
var _bounds := Vector2.ZERO
var _keep := 0.0
## The edge's start, its way, the way across it and its length.
var _from := Vector2.ZERO
var _along := Vector2.RIGHT
var _across := Vector2.DOWN
var _length := 0.0
## The solids in reach of the edge, grown by `CLEAR`, as rects of the edge's own frame (x along it,
## y across, toward `along.orthogonal()`).
var _near: Array[Rect2] = []
## The outlines of the stopped vehicles in reach (`block`), in the edge's frame.
var _cars: Array[PackedVector2Array] = []


## Take the edge from `a` to `b`, kept between `bounds` across it and `keep` of it where open, among
## `solids` (world rects).
func lay(a: Vector2, b: Vector2, bounds: Vector2, keep: float, solids: Array) -> void:
	_bounds = bounds
	_keep = keep
	_from = a
	_along = a.direction_to(b)
	_across = _along.orthogonal()
	_length = a.distance_to(b)
	_near = []
	_cars = []
	var corridor := Rect2(-LEAD, bounds.x, _length + LEAD * 2.0, bounds.y - bounds.x)
	for solid: Rect2 in solids:
		var local := _framed(solid)
		if local.intersects(corridor):
			_near.append(local)


## Keep the edge laid clear of the stopped vehicles `cars` (world outlines) too, each swept as its
## box. With one in reach the way starts from where it stands, behind the edge's start too, and ends
## beside one standing on the edge's end.
func block(cars: Array, spare := SPARE) -> void:
	var corridor := _corridor()
	for car: PackedVector2Array in cars:
		var local := _framed(box(car).grow(spare))
		if local.intersects(corridor):
			_near.append(local)
			var body := PackedVector2Array()
			for point in car:
				body.append(_local(point))
			_cars.append(body)


## The world box round all that `block` keeps clear: a vehicle whose box in the edge's frame stays
## out of it is none of this lane's.
func reach() -> Rect2:
	var corridor := _corridor().grow(CLEAR)
	var out := Rect2(_world(corridor.position), Vector2.ZERO)
	for corner: Vector2 in [
		Vector2(corridor.end.x, corridor.position.y),
		Vector2(corridor.position.x, corridor.end.y),
		corridor.end,
	]:
		out = out.expand(_world(corner))
	return out


## The way of the edge, from its start to its end.
func along() -> Vector2:
	return _along


## Whether `point` is on the edge: within the bounds across it, solids aside, and no further than
## `stray` before its start or past its end.
func holds(point: Vector2) -> bool:
	var at := _local(point)
	var over := CivilianTuning.stray
	return (at.y >= _bounds.x and at.y <= _bounds.y
			and at.x >= -over and at.x <= _length + over)


## Whether a body's centre at `point` is within the bounds and clear of every solid.
func is_clear_at(point: Vector2) -> bool:
	var at := _local(point)
	return at.y >= _bounds.x and at.y <= _bounds.y and not _near.any(
		func(solid: Rect2) -> bool: return solid.has_point(at),
	)


## The way from `here` to the edge's end, which is its last point. Past something with no way by
## (`sealed`) it goes straight for the end, and so is stopped there. One standing in the margin of
## such a pinch walks out of it (`sealed` only when that is more than `PINCH` along).
func way(here: Vector2) -> PackedVector2Array:
	var start := _local(here)
	var cuts := _cuts(clampf(start.x, 0.0, _length) if _cars.is_empty() else minf(start.x, _length))
	var open: Array = []
	for k in cuts.size() - 1:
		open.append(_open_between(cuts[k], cuts[k + 1]))
	var from := cuts[0]
	while not open.is_empty() and (open[0] as Array).is_empty():
		open.remove_at(0)
		cuts.remove_at(0)
	sealed = cuts[0] - from > PINCH
	var chosen := _choose(open, cuts, start.y)
	got = 0.0 if sealed else cuts[chosen.size()] - from
	sealed = sealed or chosen.size() < open.size()
	var out := PackedVector2Array()
	for k in chosen.size():
		var cell: Vector2 = chosen[k]
		if k > 0:
			var last: Vector2 = chosen[k - 1]
			var both := Vector2(maxf(last.x, cell.x), minf(last.y, cell.y))
			_put(out, cuts[k], _nearest(both))
		var ramp := minf(LEAD, (cuts[k + 1] - cuts[k]) * 0.5)
		if k == 0:
			_step_out(out, start, Vector2(cuts[0] + ramp, _nearest(cell)))
		_put(out, cuts[k] + ramp, _nearest(cell))
		_put(out, cuts[k + 1] - ramp, _nearest(cell))
	# A stopped vehicle over the end, across every way there: it is as far as it goes.
	if chosen.is_empty() and not sealed and not _cars.is_empty():
		return PackedVector2Array([here])
	_put(out, _length, _end_offset(chosen))
	return out


## The box round `outline`.
static func box(outline: PackedVector2Array) -> Rect2:
	var out := Rect2(outline[0], Vector2.ZERO)
	for point in outline:
		out = out.expand(point)
	return out


## `outline` grown by `by` px all round, its corners kept sharp.
static func grown(outline: PackedVector2Array, by: float) -> PackedVector2Array:
	return Geometry2D.offset_polygon(outline, by, Geometry2D.JOIN_MITER)[0]


## What a walk with its ends at `ends` may not cross of what stands there (`outlines`): each with
## `margin` kept off it, its bare outline where that would hold an end, and nothing of one an end
## is in.
static func walls(
	ends: PackedVector2Array,
	outlines: Array,
	margin: float,
) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for outline: PackedVector2Array in outlines:
		_wall(out, ends, grown(outline, margin), outline)
	return out


## `walls` of the rects `rects`, grown by `Rect2.grow` as where a way ends is tested, not by the
## offset of an outline, which rounds: the two must agree on whether an end is held.
static func rect_walls(
	ends: PackedVector2Array,
	rects: Array,
	margin: float,
) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for rect: Rect2 in rects:
		_wall(out, ends, corners(rect.grow(margin)), corners(rect))
	return out


## The corners of `rect`, as an outline.
static func corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y),
	])


## Whether the way through the points `path` enters `outline`.
static func meets(path: PackedVector2Array, outline: PackedVector2Array) -> bool:
	for i in range(1, path.size()):
		if crosses(path[i - 1], path[i], outline):
			return true
	return false


## Whether `outline` holds any of `points`.
static func holds_any(outline: PackedVector2Array, points: PackedVector2Array) -> bool:
	for point in points:
		if Geometry2D.is_point_in_polygon(point, outline):
			return true
	return false


## Whether `rect` holds one of the points of the leg from `a` to `b`: its ends and points between
## them no more than `step` px apart. Only those by where the leg is over the rect are looked at.
static func sampled_in(a: Vector2, b: Vector2, rect: Rect2, step: float) -> bool:
	# The shares of the leg between which it is over the rect, grown for the rounding below.
	var over := rect.grow(1.0)
	var by := b - a
	var first := 0.0
	var last := 1.0
	for axis in 2:
		if by[axis] == 0.0:
			if a[axis] < over.position[axis] or a[axis] > over.end[axis]:
				return false
			continue
		var one := (over.position[axis] - a[axis]) / by[axis]
		var other := (over.end[axis] - a[axis]) / by[axis]
		first = maxf(first, minf(one, other))
		last = minf(last, maxf(one, other))
	if first > last:
		return false
	var steps := maxi(ceili(a.distance_to(b) / step), 1)
	for k in range(floori(first * steps), ceili(last * steps) + 1):
		if rect.has_point(a.lerp(b, float(k) / steps)):
			return true
	return false


## Add to `out` what a walk with its ends at `ends` may not cross of `bare`, kept off as `kept`.
static func _wall(
	out: Array[PackedVector2Array],
	ends: PackedVector2Array,
	kept: PackedVector2Array,
	bare: PackedVector2Array,
) -> void:
	if not holds_any(kept, ends):
		out.append(kept)
	elif not holds_any(bare, ends):
		out.append(bare)


## Whether the segment from `a` to `b` enters `outline`.
static func crosses(a: Vector2, b: Vector2, outline: PackedVector2Array) -> bool:
	if (Geometry2D.is_point_in_polygon(a, outline)
			or Geometry2D.is_point_in_polygon(b, outline)):
		return true
	for i in outline.size():
		var side: Vector2 = outline[(i + 1) % outline.size()]
		if Geometry2D.segment_intersects_segment(a, b, outline[i], side) != null:
			return true
	return false


## Where the straight walk from `start` to the way's first point `first` (both in the edge's frame)
## would cut a vehicle it stands beside, step out across to its offset first; where that too is into
## one (a slanted body), back along the edge to behind it, and across there.
func _step_out(out: PackedVector2Array, start: Vector2, first: Vector2) -> void:
	var bodies := walls([start], _cars, CLEAR)
	var into := func(to: Vector2) -> Array:
		return bodies.filter(
			func(body: PackedVector2Array) -> bool: return crosses(start, to, body))
	if into.call(first).is_empty():
		return
	var aside := Vector2(start.x, first.y)
	var cut_off: Array = into.call(aside)
	if cut_off.is_empty():
		_put(out, aside.x, aside.y)
		return
	var back := start.x
	for body: PackedVector2Array in cut_off:
		back = minf(back, box(body).position.x - ROUND_SPARE)
	_put(out, back, start.y)
	_put(out, back, first.y)


## The offset across the edge the way ends at: 0, or, for one that gets through with a stopped
## vehicle standing on the edge's end, the nearest by it of the last stretch's cell of `chosen`.
func _end_offset(chosen: Array[Vector2]) -> float:
	var end := Vector2(_length, 0.0)
	var covered := _near.any(func(solid: Rect2) -> bool: return solid.has_point(end))
	if sealed or chosen.is_empty() or _cars.is_empty() or not covered:
		return 0.0
	return _nearest(chosen.back())


## The box of the world rect `solid` in the edge's frame, grown by `CLEAR`.
func _framed(solid: Rect2) -> Rect2:
	# Every corner: the two opposite ones span the rect only along an axis-aligned edge.
	var local := Rect2(_local(solid.position), Vector2.ZERO)
	for corner: Vector2 in [
		Vector2(solid.end.x, solid.position.y),
		Vector2(solid.position.x, solid.end.y),
		solid.end,
	]:
		local = local.expand(_local(corner))
	return local.grow(CLEAR)


## What of the edge's frame a stopped vehicle is weighed against: the bounds, from where one beside
## the start may stand back to `LEAD` past the end.
func _corridor() -> Rect2:
	var back := LEAD + maxf(absf(_bounds.x), absf(_bounds.y))
	return Rect2(-back, _bounds.x, _length + back + LEAD, _bounds.y - _bounds.x)


## `point` of the edge's frame in the world.
func _world(point: Vector2) -> Vector2:
	return _from + _along * point.x + _across * point.y


## `point` in the edge's frame.
func _local(point: Vector2) -> Vector2:
	return Vector2((point - _from).dot(_along), (point - _from).dot(_across))


## Add to `out` the point `ahead` px along the edge and `aside` px across it, unless `out` ends
## there already.
func _put(out: PackedVector2Array, ahead: float, aside: float) -> void:
	var point := _world(Vector2(ahead, aside))
	if out.is_empty() or out[out.size() - 1].distance_squared_to(point) > SLIP:
		out.append(point)


## The offset in the interval `open` nearest the one kept to.
func _nearest(open: Vector2) -> float:
	return clampf(_keep, open.x, open.y)


## Where the edge from `from` on is cut: its two ends and each start and end of a solid between.
func _cuts(from: float) -> PackedFloat32Array:
	var inner: Array = []
	for solid in _near:
		for cut: float in [solid.position.x, solid.end.x]:
			if cut > from and cut < _length:
				inner.append(cut)
	inner.sort()
	var out := PackedFloat32Array([from])
	for cut: float in inner:
		if cut - out[out.size() - 1] > SLIP:
			out.append(cut)
	out.append(_length)
	return out


## The intervals across the line open all the way from `a` to `b` along it.
func _open_between(a: float, b: float) -> Array[Vector2]:
	var open: Array[Vector2] = [_bounds]
	for solid in _near:
		if solid.position.x < b - SLIP and solid.end.x > a + SLIP:
			open = _without(open, solid.position.y - SLIP, solid.end.y + SLIP)
	return open


## The intervals `open` less the stretch from `low` to `high`.
func _without(open: Array[Vector2], low: float, high: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for span in open:
		if high <= span.x or low >= span.y:
			out.append(span)
			continue
		if low >= span.x:
			out.append(Vector2(span.x, low))
		if high <= span.y:
			out.append(Vector2(high, span.y))
	return out


## One interval of `open` for each stretch between `cuts`, each overlapping the one before, from
## `aside` across: the cheapest to walk (moving across, and staying off the kept offset). Shorter
## than `open` when nothing leads on: as far as one can get.
func _choose(open: Array, cuts: PackedFloat32Array, aside: float) -> Array[Vector2]:
	var reached: Array = []
	var last: Array = [{ "cell": Vector2(aside, aside), "cost": 0.0, "from": -1 }]
	for k in open.size():
		var next: Array = []
		for cell: Vector2 in open[k]:
			var step := _step_to(last, cell, k == 0)
			if step.is_empty():
				continue
			step["cost"] += absf(_nearest(cell) - _keep) * (cuts[k + 1] - cuts[k]) * OFF_COST
			next.append(step)
		if next.is_empty():
			break
		reached.append(next)
		last = next
	return _back_from(reached)


## The cheapest way into `cell` from the states `last` (`_choose`): `{ cell, cost, from }`, or {}
## when none overlaps it (the `first` stretch is open to wherever it stands).
func _step_to(last: Array, cell: Vector2, first: bool) -> Dictionary:
	var out := {}
	for i in last.size():
		var was: Vector2 = last[i]["cell"]
		if not first and minf(was.y, cell.y) < maxf(was.x, cell.x):
			continue
		var cost: float = last[i]["cost"] + absf(_nearest(cell) - _nearest_of(was, first))
		if out.is_empty() or cost < out["cost"]:
			out = { "cell": cell, "cost": cost, "from": i }
	return out


## The offset a way stands at in `was`: where it started, for the first stretch's.
func _nearest_of(was: Vector2, first: bool) -> float:
	return was.x if first else _nearest(was)


## The cells of the cheapest chain through the states `reached` (`_choose`), first to last.
func _back_from(reached: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if reached.is_empty():
		return out
	var ends: Array = reached[reached.size() - 1]
	var best := 0
	for i in ends.size():
		if ends[i]["cost"] < ends[best]["cost"]:
			best = i
	for k in range(reached.size() - 1, -1, -1):
		out.append(reached[k][best]["cell"])
		best = reached[k][best]["from"]
	out.reverse()
	return out
