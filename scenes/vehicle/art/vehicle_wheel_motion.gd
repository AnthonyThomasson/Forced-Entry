extends RefCounted
## Vehicles domain, how the drawn wheels of one `VehicleMeshRig` move: the front pair steer by the
## vehicle's steering angle, every wheel turns by the way rolled, and each stands on the ground its
## suspension felt under it while the body rocks above. A part is written only when it changed.

const Vehicle = preload("res://scenes/vehicle/vehicle.gd")

## Where the wheels have turned to (rad) and the steering they were last given.
var _spin := 0.0
var _steer := 0.0
## Where the vehicle was at the last update (the way rolled is the distance since).
var _last_at := Vector2.INF
## The body's pose and the ground under its wheels the wheels were last stood by.
var _stood_at := Transform3D()
var _stood_on := PackedFloat64Array()


## Steer the front pair of `rig` by `body`'s steering angle.
func steer(rig: VehicleMeshRig, body: Vehicle) -> void:
	var to: float = -body.wheel_angle()
	if to != _steer:
		_steer = to
		for pivot in rig.front:
			pivot.rotation.y = to


## Turn the wheels of `rig` by the way `body` has rolled and stand each on the ground under it.
## A vehicle at rest does neither, so its rig asks once as it comes to rest.
func follow(rig: VehicleMeshRig, body: Vehicle) -> void:
	_roll(rig, body)
	_stand(rig, body)


## Every wheel turned by the way rolled since the last look.
func _roll(rig: VehicleMeshRig, body: Vehicle) -> void:
	if not VehicleMeshConfig.wheel_spin:
		return
	if _last_at == Vector2.INF:
		_last_at = body.global_position
	var rolled := (body.global_position - _last_at).dot(Vector2.from_angle(body.global_rotation))
	_last_at = body.global_position
	if is_zero_approx(rolled):
		return
	_spin = fmod(_spin + rolled / rig.radius, TAU)
	for wheel in rig.wheels:
		wheel.rotation.z = -_spin


## Each wheel moved along the body's own up axis until it stands on the ground its suspension felt
## under it: no further down than the springs let it hang (`droop`, also with no ground there) and
## no further up than the hull's underside clears the ground (`clearance`). A body at rest, asleep
## or not, is compared and left alone.
func _stand(rig: VehicleMeshRig, body: Vehicle) -> void:
	var lead := TwinSpace.leader_of(body) as VehicleBody
	if lead == null:
		return
	var suspension := lead.suspension
	var pose := lead.global_transform
	if pose == _stood_at and suspension.ground == _stood_on:
		return
	_stood_at = pose
	_stood_on = suspension.ground.duplicate()
	var unit := RenderConfig.unit
	for i in rig.wheels.size():
		var level := pose * PlanSpace.lift(suspension.wheels[i])
		var centre := (suspension.ground[i] + rig.radius) * unit
		var rise := (centre - level.y) / pose.basis.y.y / unit - rig.radius
		rise = clampf(rise, -VehicleSuspensionConfig.droop, VehicleSuspensionConfig.clearance)
		(rig.wheels[i].get_parent() as Node3D).position.y = (rig.radius + rise) * unit
