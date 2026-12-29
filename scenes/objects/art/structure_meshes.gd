class_name StructureMeshes
extends RefCounted
## Objects domain, the 3D meshes of the building's structure (`domain-art/meshes.md`):
## which kinds the carrier shows by a mesh of their own and the one call that plugs them in
## (`ObjectMeshes.register` makes it). Walls, house doors and floors are hooked by their kind
## (`MeshKinds.WALL`, `DOOR`, `FLOOR`), the street's floor by its own key; their `BodyKind`s tell
## the 3D mirror what each is. Each script beside the
## painters has `static func build(body) -> Node3D` built from Art's mesh kit, in 3D units in the
## body's frame (a floor's: at its corner); a body with no builder has no mesh.

const Floor = preload("res://scenes/objects/floor/floor.gd")
const FloorMesh = preload("res://scenes/objects/art/floor_mesh.gd")
const StreetMesh = preload("res://scenes/objects/art/street_mesh.gd")


## Add the structure's kinds and builders to `registry` (`MeshCarrier.registry`).
static func register(registry: MeshRegistry) -> void:
	register_kinds(registry)
	registry.builders[MeshKinds.WALL] = WallMesh.build
	registry.builders[MeshKinds.DOOR] = DoorMesh.build
	registry.builders[MeshKinds.FLOOR] = FloorMesh.build
	registry.builders[MeshKinds.floor_key("street")] = StreetMesh.build


## Tell `registry` what a wall, a house door and a floor are, each found by the group Objects puts
## it in. A wall and a door fade, a wall's mesh segment by segment; a wall and a floor never move.
static func register_kinds(registry: MeshRegistry) -> void:
	var wall := BodyKind.new(
		MeshKinds.WALL, func(body: Node) -> bool: return body.is_in_group(TwinSpace.WALLS)
	)
	wall.fade = FadeTraits.new()
	wall.fade.segments = _wall_segments
	wall.fade.segment_replaced = _wall_segment_replaced
	wall.movable = false
	registry.add(wall)
	var door := BodyKind.new(
		MeshKinds.DOOR, func(body: Node) -> bool: return body.is_in_group(&"doors")
	)
	door.fade = FadeTraits.new()
	registry.add(door)
	var ground := BodyKind.new(
		MeshKinds.FLOOR, func(body: Node) -> bool: return body.is_in_group(&"floors")
	)
	ground.finer_key = _floor_key
	ground.movable = false
	registry.add(ground)


## The segments of a wall's mesh, or null for a mesh that is no `WallMesh`.
static func _wall_segments(mesh: Node3D) -> Variant:
	if mesh is WallMesh:
		return (mesh as WallMesh).segments()
	return null


## The signal a `WallMesh` says a rebuilt segment by.
static func _wall_segment_replaced(mesh: Node3D) -> Signal:
	return (mesh as WallMesh).segment_replaced


## The finer key of one floor: its art's.
static func _floor_key(body: Node) -> StringName:
	var ground := body as Floor
	return &"" if ground == null or ground.art == "" else MeshKinds.floor_key(ground.art)
