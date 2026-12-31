class_name VehicleTwins
extends RefCounted
## Vehicles domain, the 3D body of a vehicle for the twin space (`TwinSpace`, interface 29): a
## `VehicleBody`, a free 3D body on its suspension that leads its 2D body, with the vehicle's real
## shape: its whole outline up to the top of its body (`VehicleMeshConfig.heights`' `belt`), its
## underside off the floor (`VehicleSuspensionConfig.clearance` between the axles, rising to the
## drawn `sill` at nose and tail), and the cabin, its own footprint (the `roof` rectangle of the
## kind's `looks`), on from the belt to the roof, so a grenade rests on a roof, a bullet strikes the
## glass and a sight line is stopped by a roof, at the real heights. On
## `PhysicsLayers.TWIN_VEHICLE`. Under the raised hull a second body, the skirt, closes the gap for
## lines and lobs alone (`PhysicsLayers.TWIN_SKIRT`). A dent does not reshape either.


## Add the hook to `space` (a `TwinSpace`).
static func register(space: TwinSpace) -> void:
	space.builders.append(Callable(VehicleTwins, &"build"))


## The 3D body of `node` if it is a vehicle, else null.
static func build(node: Node2D) -> Node3D:
	if not node.is_in_group(&"vehicles"):
		return null
	var kind: Variant = node.get("kind")
	if not VehicleMeshConfig.heights.has(kind):
		return null  # a stand-in in the group, no vehicle
	var heights: Dictionary = VehicleMeshConfig.heights[kind]
	var body := VehicleBody.new(node)
	var belt := float(heights["belt"])
	body.add_child(_hull(VehicleConfig.kinds[kind], float(heights["sill"]), belt))
	var roof: Vector2 = VehicleConfig.looks[kind]["roof"]
	var half := float(VehicleConfig.looks[kind]["roof_half"])
	var cabin := Rect2(
		Vector2(minf(roof.x, roof.y), -half),
		Vector2(absf(roof.x - roof.y), half * 2.0),
	)
	body.add_child(TwinShapes.box(cabin, Transform2D.IDENTITY, belt, float(heights["roof"])))
	body.add_child(_skirt(node, VehicleConfig.kinds[kind], float(heights["sill"])))
	return body


## The lowest points of the hull of kind row `row` with sill height `sill`, in the body's own frame
## (3D), its underside `between` px up between the axles: its outline's corners and those where the
## underside breaks, on the axles.
static func underside(row: Dictionary, sill: float, between: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for point: Vector2 in _footprint(row):
		out.append(PlanSpace.lift(point, _clearance_at(row, sill, point.x, between)))
	return out


## The body's hull of kind row `row`: its footprint from the underside to `belt`. The underside lies
## `clearance` up between the axles and rises to `sill` at the nose and the tail.
static func _hull(row: Dictionary, sill: float, belt: float) -> CollisionShape3D:
	var cloud := PackedVector3Array()
	for point: Vector2 in _footprint(row):
		cloud.append(PlanSpace.lift(point, _clearance_at(row, sill, point.x)))
		cloud.append(PlanSpace.lift(point, belt))
	return _convex(cloud)


## What is left open under the hull, for lines and lobs alone: a body nothing that walks or drives
## meets (`PhysicsLayers.TWIN_SKIRT`, no mask), filling the footprint from the ground to the
## underside, so a grenade, a bullet or a sight line is stopped as by a body that reached the
## ground, and no line meets the hull twice on one face. Its nose, middle and tail are each convex.
## It rides with the body and costs nothing at rest.
static func _skirt(vehicle: Node2D, row: Dictionary, sill: float) -> StaticBody3D:
	var half: Vector2 = (row["size"] as Vector2) * 0.5
	var skirt := StaticBody3D.new()
	skirt.name = "Skirt"
	skirt.collision_layer = PhysicsLayers.TWIN_SKIRT
	skirt.collision_mask = 0
	skirt.set_meta(TwinSpace.OWNER_META, vehicle)
	var outline := VehicleConfig.outline_of(row)
	var cuts := [-half.x, float(row["axle_rear"]), float(row["axle_front"]), half.x]
	for i in cuts.size() - 1:
		var strip := Rect2(cuts[i], -half.y, cuts[i + 1] - cuts[i], half.y * 2.0)
		var cloud := PackedVector3Array()
		for part in Geometry2D.intersect_polygons(outline, _corners(strip)):
			for point: Vector2 in part:
				cloud.append(PlanSpace.lift(point, 0.0))
				cloud.append(PlanSpace.lift(point, _clearance_at(row, sill, point.x)))
		skirt.add_child(_convex(cloud))
	return skirt


## The plan points of the hull of kind row `row`: its outline's, in the order a 2D convex shape's
## point cloud was made (what Jolt builds from), then where the underside breaks, on the axles.
static func _footprint(row: Dictionary) -> Array:
	var half: Vector2 = (row["size"] as Vector2) * 0.5
	var points := Array(Geometry2D.convex_hull(VehicleConfig.outline_of(row)))
	for x: float in [row["axle_front"], row["axle_rear"]]:
		for y: float in [-half.y, half.y]:
			points.append(Vector2(x, y))
	return points


## How high (px) the underside of the hull of kind row `row` lies `x` px ahead of its middle,
## `between` px up between the axles.
static func _clearance_at(
	row: Dictionary,
	sill: float,
	x: float,
	between: float = VehicleSuspensionConfig.clearance,
) -> float:
	var half: Vector2 = (row["size"] as Vector2) * 0.5
	var front: float = row["axle_front"]
	var rear: float = row["axle_rear"]
	var overhang := 0.0
	if x > front:
		overhang = (x - front) / (half.x - front)
	elif x < rear:
		overhang = (rear - x) / (half.x + rear)
	return lerpf(between, sill, overhang)


## The four corners of `rect`, as a polygon.
static func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y),
	])


## The collision shape of the convex hull of `cloud`.
static func _convex(cloud: PackedVector3Array) -> CollisionShape3D:
	var shape := ConvexPolygonShape3D.new()
	shape.points = cloud
	var holder := CollisionShape3D.new()
	holder.shape = shape
	return holder
