class_name VehicleTwins
extends RefCounted
## Vehicles domain, the 3D body of a vehicle for the twin space (`TwinSpace`, interface 29): a
## `VehicleBody`, a free 3D body on its suspension that leads its 2D body, with the vehicle's real
## shape: its whole outline up to the top of its body (`VehicleMeshConfig.heights`' `belt`), its
## underside off the floor (`VehicleSuspensionConfig.clearance` between the axles, rising to the
## drawn `sill` at nose and tail), and the cabin, its own footprint (the `roof` rectangle of the
## kind's `looks`), on from the belt to the roof, so a grenade rests on a roof, a bullet strikes the
## glass and a sight line is stopped by a roof, at the real heights. On
## `PhysicsLayers.TWIN_VEHICLE`. A dent does not reshape the body.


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
	return body


## The body's hull of kind row `row`: its outline (the points of its chamfered rectangle and those
## where the underside breaks, on the axles) from the underside to `belt`. The underside lies
## `clearance` up between the axles and rises to `sill` at the nose and the tail.
static func _hull(row: Dictionary, sill: float, belt: float) -> CollisionShape3D:
	var half: Vector2 = (row["size"] as Vector2) * 0.5
	var front: float = row["axle_front"]
	var rear: float = row["axle_rear"]
	var clearance := VehicleSuspensionConfig.clearance
	# the hull of the outline as a 2D convex shape's point cloud was made (its order is what Jolt
	# builds from), then the breaks
	var points := Array(Geometry2D.convex_hull(VehicleConfig.outline_of(row)))
	for x: float in [front, rear]:
		for y: float in [-half.y, half.y]:
			points.append(Vector2(x, y))
	var cloud := PackedVector3Array()
	for point: Vector2 in points:
		var overhang := 0.0
		if point.x > front:
			overhang = (point.x - front) / (half.x - front)
		elif point.x < rear:
			overhang = (rear - point.x) / (half.x + rear)
		cloud.append(PlanSpace.lift(point, lerpf(clearance, sill, overhang)))
		cloud.append(PlanSpace.lift(point, belt))
	var shape := ConvexPolygonShape3D.new()
	shape.points = cloud
	var holder := CollisionShape3D.new()
	holder.shape = shape
	return holder
