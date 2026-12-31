extends RefCounted
## Shared reads for the stopped-vehicle navigation tests (not a test): whether the planning and the
## steering map have floor at a point, through the public queries (`NavBuilder.snap`).

## How far (px) the nearest floor is, at the least, from the middle of a carved vehicle: less than
## half a car's width (110), which its hole takes on both sides.
const CARVED_BY := 45.0
## Within this (px) of a point the map has floor there.
const ON_FLOOR := 4.0


## The planning map and the steering map of `t`'s world.
static func maps(t: TestContext) -> Array[RID]:
	var planning := NavWorld.map_of(t.world)
	return [planning, NavBuilder.steering_map(planning)]


## Whether neither map has floor at `point` or near it.
static func carved(t: TestContext, point: Vector2) -> bool:
	return maps(t).all(func(map: RID) -> bool: return _gap(map, point) > CARVED_BY)


## Whether both maps have floor at `point`.
static func open(t: TestContext, point: Vector2) -> bool:
	return maps(t).all(func(map: RID) -> bool: return _gap(map, point) < ON_FLOOR)


## How far (px) from `point` the map's nearest floor is; NAN while the map answers nothing.
static func _gap(map: RID, point: Vector2) -> float:
	return NavBuilder.snap(map, point).distance_to(point) if NavBuilder.ready(map) else NAN
