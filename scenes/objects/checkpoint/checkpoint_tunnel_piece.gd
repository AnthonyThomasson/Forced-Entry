class_name CheckpointTunnelPiece
extends Node2D
## Objects domain, one still piece of a checkpoint's far end, sign or floodlights
## (`CheckpointTunnel` builds them): a plan handle whose local frame is the piece's own. It is
## hittable (interface 3) so a round stops on its solid parts, but takes nothing: no hit moves,
## breaks or wears it, and it has no shove, interaction or door contract. It runs no script per
## frame. Its 3D body is a still one (`twin_of`), its solid parts posts and blocks on the world
## layer and overhead slabs on the roof layer (a lob strikes them, a line from the sky does not);
## its mesh is `CheckpointTunnelMeshes`'; what lights it gives are `get_lights()`, read duck-typed
## by the Lighting domain (interface 20).

## What it is (&"portal", &"roof", ...): which mesh shows it.
var part: StringName
## The name the AI's wording reads.
var object_name := "Checkpoint"
## Every value its mesh is built from, sizes in px in its own frame and colours.
var shape := {}
## Its solid parts, in its own frame: `{ rect, base, top, overhead }` a block, `{ at, radius, base,
## top }` a post.
var solids: Array = []
## The lights it gives (interface 20).
var lights: Array = []
## Whether sight passes it (a thin pole).
var see_through := false
## The footprints (its own frame) it roofs over: no sun there (the roof's).
var sky_covers: Array = []


func _enter_tree() -> void:
	add_to_group(TwinSpace.BODIES)
	if not solids.is_empty():
		add_to_group(TwinSpace.HARD)
	if not sky_covers.is_empty():
		add_to_group(&"sky_covers")


## Concrete or steel no round punches through (interface 3).
func get_surface() -> Dictionary:
	return {
		"penetration": 100.0, "material": &"metal" if see_through else &"stone",
		"color": CheckpointArtConfig.steel if see_through else CheckpointArtConfig.concrete,
		"stop_power": CheckpointSolid.STOPS_ALL, "transparent": see_through,
	}


## A hit throws debris and nothing else (interface 3).
func take_hit(hit: HitInfo) -> void:
	Physics.spawn_debris(get_parent(), hit, get_surface())


## The lights it gives (interface 20), empty for most.
func get_lights() -> Array:
	return lights


## The footprints no sun reaches (interface 20), empty for all but the roof.
func get_sky_covers() -> Array:
	return sky_covers


## The twin of `node` if it is one of these pieces with a solid part, else null (the twin space's
## builder, `ObjectTwins.register`).
static func twin_of(node: Node2D) -> Node3D:
	var piece := node as CheckpointTunnelPiece
	if piece == null or piece.solids.is_empty():
		return null
	var body := _still(PhysicsLayers.TWIN_WORLD)
	var overhead := _still(PhysicsLayers.TWIN_ROOF)
	for solid: Dictionary in piece.solids:
		var into: StaticBody3D = overhead if solid.get("overhead", false) else body
		into.add_child(_collider(solid))
	if overhead.get_child_count() > 0:
		body.add_child(overhead)
	else:
		overhead.free()
	return body


## A still body on `layer`.
static func _still(layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	return body


## The collision shape of one `solid`.
static func _collider(solid: Dictionary) -> CollisionShape3D:
	if solid.has("radius"):
		var disc := CircleShape2D.new()
		disc.radius = solid["radius"]
		return TwinShapes.lift(disc, Transform2D(0.0, solid["at"]), solid["base"], solid["top"])
	return TwinShapes.box(solid["rect"], Transform2D.IDENTITY, solid["base"], solid["top"])
