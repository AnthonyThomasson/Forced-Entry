class_name CheckpointLine
extends Node2D
## Objects domain, a checkpoint's unseen line: the plan handle at the middle of the line across the
## opening (groups `TwinSpace.BODIES` and `Passage.LINES`), local x along it, local -y out of the
## district. Its 3D body (`CheckpointTwins`) is a wall on `PhysicsLayers.TWIN_UNSEEN`, a layer no
## round, sight, throw or bake reads: only the walk of a fighter and the body of a vehicle that may
## not pass collide with it (`Passage`).

## Half the width of the opening it closes, and how far past it (out of the district) the ground
## of the checkpoint goes (px).
var half_width := 0.0
var depth := 0.0


func _enter_tree() -> void:
	add_to_group(TwinSpace.BODIES)
	add_to_group(Passage.LINES)


## The ground the solid line stands on, as a world polygon (interface 11, `Passage`).
func slab() -> PackedVector2Array:
	var thick := CheckpointPartConfig.line_thickness * 0.5
	return _strip(-thick, thick)


## The line and all the checkpoint's ground past it, as a world polygon.
func beyond() -> PackedVector2Array:
	return _strip(-depth, CheckpointPartConfig.line_thickness * 0.5)


## The opening's width from local y `from` to `to`, in the world.
func _strip(from: float, to: float) -> PackedVector2Array:
	return global_transform * PackedVector2Array([
		Vector2(-half_width, from), Vector2(half_width, from), Vector2(half_width, to),
		Vector2(-half_width, to),
	])
