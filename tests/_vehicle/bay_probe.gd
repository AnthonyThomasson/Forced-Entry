extends RefCounted
## Parking bays for the vehicle tests (#295; not a test): a row of bays laid out from
## `WorldGenLotConfig.bay_sizes` the way a lot lays them (side by side, each one's back on a line
## through the row's top, its nose toward that line), and what a parked vehicle takes of one.
## `const Bays := preload("res://tests/_vehicle/bay_probe.gd")`. Tests may read the Vehicles'
## outline; World Generation never does (`docs/parking.md` P5).

## A vehicle nose-in to a bay laid by `row`: its front points up the screen (-y).
const NOSE_IN := -PI / 2.0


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
	for p in v.outline():
		out.append(v.global_transform * p)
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
