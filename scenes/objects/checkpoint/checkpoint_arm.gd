class_name CheckpointArm
extends CheckpointPart
## Objects domain, one of a checkpoint's barrier arms: a boom `length` px long from its pivot at
## `CheckpointPartConfig.arm_height` over its lane, its tip resting on the middle post when shut,
## lifting about the pivot by `arm_lift` as it opens. Only a vehicle a living civilian drives, with
## no fighter aboard, may open it (`Passage.vehicle_may_pass`).

## The boom's length, px.
var length := 0.0


## Seconds it takes (`CheckpointPart`).
func _duration() -> float:
	return CheckpointPartConfig.arm_time


## `&"arm"` (`CheckpointPart`).
func _kind() -> StringName:
	return &"arm"


## A civilian-driven vehicle (`CheckpointPart`).
func _may_open(by: Variant) -> bool:
	return Passage.vehicle_may_pass(by)


## The boom, at the arm's height (`CheckpointPart`).
func twin_shape() -> CollisionShape3D:
	var thick := CheckpointPartConfig.arm_thickness
	var high := CheckpointPartConfig.arm_height
	return TwinShapes.box(
		Rect2(0.0, -thick * 0.5, length, thick),
		Transform2D.IDENTITY,
		high - thick * 0.5,
		high + thick * 0.5,
	)


## Lifted about its pivot by `amount` of `arm_lift` (`CheckpointPart`).
func twin_pose(base: Transform3D, amount: float) -> Transform3D:
	var axis := Vector3(0.0, CheckpointPartConfig.arm_height * RenderConfig.unit, 0.0)
	var up := Basis(Vector3.BACK, CheckpointPartConfig.arm_lift * amount)
	var turned := Transform3D(Basis(), axis) * Transform3D(up, Vector3.ZERO)
	return base * turned * Transform3D(Basis(), -axis)
