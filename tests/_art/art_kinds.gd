extends RefCounted
## Test helper (not a test): the kinds of body the game's domains register for the 3D mirror
## (`MeshRegistry`, interface 27), with no builders, for a test that sets its own builders and for
## one that asks what kind a body is.


## Add every game kind to `registry`, as Main's 3D view does before its builders.
static func register(registry: MeshRegistry) -> void:
	ObjectMeshes.register_kinds(registry)
	CharacterMeshes.register_kinds(registry)
	VehicleMeshes.register_kinds(registry)


## The key of the game kind that claims `body` (`MeshKinds`), or `&""` for none.
static func kind_of(body: Node) -> StringName:
	var registry := MeshRegistry.new()
	register(registry)
	var kind := registry.kind_of(body)
	return kind.key if kind != null else &""
