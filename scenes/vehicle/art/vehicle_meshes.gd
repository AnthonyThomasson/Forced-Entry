class_name VehicleMeshes
extends RefCounted
## Vehicles domain, the 3D meshes of its vehicles (`domain-art/meshes.md`): the one
## call that plugs them into the 3D mirror. A car or a van is a `vehicle.gd` body, so one builder
## under the `MeshKinds.VEHICLE` kind covers both (`vehicle_mesh.gd` reads the kind's rows).
## Main's 3D view registers them (`register`) before it mirrors the match.

const VehicleMesh = preload("res://scenes/vehicle/art/vehicle_mesh.gd")


## Add the vehicle's kind and builder to `registry` (`MeshCarrier.registry`).
static func register(registry: MeshRegistry) -> void:
	register_kinds(registry)
	registry.builders[MeshKinds.VEHICLE] = Callable(VehicleMesh, &"build")


## Tell `registry` what a vehicle is: seen first, and longer than the other things that move.
static func register_kinds(registry: MeshRegistry) -> void:
	var kind := BodyKind.new(
		MeshKinds.VEHICLE, func(body: Node) -> bool: return body.is_in_group(&"vehicles")
	)
	kind.seen_first = true
	kind.reach = func() -> float: return VehicleArtConfig.view_reach
	registry.add(kind)
