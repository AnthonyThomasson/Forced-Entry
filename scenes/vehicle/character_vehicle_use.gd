extends Node
## Vehicles domain: a character's use of vehicles (interface 19), composed by the character's `use`
## (`CharacterUse`) like its CharacterInteraction, which only forwards opaque calls to it:
## `try_use_vehicle()` (Space: board by the nearest usable door, or get out), `vehicle()`,
## `is_in_vehicle()`, and once a physics frame `control(delta)` (after its controller, so the ride
## overrides that frame's intent) and `abandon()` on death. It finds vehicles through the group
## `vehicles` and steps the character's ride (vehicle_boarding.gd), which moves the character
## through its own walk and its ride API (`use.set_ride_pose`, `use.end_ride`). While the ride lasts
## the character keeps a collision exception with the vehicle; once it is out, it hands the vehicle
## to the character's `use.keep_clear_of`, which drops the exception as soon as the body has cleared
## the vehicle, so getting out never shoves it.

## The ride under way (VehicleBoarding), from the Space press to the last step out; null on foot.
var _ride: RefCounted

## The character that composes it (character.gd).
@onready var _character: Node2D = get_parent()


## Space: seated, get out (braking or waiting for the vehicle to slow first); on foot, board by the
## door whose handle is nearest, among those within `VehicleBoardingConfig.door_reach` of a vehicle
## moving slower than `board_max_speed`, skipping a door that cannot open for the next nearest.
## Nothing happens on the way in or out, or with no usable door.
func try_use_vehicle() -> void:
	if _ride != null:
		if _ride.is_seated():
			_ride.vehicle.exit(_character)
		return
	for c: Dictionary in _candidates():
		var ride: RefCounted = c["vehicle"].board(_character, c["door"])
		if ride != null:
			_ride = ride
			# Back into the vehicle just left: its exception stays.
			_character.use.stop_clearing(c["vehicle"])
			return


## How far (px) from `point` (the mouse) the nearest vehicle a character on foot could board is: the
## distance to its outline, 0 with the mouse on it, over the vehicles with a door the character
## could board by now (`_candidates`: in reach, slow enough, and `can_board`: a blocked door or a
## taken seat is no candidate); `INF` when there is none or the character is already in a vehicle.
## The character's `use` weighs it against a chair and a house door.
func nearest_door_distance(point: Vector2) -> float:
	if _ride != null:
		return INF
	var nearest := INF
	var seen := []
	for c: Dictionary in _candidates():
		var body: Node2D = c["vehicle"]
		if seen.has(body):
			continue
		seen.append(body)
		nearest = minf(nearest, _gap_to(body, point))
	return nearest


## The vehicle the character is boarding, riding in or getting out of; null on foot.
func vehicle() -> Node2D:
	return _ride.vehicle if _ride != null and is_instance_valid(_ride.vehicle) else null


## True only while seated (not on the way in or out).
func is_in_vehicle() -> bool:
	return vehicle() != null and _ride.is_seated()


## The doors a character on foot could board by, nearest handle first: each `{ vehicle, door,
## distance }`, the handle within `VehicleBoardingConfig.door_reach` of a vehicle slower than
## `board_max_speed`, the door one the character `can_board` by now.
func _candidates() -> Array:
	var candidates := []
	for near in _character.get_tree().get_nodes_in_group(&"vehicles"):
		if not near is Node2D or near.speed() >= VehicleBoardingConfig.board_max_speed:
			continue
		for door: Dictionary in near.doors():
			var distance: float = _character.global_position.distance_to(door["handle"])
			if distance <= VehicleBoardingConfig.door_reach and near.can_board(
					_character, door["id"]
			):
				candidates.append({ "vehicle": near, "door": door["id"], "distance": distance })
	candidates.sort_custom(func(a, b): return a["distance"] < b["distance"])
	return candidates


## True from the Space press to the last step out: the character is busy.
func is_active() -> bool:
	return _ride != null


## Step the ride one physics frame (the character calls it after its controller). Once the character
## is out, the vehicle goes to the character's `use.keep_clear_of`, which restores their collision
## as soon as it has cleared the body.
func control(delta: float) -> void:
	if _ride == null:
		return
	if not is_instance_valid(_ride.vehicle):
		_ride = null
		_character.use.end_ride()
		return
	_ride.step(delta)
	if _ride.is_done():
		_character.use.keep_clear_of(_ride.vehicle)
		_ride = null


## The character died: its ride ends where its body is (the seat is given up, the door left as it
## is).
func abandon() -> void:
	if _ride == null:
		return
	if is_instance_valid(_ride.vehicle):
		_ride.abandon()
		_character.use.keep_clear_of(_ride.vehicle)
	_ride = null
	_character.use.end_ride()


## How far (px) `point` is from `body`'s outline (0 inside it).
func _gap_to(body: Node2D, point: Vector2) -> float:
	var local: Vector2 = body.to_local(point)
	var outline := VehicleConfig.outline_of(body.row)
	if Geometry2D.is_point_in_polygon(local, outline):
		return 0.0
	var best := INF
	for i in outline.size():
		var near := Geometry2D.get_closest_point_to_segment(
			local, outline[i], outline[(i + 1) % outline.size()]
		)
		best = minf(best, near.distance_to(local))
	return best
