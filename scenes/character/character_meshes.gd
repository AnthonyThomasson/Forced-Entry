class_name CharacterMeshes
extends RefCounted
## Character domain, the 3D mesh of its bodies (`domain-art/meshes.md`): the one call
## that plugs the character's mesh into the 3D mirror. The mesh itself is `BodyMesh`
## (`body/art/body_mesh.gd`, built from Art's mesh kit beside the painters); a node with no
## anatomy or wardrobe, or the builder returning null, has no mesh. Main's 3D view
## registers it (`register`) before it carries the match.

const Character = preload("res://scenes/character/character.gd")


## Add the character's kind and builder to `registry` (`MeshCarrier.registry`).
static func register(registry: MeshRegistry) -> void:
	register_kinds(registry)
	registry.builders[MeshKinds.CHARACTER] = Callable(BodyMesh, &"build")


## Tell `registry` what a character is, found by the group every domain finds them by: its twin
## never turns, so its mesh does; it is seen first; it rides vehicles and it dies.
static func register_kinds(registry: MeshRegistry) -> void:
	var kind := BodyKind.new(
		MeshKinds.CHARACTER, func(body: Node) -> bool: return body.is_in_group(&"characters")
	)
	kind.turns = true
	kind.seen_first = true
	kind.rides = func(body: Node) -> bool: return (body as Character).use.is_riding()
	kind.dead = func(body: Node) -> bool: return (body as Character).health.is_dead
	kind.death_signal = func(body: Node) -> Signal: return (body as Character).health.died
	registry.add(kind)
