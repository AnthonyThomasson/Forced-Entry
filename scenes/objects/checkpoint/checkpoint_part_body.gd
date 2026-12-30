class_name CheckpointPartBody
extends DrivenBody
## Objects domain, the 3D body of a checkpoint's arm or gate (interface 29): an `AnimatableBody3D`
## on `PhysicsLayers.TWIN_WORLD` shaped as the boom or leaf, posed by its part as it moves
## (`CheckpointPart.twin_pose`). Nothing that meets it moves it. The part is the follower, at its
## pivot, and is never turned. A part with a `stopper_shape` also has a still wall on
## `PhysicsLayers.TWIN_BARRIER`, there while the part is shut.

## The part this is the body of.
var _part: CheckpointPart
## The stopper's shape, or null (a part with none).
var _stopper: CollisionShape3D


## A body for `of`; the shape is added by the builder (`CheckpointTwins`).
func _init(of: CheckpointPart = null) -> void:
	_part = of
	collision_layer = PhysicsLayers.TWIN_WORLD
	collision_mask = 0
	sync_to_physics = false


## Add the still wall of `shape` that vehicles meet while the part is shut.
func add_stopper(shape: CollisionShape3D) -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.TWIN_BARRIER
	wall.collision_mask = 0
	wall.top_level = true
	wall.add_child(shape)
	add_child(wall)
	_stopper = shape


## Called by the twin space as it takes the part over: the body stands where the part's motion is.
func take_over(_follower: Node2D) -> void:
	drive()


## Stand where the part's motion says it is now.
func drive() -> void:
	var base := PlanSpace.lift_transform(_part.global_transform)
	global_transform = _part.twin_pose(base, _part.open_amount())
	force_update_transform()
	if _stopper != null:
		(_stopper.get_parent() as StaticBody3D).global_transform = _part.twin_pose(base, 0.0)
		_stopper.disabled = _part.open_amount() > 0.0
