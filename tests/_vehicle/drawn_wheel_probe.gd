extends RefCounted
## The drawn wheels of a vehicle, read off its 3D mesh as the view shows it (not a test):
## `const Drawn := preload("res://tests/_vehicle/drawn_wheel_probe.gd")`. The numbers are the
## spec's, not the code's.

## Each kind's wheel radius (px).
const RADIUS := { &"car": 15.0, &"van": 17.0 }
## The wheels as the mesh names them.
const WHEELS := ["Wheel_front_left", "Wheel_front_right", "Wheel_rear_left", "Wheel_rear_right"]
## How near its floor a parked vehicle's wheel stands (px): less than a rigid wheel is out by on a
## vehicle with one wheel up a kerb.
const PARKED := 0.25


## A mesh carrier of the test's own, showing the vehicles as the 3D view does.
static func mirror(t: TestContext) -> MeshCarrier:
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var carrier := MeshCarrier.new()
	view.add_child(carrier)
	VehicleMeshes.register(carrier.registry)
	carrier.carry(t.world)
	return carrier


## The drawn wheel `wheel` of vehicle `v` (the tyre on its pivot).
static func tyre(carrier: MeshCarrier, v: Node, wheel: String) -> Node3D:
	return carrier.mesh_of(v).get_node(wheel).get_child(0) as Node3D


## The plan point of the drawn wheel `drawn`.
static func plan(drawn: Node3D) -> Vector2:
	return Vector2(drawn.global_position.x, drawn.global_position.z) / RenderConfig.unit


## How high (px) the bottom of the drawn wheel `drawn` of a `kind` is.
static func bottom(drawn: Node3D, kind: StringName) -> float:
	return drawn.global_position.y / RenderConfig.unit - float(RADIUS[kind])
