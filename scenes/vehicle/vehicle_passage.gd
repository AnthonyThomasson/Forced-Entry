class_name VehiclePassage
extends RefCounted
## Vehicles domain: whether a checkpoint's unseen line is solid to one vehicle, its `passage` part.
## It is, unless a living civilian drives it with no fighter aboard (`Passage.vehicle_may_pass`): an
## empty vehicle is stopped too. One already across the line when it stops being allowed is not
## thrown off it: it keeps passing until it is wholly clear, and the line is solid to it from then.

## How deep (px) a vehicle may sit in a line and only be touching it: one resting against a wall
## sinks a hair into it, and is not across it.
const TOUCH := 2.0

## The vehicle it belongs to.
var vehicle: Node2D
## Whether it was barred when last asked.
var _barred := false
## It was across the line when it became barred and is not yet clear.
var _clearing := false
## The 3D body (its instance id) last given the answer: a vehicle that left the tree and came back
## has a new one.
var _masked := 0


func _init(body: Node2D) -> void:
	vehicle = body


## Give the 3D body its answer as things stand now: each frame the vehicle works (none at rest),
## the moment anyone takes or leaves a seat, and as a body is built (`VehicleBody.take_over`). An
## empty vehicle already barred and clear of the line has nothing to work out in the frames between:
## it is barred whatever anyone does, until a seat changes hands.
func refresh() -> void:
	var lead := TwinSpace.leader_of(vehicle) as VehicleBody
	if lead == null:
		return
	var same := lead.get_instance_id() == _masked
	if same and _barred and not _clearing and vehicle.cabin.is_empty():
		return
	_masked = lead.get_instance_id()
	var barred := not Passage.vehicle_may_pass(vehicle)
	if barred and (not _barred or _clearing):
		_clearing = Passage.astride(vehicle.get_tree(), _outline())
	elif not barred:
		_clearing = false
	_barred = barred
	if barred and not _clearing:
		lead.collision_mask |= PhysicsLayers.TWIN_UNSEEN
	else:
		lead.collision_mask &= ~PhysicsLayers.TWIN_UNSEEN


## Whether `character` may get in where the vehicle stands: a fighter may not board one that is on
## an unseen line or past it, since the seat would carry it over.
func admits(character: Node2D) -> bool:
	return (not Passage.is_fighter(character)
			or not Passage.on_or_past(vehicle.get_tree(), _outline()))


## The vehicle's body seen from above, in the world, drawn in by `TOUCH`.
func _outline() -> PackedVector2Array:
	var body := vehicle.global_transform * VehicleConfig.outline_of(vehicle.row)
	return Geometry2D.offset_polygon(body, -TOUCH)[0]
