extends RefCounted
## AI domain: where a civilian walks along one edge of its walkway (docs/civilians.md): on the
## edge's line, and round what is solid on it by the nearest clear lane within its stray of the
## line, so its centre never leaves the sidewalk. Reads the solids' footprints it is handed.

## What the body's centre keeps off a solid's footprint past the footprint's own margin (px,
## `NavBuilder.OBSTACLE_MARGIN`): with it, a body's radius less a hair, so a walkway line that
## just grazes a tower's podium counts as open.
const CLEAR := 7.5
## A detour leaves the line, and is back on it, this far (px) before and past what it rounds.
const LEAD := 40.0
## What stands this far (px) before or past a detour also shuts the lanes it takes up.
const BESIDE := 20.0
## A lane runs this far (px) off what bounds it.
const SLIP := 0.5

## How far (px) off the line it may go.
var stray := 0.0
## Whether the last `way` met something with no clear lane past it.
var sealed := false
## The edge's start, its way, the way across it and its length.
var _from := Vector2.ZERO
var _along := Vector2.RIGHT
var _across := Vector2.DOWN
var _length := 0.0
## The solids in reach of the edge, grown by `CLEAR`, as rects of the edge's own frame (x along it,
## y across).
var _near: Array[Rect2] = []


## Take the edge from `a` to `b`, `reach` px of stray either side, among `solids` (world rects).
func lay(a: Vector2, b: Vector2, reach: float, solids: Array) -> void:
	stray = reach
	_from = a
	_along = a.direction_to(b)
	_across = _along.orthogonal()
	_length = a.distance_to(b)
	_near = []
	var corridor := Rect2(-LEAD, -reach, _length + LEAD * 2.0, reach * 2.0)
	for solid: Rect2 in solids:
		var local := Rect2(_local(solid.position), Vector2.ZERO).expand(_local(solid.end))
		local = local.grow(CLEAR)
		if local.intersects(corridor):
			_near.append(local)
	_near.sort_custom(func(x: Rect2, y: Rect2) -> bool: return x.position.x < y.position.x)


## The way of the edge, from its start to its end.
func along() -> Vector2:
	return _along


## Whether a body's centre at `point` is within the stray of the line and clear of every solid.
func is_clear_at(point: Vector2) -> bool:
	var at := _local(point)
	return absf(at.y) <= stray and not _near.any(
		func(solid: Rect2) -> bool: return solid.has_point(at),
	)


## The way from `here` to the edge's end, round the solids on its line.
func way(here: Vector2) -> PackedVector2Array:
	var done := _local(here).x
	var out := PackedVector2Array()
	sealed = false
	for solid in _near:
		if not _on_line(solid) or solid.end.x <= done:
			continue
		var span := _span(solid)
		var lane := _lane(span)
		if span.x - LEAD > done:
			out.append(_world(span.x - LEAD, 0.0))
		out.append(_world(maxf(span.x, done), lane))
		out.append(_world(span.y, lane))
		done = span.y + LEAD
		out.append(_world(minf(done, _length), 0.0))
	out.append(_world(_length, 0.0))
	return out


## `point` in the edge's frame.
func _local(point: Vector2) -> Vector2:
	return Vector2((point - _from).dot(_along), (point - _from).dot(_across))


## The world point `ahead` px along the edge and `aside` px across it.
func _world(ahead: float, aside: float) -> Vector2:
	return _from + _along * ahead + _across * aside


## Whether `solid` stands on the line itself.
func _on_line(solid: Rect2) -> bool:
	return solid.position.y < 0.0 and solid.end.y > 0.0


## The stretch of the edge (from, to) one detour rounds: `first` and every solid on the line close
## enough after it that the line is not rejoined between them.
func _span(first: Rect2) -> Vector2:
	var span := Vector2(first.position.x, first.end.x)
	for solid in _near:
		if _on_line(solid) and solid.end.x > span.x and solid.position.x < span.y + LEAD * 2.0:
			span.y = maxf(span.y, solid.end.x)
	return span


## How far across the line the detour over `span` runs: the clear lane nearest the line, or the
## line itself when none is (`sealed`: it will be blocked there, and turn back).
func _lane(span: Vector2) -> float:
	var shut := _near.filter(
		func(solid: Rect2) -> bool:
			return solid.end.x > span.x - BESIDE and solid.position.x < span.y + BESIDE,
	)
	var lanes: Array = [-stray, stray]
	for solid: Rect2 in shut:
		lanes.append_array([solid.position.y - SLIP, solid.end.y + SLIP])
	var best := INF
	for lane: float in lanes:
		var open := absf(lane) <= stray and not shut.any(
			func(solid: Rect2) -> bool: return lane > solid.position.y and lane < solid.end.y,
		)
		if open and absf(lane) < absf(best):
			best = lane
	sealed = sealed or best == INF
	return 0.0 if best == INF else best
