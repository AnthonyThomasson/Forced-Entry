extends RefCounted
## Parking bays for the vehicle tests (#295; not a test): a row of bays laid out from
## `WorldGenLotConfig.bay_sizes` the way a lot lays them (side by side, each one's back on a line
## through the row's top, its nose toward that line), and what a parked vehicle takes of one.
## `const Bays := preload("res://tests/_vehicle/bay_probe.gd")`. Tests may read the Vehicles'
## outline; World Generation never does (`docs/parking.md` P5).

## A vehicle nose-in to a bay laid by `row`: its front points up the screen (-y).
const NOSE_IN := -PI / 2.0
## The angles an angled lot's bays lie at (degrees from the aisle, `docs/parking.md` P23).
const ANGLES := [45, 60]


## The bays of `variants`, side by side from `left` with their backs on `top`: each bay's `Rect2`
## (across x, nose to tail y), the one rect `WorldGenLotConfig.bay_sizes[variant]` makes.
static func row(variants: Array, left: float, top: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var x := left
	for variant: String in variants:
		var size: Vector2 = WorldGenLotConfig.bay_sizes[variant]
		out.append(Rect2(x, top, size.x, size.y))
		x += size.x
	return out


## What of `bay` lies inside its painted lines: the lines are centred on its sides and back and
## the front is open.
static func inside_lines(bay: Rect2) -> Rect2:
	var half := WorldGenLotConfig.line_width * 0.5
	return Rect2(
		bay.position + Vector2(half, half),
		bay.size - Vector2(half * 2.0, half),
	)


## Vehicle `v`'s outline in world space (its collider's outline, turned and placed as it is).
static func hull(v: Node2D) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in VehicleConfig.outline_of(v.row):
		out.append(v.global_transform * p)
	return out


## How far (px) `point` is from the body of vehicle `v`, 0 within it.
static func gap(v: Node2D, point: Vector2) -> float:
	var body := hull(v)
	if Geometry2D.is_point_in_polygon(point, body):
		return 0.0
	var out := INF
	for i in body.size():
		var next: Vector2 = body[(i + 1) % body.size()]
		out = minf(
			out,
			Geometry2D.get_closest_point_to_segment(point, body[i], next).distance_to(point),
		)
	return out


## How far (px) vehicle `v` sticks out of `rect`: the largest overshoot of any outline point past
## any side, 0 when it lies wholly inside.
static func overshoot(v: Node2D, rect: Rect2) -> float:
	var worst := 0.0
	for p in hull(v):
		worst = maxf(worst, maxf(rect.position.x - p.x, p.x - rect.end.x))
		worst = maxf(worst, maxf(rect.position.y - p.y, p.y - rect.end.y))
	return worst


## The bounding box of `v`'s outline in world space.
static func box(v: Node2D) -> Rect2:
	var points := hull(v)
	var out := Rect2(points[0], Vector2.ZERO)
	for p in points:
		out = out.expand(p)
	return out


## The bays of `variants` of an angled lot laid side by side along its aisle (+x) from `origin`
## (their backs on the line through it, the bays toward +y, noses leaning toward +x), each one's
## four world corners as `DistrictLots.bay_corners` gives them: back pair, then the mouth corner by
## the second and the one by the first. Each bay starts where the last one's back ends, so
## neighbours share a side.
static func slanted_row(
	variants: Array, angle: int, origin: Vector2
) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var start := origin
	for variant: String in variants:
		var local := DistrictLots.bay_corners(variant, angle, 1.0)
		var placed := PackedVector2Array()
		for p in local:
			placed.append(start + p)
		out.append(placed)
		start = placed[1]
	return out


## Whether `corners` are the spec's parallelogram (`docs/parking.md` P24) of a `variant` bay at
## `angle`, the back corners first: the back and the mouth along the aisle `W / sin angle` long and
## `D + W cot angle` between them along the sides, which run at `angle` to the aisle. Said in the
## spec's own terms, so a layout that drifts from it fails here before a vehicle is judged by it.
static func is_spec_bay(corners: PackedVector2Array, variant: String, angle: int) -> bool:
	var size: Vector2 = WorldGenLotConfig.bay_sizes[variant]
	var radians := deg_to_rad(float(angle))
	var across := size.x / sin(radians)
	var side := size.y + size.x / tan(radians)
	var along := corners[3] - corners[0]
	return (
		corners.size() == 4
		and is_equal_approx(corners[0].y, corners[1].y)
		and absf((corners[1] - corners[0]).x - across) <= 0.01
		and corners[2].is_equal_approx(corners[1] + along)
		and absf(along.length() - side) <= 0.01
		and along.y > 0.0
		and absf(absf(along.normalized().x) - cos(radians)) <= 0.001
	)


## Where a vehicle parks in a bay of `corners`: the middle of the parallelogram.
static func centre_of(corners: PackedVector2Array) -> Vector2:
	return (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25


## The rotation that turns a vehicle's nose (+x at rotation 0) along a bay's painted angle toward
## its back.
static func nose_in(angle: int) -> float:
	return DistrictLots.bay_facing(angle, 1.0).angle()


## How far (px) vehicle `v` sticks out of an angled bay of `corners` past what lies inside its
## lines (centred on the two sides and on the back, the mouth open): the largest overshoot of any
## outline point past a line's inner edge, 0 when it lies wholly inside.
static func slanted_overshoot(v: Node2D, corners: PackedVector2Array) -> float:
	var half := WorldGenLotConfig.line_width * 0.5
	var along := (corners[3] - corners[0]).normalized()
	var inward := Vector2(along.y, -along.x)
	if inward.dot(corners[1] - corners[0]) < 0.0:
		inward = -inward
	var worst := back_overshoot(v, corners)
	for p in hull(v):
		worst = maxf(worst, half - (p - corners[0]).dot(inward))
		worst = maxf(worst, half - (corners[1] - p).dot(inward))
	return worst


## How far (px) vehicle `v` reaches past the mouth of the bay of `corners` (the line from its
## mouth corners, along the aisle), 0 when it stays within the bay's depth.
static func past_mouth(v: Node2D, corners: PackedVector2Array) -> float:
	var worst := 0.0
	for p in hull(v):
		worst = maxf(worst, p.y - corners[3].y)
	return worst


## How far (px) vehicle `v` sticks out through the back line of the bay of `corners` (its inner
## edge: the line is centred on the back), 0 when it stays in front of it.
static func back_overshoot(v: Node2D, corners: PackedVector2Array) -> float:
	var worst := 0.0
	for p in hull(v):
		worst = maxf(worst, corners[0].y + WorldGenLotConfig.line_width * 0.5 - p.y)
	return worst
