class_name CheckpointGate
extends CheckpointPart
## Objects domain, a checkpoint's pedestrian gate: one leaf `length` px long hinged at the wall end
## of the gate's opening, swinging out of the district as it opens. Only a living civilian may open
## it (`Passage.is_civilian`).

## The leaf's length, px.
var length := 0.0
## The sign of the 2D turn that swings the shut leaf out of the district.
var turn := 1.0


## The sector the leaf swings through and a margin on the city side of the shut leaf
## (`CheckpointPart`).
func _sweep() -> PackedVector2Array:
	var reach := length + CheckpointPartConfig.sweep_margin
	var back := Vector2(0.0, -turn * CheckpointPartConfig.sweep_margin)
	var points := PackedVector2Array([Vector2.ZERO, back, back + Vector2(reach, 0.0)])
	for i in 7:
		points.append(Vector2(reach, 0.0).rotated(turn * CheckpointPartConfig.gate_swing * i / 6.0))
	return points


## The leaf's top (`CheckpointPart`).
func _sweep_top() -> float:
	return CheckpointPartConfig.gate_top


## Seconds it takes (`CheckpointPart`).
func _duration() -> float:
	return CheckpointPartConfig.gate_time


## `&"gate"` (`CheckpointPart`).
func _kind() -> StringName:
	return &"gate"


## A living civilian (`CheckpointPart`).
func _may_open(by: Variant) -> bool:
	return Passage.is_civilian(by)


## The leaf, from its base to its top (`CheckpointPart`).
func twin_shape() -> CollisionShape3D:
	var thick := CheckpointPartConfig.gate_thickness
	return TwinShapes.box(
		Rect2(0.0, -thick * 0.5, length, thick),
		Transform2D.IDENTITY,
		CheckpointPartConfig.gate_base,
		CheckpointPartConfig.gate_top,
	)


## Swung about its hinge by `amount` of `gate_swing` (`CheckpointPart`).
func twin_pose(base: Transform3D, amount: float) -> Transform3D:
	# a 2D turn clockwise on screen is a turn of minus that angle about +y
	var swung := turn * CheckpointPartConfig.gate_swing * amount
	return base * Transform3D(Basis(Vector3.UP, -swung), Vector3.ZERO)
