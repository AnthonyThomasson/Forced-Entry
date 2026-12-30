class_name CheckpointGate
extends CheckpointPart
## Objects domain, a checkpoint's pedestrian gate: one leaf `length` px long hinged at the wall end
## of the gate's opening, swinging out of the district as it opens. Only a living civilian may open
## it (`Passage.is_civilian`).

## The leaf's length, px.
var length := 0.0
## The sign of the 2D turn that swings the shut leaf out of the district.
var turn := 1.0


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
