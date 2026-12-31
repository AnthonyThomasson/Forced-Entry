extends RefCounted
## A STAND-IN for a fix the game does not have yet (not a test): until #360, a real car or van
## stops dead at about 100 px/s where one street floor slab meets the next, so no shipped vehicle
## can drive a district's streets. This swaps the collision hull of a test's own vehicle for one
## with a bevelled bottom rim, which crosses the seams. Only that rim changes (the bottom face in
## by `INSET`, the full outline again from `RISE` up): not the outline above it, the height, the
## size the tests measure, the steering or the driving.
##
## Valid only at low speed (about 100 px/s): at a driving speed the bevel throws a vehicle into the
## air off a kerb. It is no fix to copy into `scenes/`. #360 removes this file and its callers.

## How far in (px, from each half size) the bottom face sits, and how high the full outline starts.
const INSET := 6.0
const RISE := 5.0


## Swap the hull of `v`'s live 3D body, which must exist (a boarded vehicle's does). The cabin's
## shape stays.
static func apply(v: Node2D) -> void:
	var row: Dictionary = v.get("row")
	var half: Vector2 = (row["size"] as Vector2) * 0.5
	var outline := Geometry2D.convex_hull(VehicleConfig.outline_of(row))
	var belt := float(VehicleMeshConfig.heights[v.get("kind")]["belt"])
	var points := PackedVector3Array()
	for p in outline:
		var low := p * (half - Vector2.ONE * INSET) / half
		points.append(PlanSpace.lift(low, 0.0))
		points.append(PlanSpace.lift(p, RISE))
		points.append(PlanSpace.lift(p, belt))
	var bevelled := ConvexPolygonShape3D.new()
	bevelled.points = points
	# The first shape is the hull (`VehicleTwins.build`).
	(TwinSpace.leader_of(v).get_child(0) as CollisionShape3D).shape = bevelled
