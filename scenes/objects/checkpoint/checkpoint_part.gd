class_name CheckpointPart
extends Node2D
## Objects domain, one moving part of a checkpoint (a barrier arm or the pedestrian gate): the
## plan handle at its pivot or hinge, in the groups `TwinSpace.BODIES` and `HARD`,
## whose 3D body (`CheckpointPartBody`) it turns. Its local x runs from the pivot along the shut
## boom or leaf. `request_open(by)` asks for it to open, `request_close()` for it to shut; each
## takes its `_duration()` and is eased, `open_amount()` says how far it is (0 shut .. 1 open) and
## `changed` that it moved. Each stage is posted on the `checkpoint` topic (interface 10). A kind
## says who may open it (`_may_open`), how long it takes, how it is shaped (`twin_shape`) and
## where it stands when open by so much (`twin_pose`).
##
## **It never closes on a living person or a vehicle.** Asked to shut with one in its `_sweep` it
## stays open and shuts once clear; one coming into the sweep while it closes makes it reopen
## (`reopen`) and it shuts once clear. A dead body (its twin off its layer) is no reason to wait.
## Shut, it heeds nothing: a car pressed against a shut arm does not lift it.
##
## It is hittable (interface 3) so a round stops on it, but takes nothing: no hit moves it,
## breaks it or wears it, and it has no shove, no interaction and no door contract.

## It moved.
signal changed

const Body = preload("res://scenes/objects/checkpoint/checkpoint_part_body.gd")
## What a bullet meets: metal that no round punches through (`stop_power`), seen through (a mesh and
## a slim boom).
const SURFACE := {
	"penetration": 100.0, "material": &"metal", "color": Color(0.55, 0.55, 0.52),
	"stop_power": CheckpointSolid.STOPS_ALL, "transparent": true,
}

## How far the motion is (0 shut .. 1 open, linear in time) and where it is heading (0 or 1).
var _progress := 0.0
var _target := 0.0
## It was asked to shut and waits for its sweep to clear.
var _waiting := false
## The solid over its `_sweep`, built the first time it is looked in (`_sweep_shape`).
var _swept: ConvexPolygonShape3D


func _enter_tree() -> void:
	add_to_group(TwinSpace.BODIES)
	add_to_group(TwinSpace.HARD)
	set_physics_process(_progress != _target or _waiting)


func _physics_process(delta: float) -> void:
	_heed_the_sweep()
	var before := _progress
	_progress = move_toward(_progress, _target, delta / maxf(_duration(), 0.01))
	if _progress != before:
		_drive()
		changed.emit()
	if _progress == _target:
		set_physics_process(_waiting)
		if before != _progress:
			_post(&"opened" if _target > 0.0 else &"closed")


## Ask for it to open for `by`: true when granted (and it opens or stays open); false, changing
## nothing, when `by` may not open it (`_may_open`).
func request_open(by: Variant) -> bool:
	if not _may_open(by):
		return false
	_waiting = false
	_head_for(1.0, &"open")
	return true


## Ask for it to shut: at once, or as soon as its sweep is clear.
func request_close() -> void:
	if _target == 0.0:
		return
	_waiting = true
	set_physics_process(true)
	_heed_the_sweep()


## Whether it is fully open.
func is_open() -> bool:
	return _progress >= 1.0


## How far open, 0 (shut) .. 1 (open), eased.
func open_amount() -> float:
	return smoothstep(0.0, 1.0, _progress)


## A metal that stops rounds (interface 3).
func get_surface() -> Dictionary:
	return SURFACE


## A hit throws sparks and nothing else (interface 3).
func take_hit(hit: HitInfo) -> void:
	Physics.spawn_debris(get_parent(), hit, get_surface())


## The 3D shape of its body, in the frame of this node.
func twin_shape() -> CollisionShape3D:
	push_error("CheckpointPart.twin_shape is not overridden by %s" % self)
	return null


## The shape, in the frame of this node, that holds vehicles while it is shut; null: its body
## alone does.
func stopper_shape() -> CollisionShape3D:
	return null


## Where its body stands when open by `amount`, given the lifted transform of this node, `base`.
func twin_pose(base: Transform3D, _amount: float) -> Transform3D:
	push_error("CheckpointPart.twin_pose is not overridden by %s" % self)
	return base


## Shut once a wanted shutting finds the sweep clear; reopen while closing when it is not.
func _heed_the_sweep() -> void:
	var closing := _target == 0.0 and _progress > 0.0
	if not (closing or _waiting):
		return
	var blocked := _blocked()
	if blocked and closing:
		_waiting = true
		_head_for(1.0, &"reopen")
	elif not blocked and _waiting:
		_waiting = false
		_head_for(0.0, &"close")


## Whether a living person or a vehicle stands where it closes.
func _blocked() -> bool:
	var space := TwinSpace.space_of(self)
	if space == null:
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _sweep_shape()
	query.collision_mask = PhysicsLayers.TWIN_CHARACTER | PhysicsLayers.TWIN_VEHICLE
	query.transform = PlanSpace.lift_transform(global_transform)
	return not space.intersect_shape(query, 1).is_empty()


## The solid it passes through as it closes, `_sweep` up to `_sweep_top`, in the frame of this node.
func _sweep_shape() -> ConvexPolygonShape3D:
	if _swept == null:
		var points := PackedVector3Array()
		for point in _sweep():
			points.append(PlanSpace.lift(point, 0.0))
			points.append(PlanSpace.lift(point, _sweep_top()))
		_swept = ConvexPolygonShape3D.new()
		_swept.points = points
	return _swept


## The ground it passes over as it closes, as points in the frame of this node.
func _sweep() -> PackedVector2Array:
	push_error("CheckpointPart._sweep is not overridden by %s" % self)
	return PackedVector2Array()


## How high (px) it reaches as it moves.
func _sweep_top() -> float:
	push_error("CheckpointPart._sweep_top is not overridden by %s" % self)
	return 0.0


## Seconds it takes to open or to shut.
func _duration() -> float:
	push_error("CheckpointPart._duration is not overridden by %s" % self)
	return 1.0


## Who may open it.
func _may_open(_by: Variant) -> bool:
	push_error("CheckpointPart._may_open is not overridden by %s" % self)
	return false


## What the `checkpoint` topic calls it, `&"arm"` or `&"gate"`.
func _kind() -> StringName:
	push_error("CheckpointPart._kind is not overridden by %s" % self)
	return &""


## Head for `target` (0 shut, 1 open), posting `stage` when that turns it from where it was heading.
func _head_for(target: float, stage: StringName) -> void:
	if _target == target:
		return
	_target = target
	set_physics_process(true)
	_post(stage)


## Put its 3D body where it now stands.
func _drive() -> void:
	var body := TwinSpace.twin_for(self) as Body
	if body != null:
		body.drive()


## Post the `checkpoint` topic at `stage`, with the `duration` a whole open or shut takes.
func _post(stage: StringName) -> void:
	EventBus.post(&"checkpoint", {
		"position": global_position, "part": _kind(), "stage": stage, "duration": _duration(),
	})
