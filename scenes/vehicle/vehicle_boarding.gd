extends RefCounted
## Vehicles domain: one character's ride in a vehicle, from E beside it to its last step back out
## (V3, V4), as a timed phase machine. The character's CharacterVehicleUse steps it every physics
## frame, after the controller has written its intent, so the machine is the character's controller
## for the ride:
##  - WALK: the character walks with its own walk cycle (`movement.move_input`) round the body to
##    the stand point beside the door, turning smoothly (`movement.aim_point`) to face the door as
##    it arrives;
##  - OPEN: the door eases open while it stands;
##  - STEP_IN, FOLD: it steps into the gap, turns to face forward and folds down into the seat,
##    every frame a pose the vehicle carries (`use.set_ride_pose(position, facing, fold)`, positions
##    kept in the vehicle's frame);
##  - SEATED: the door shuts behind it; from the driver's seat its `movement.move_input` /
##    `movement.run_input` drive the vehicle. A passenger first slides across to an empty driver's
##    seat (SHIFT_SEAT);
##  - BRAKE, SHIFT_OUT, OPEN_OUT, UNFOLD, STEP_OUT: getting out is the reverse, after braking to a
##    stop (a driver above `exit_max_speed`) or waiting for one (a passenger), by its own door if
##    clear, else the nearest clear one; it ends standing beside the door (`use.end_ride()`), which
##    then shuts behind it;
##  - STEP_BACK: the car has moved on the way out, and a fighter would step off past a checkpoint's
##    unseen line: it goes back to its seat and chooses a door again, as from BRAKE.
## Nothing interrupts it but death (`abandon`), which leaves the door as it is.

enum Phase {
	WALK,
	OPEN,
	STEP_IN,
	FOLD,
	SEATED,
	SHIFT_SEAT,
	BRAKE,
	SHIFT_OUT,
	OPEN_OUT,
	UNFOLD,
	STEP_OUT,
	STEP_BACK,
	DONE,
}

const VehicleDoor = preload("res://scenes/vehicle/vehicle_door.gd")

## The vehicle ridden.
var vehicle: Node2D
## Who rides.
var character: Node2D
## The door it got in by (its own door, the first choice out) and the seat it holds.
var door: VehicleDoor
var seat: StringName
## Where the ride is, from the walk to the door to the last step out.
var phase := Phase.WALK
## The door it is getting out by.
var _exit_door: VehicleDoor
## A driver braking to a stop before it gets out.
var _braking := false
## Seconds into the walk.
var _clock := 0.0
## The facing during the walk (world).
var _facing := Vector2.RIGHT
## The walk's waypoints (vehicle frame).
var _route: Array[Vector2] = []
## The pose phase under way (a `Pose`, built once): where the character is posed in the vehicle's
## frame, its fold and its heading.
var _pose := Pose.new()


func _init(on: Node2D, who: Node2D, by: VehicleDoor) -> void:
	vehicle = on
	character = who
	door = by
	seat = by.seat
	_facing = who.facing
	_route = _path(vehicle.to_local(who.global_position), by.stand_point(who.radius))


## Step the ride one physics frame.
func step(delta: float) -> void:
	match phase:
		Phase.WALK:
			_walk(delta)
		Phase.OPEN:
			_wait_for_door(delta)
		Phase.STEP_IN:
			if _step_pose(delta):
				_begin_pose(
					Phase.FOLD,
					vehicle.cabin.seat_point(seat),
					VehicleBoardingConfig.fold_time,
					1.0,
					0.0,
				)
		Phase.FOLD:
			if _step_pose(delta):
				_sit()
		Phase.SHIFT_SEAT:
			if _step_pose(delta):
				vehicle.cabin.change_seat(character, &"driver")
				seat = &"driver"
				phase = Phase.SEATED
				_start_if_driving()
		Phase.SEATED:
			_ride(delta)
		Phase.BRAKE:
			_brake(delta)
		_:
			_step_way_out(delta)


## The frames of getting out from the door picked (and nothing once done). A way out lost under the
## body's feet is given up for the seat.
func _step_way_out(delta: float) -> void:
	if _is_way_out_lost():
		_step_back()
	match phase:
		Phase.SHIFT_OUT:
			if _step_pose(delta):
				_open_out()
		Phase.OPEN_OUT:
			_step_pose(delta)
			if _exit_door.is_open():
				_begin_pose(
					Phase.UNFOLD, _exit_door.entry_point(character.radius),
					VehicleBoardingConfig.fold_time, 0.0, _exit_door.outward.angle(),
				)
		Phase.UNFOLD:
			if _step_pose(delta):
				var stand: Vector2 = _exit_door.stand_point(character.radius)
				var posed := _pose.posed
				_begin_pose(
					Phase.STEP_OUT, stand, _step_time(posed, stand), 0.0, (stand - posed).angle()
				)
		Phase.STEP_OUT:
			if _step_pose(delta):
				_step_off()
		Phase.STEP_BACK:
			if _step_pose(delta):
				var fast: bool = vehicle.speed() > VehicleBoardingConfig.exit_max_speed
				_braking = seat == &"driver" and fast
				phase = Phase.BRAKE


## Seated in its seat (the door shut or not), not on its way in or out.
func is_seated() -> bool:
	return phase == Phase.SEATED or phase == Phase.SHIFT_SEAT or phase == Phase.BRAKE


## The ride is over: the character is out (or never got in).
func is_done() -> bool:
	return phase == Phase.DONE


## E while seated: get out (braking first at speed). Ignored on the way in or out.
func request_exit() -> void:
	if phase != Phase.SEATED:
		return
	_braking = seat == &"driver" and vehicle.speed() > VehicleBoardingConfig.exit_max_speed
	phase = Phase.BRAKE


## The character died: its seat is given up where it is, and the door is left as it is.
func abandon() -> void:
	if phase != Phase.DONE:
		vehicle.cabin.release(character)
	phase = Phase.DONE


# --- On the way in ---------------------------------------------------------------------


## Walk round the body to the stand point, then face the door and open it. Given up if the vehicle
## starts moving or the walk does not arrive in time (something stands in the way).
func _walk(delta: float) -> void:
	_clock += delta
	if (vehicle.speed() >= VehicleBoardingConfig.board_max_speed
			or _clock > VehicleBoardingConfig.walk_timeout):
		_give_up()
		return
	var pos: Vector2 = character.global_position
	while not _route.is_empty() and vehicle.to_global(_route[0]).distance_to(pos) < 1.0:
		_route.pop_front()
	character.movement.run_input = false
	if _route.is_empty():
		character.movement.move_input = Vector2.ZERO
		phase = Phase.OPEN
		vehicle.cabin.open_door(door)
		_turn(_to_handle(), delta)
		return
	var to: Vector2 = vehicle.to_global(_route[0]) - pos
	var reach: float = float(character.movement.speed) * delta
	character.movement.move_input = to.normalized() * minf(1.0, to.length() / maxf(reach, 0.001))
	# Looking where it walks, and at the door over the last stretch.
	_turn(to.normalized() if _left_to_walk(pos) > 18.0 else _to_handle(), delta)


## Stand facing the door while it opens; step in once it is open and the character faces it.
func _wait_for_door(delta: float) -> void:
	character.movement.move_input = Vector2.ZERO
	character.movement.run_input = false
	if vehicle.speed() >= VehicleBoardingConfig.board_max_speed:
		_give_up()
		return
	var want := _to_handle()
	_turn(want, delta)
	if door.is_open() and absf(_facing.angle_to(want)) <= VehicleBoardingConfig.face_tolerance:
		_pose.heading = _facing.rotated(-vehicle.global_rotation).angle()
		_pose.posed = vehicle.to_local(character.global_position)
		var entry := door.entry_point(character.radius)
		_begin_pose(Phase.STEP_IN, entry, _step_time(_pose.posed, entry), 0.0, 0.0)


## Folded into the seat: the door shuts behind it, and the engine starts for a driver. A passenger
## with nobody at the wheel slides across to it first.
func _sit() -> void:
	phase = Phase.SEATED
	door.close()
	if seat == &"passenger" and vehicle.cabin.is_free(&"driver"):
		vehicle.cabin.reserve(character, &"driver")
		_begin_pose(
			Phase.SHIFT_SEAT,
			vehicle.cabin.seat_point(&"driver"),
			VehicleBoardingConfig.shift_time,
			1.0,
			0.0,
		)
		return
	_start_if_driving()


## In the driver's seat: start the engine.
func _start_if_driving() -> void:
	if seat == &"driver":
		vehicle.drive.start_engine()


## Give up boarding before the step in: the seat is free again and the door (if it began to open)
## shuts.
func _give_up() -> void:
	character.movement.move_input = Vector2.ZERO
	vehicle.cabin.release(character)
	door.close()
	phase = Phase.DONE


# --- Seated ----------------------------------------------------------------------------


## Ride in the seat; from the driver's seat the character's movement keys are the drive intent.
func _ride(_delta: float) -> void:
	_hold_seat()
	if seat == &"driver":
		var keys: Vector2 = character.movement.move_input
		vehicle.drive_input(character, -keys.y, keys.x, character.movement.run_input)
	character.movement.move_input = Vector2.ZERO
	character.movement.run_input = false


## Sit still in the seat, facing forward.
func _hold_seat() -> void:
	_pose.posed = vehicle.cabin.seat_point(seat)
	_pose.heading = 0.0
	character.use.set_ride_pose(vehicle.to_global(_pose.posed), _world_facing(0.0), 1.0)


# --- On the way out --------------------------------------------------------------------


## Brake to a stop first (a driver above `exit_max_speed`), or wait for the vehicle to slow (a
## passenger); then pick the door. With none clear the character stays in.
func _brake(_delta: float) -> void:
	_hold_seat()
	character.movement.move_input = Vector2.ZERO
	character.movement.run_input = false
	if _braking and vehicle.speed() >= VehicleDriveConfig.stop_speed:
		vehicle.drive.brake_input(character)
		return
	if not _braking and vehicle.speed() > VehicleBoardingConfig.exit_max_speed:
		return
	_braking = false
	_exit_door = vehicle.cabin.exit_door(character, seat, door)
	if _exit_door == null:
		phase = Phase.SEATED
		_start_if_driving()
		return
	if seat == &"driver":
		vehicle.drive.stop_engine()
	if _exit_door.seat != seat:
		_begin_pose(
			Phase.SHIFT_OUT,
			vehicle.cabin.seat_point(_exit_door.seat),
			VehicleBoardingConfig.shift_time,
			1.0,
			0.0,
		)
	else:
		_open_out()


## Open the way out and wait in the seat beside it.
func _open_out() -> void:
	vehicle.cabin.open_door(_exit_door)
	_begin_pose(Phase.OPEN_OUT, _pose.posed, 0.0, 1.0, _pose.heading)


## Whether, part way out, the door it is getting out by now stands a fighter past an unseen line.
func _is_way_out_lost() -> bool:
	return (phase in [Phase.OPEN_OUT, Phase.UNFOLD, Phase.STEP_OUT]
			and _exit_door.is_barred(vehicle, character, character.radius))


## Shut the way out and go back into the seat from wherever the exit has got to.
func _step_back() -> void:
	_exit_door.close()
	var at := vehicle.cabin.seat_point(seat) as Vector2
	_pose.fold_to = _pose.fold
	_begin_pose(Phase.STEP_BACK, at, _step_time(_pose.posed, at), 1.0, 0.0)


## Out and standing beside the door: the seat is free, the door shuts behind it and the character is
## its own again.
func _step_off() -> void:
	phase = Phase.DONE
	vehicle.cabin.release(character)
	_exit_door.close()
	character.use.end_ride()


# --- Poses -----------------------------------------------------------------------------


## Begin pose phase `next`: from where the character is posed to `to` (vehicle frame) in `duration`
## s, the fold easing from where the last pose phase left it (0 before the first) to `fold_to` and
## the facing turning toward `turn_to`.
func _begin_pose(next: Phase, to: Vector2, duration: float, fold_to: float, turn_to: float) -> void:
	phase = next
	_pose.begin(to, duration, fold_to, turn_to)


## Pose the character for this frame of the pose phase (eased in and out); true once the phase is
## over.
func _step_pose(delta: float) -> bool:
	var over := _pose.advance(delta, vehicle.global_rotation)
	character.use.set_ride_pose(
		vehicle.to_global(_pose.posed), _world_facing(_pose.heading), _pose.fold, _pose.stepped
	)
	return over


## How long a step from `a` to `b` (vehicle frame) takes at the stepping pace: its eased peak stays
## under the walk.
func _step_time(a: Vector2, b: Vector2) -> float:
	var pace := maxf(float(character.movement.speed) * VehicleBoardingConfig.step_pace, 1.0)
	return maxf(VehicleBoardingConfig.step_min_time, 1.5 * a.distance_to(b) / pace)


## The world facing of heading `angle` in the vehicle's frame.
func _world_facing(angle: float) -> Vector2:
	return Vector2.from_angle(angle + vehicle.global_rotation)


## Turn the walking character's facing toward `want` (world, unit) no faster than the boarding turn
## rate, through its aim (a standing character faces its aim at once).
func _turn(want: Vector2, delta: float) -> void:
	if want.length_squared() > 0.0001:
		var most := VehicleBoardingConfig.turn_rate * delta
		_facing = _facing.rotated(clampf(_facing.angle_to(want), -most, most)).normalized()
	character.movement.aim_point = character.global_position + _facing * 64.0


## The way from the character to the door's handle (world, unit).
func _to_handle() -> Vector2:
	return (vehicle.to_global(door.handle) - character.global_position).normalized()


## How far is left to walk from `pos` (world) along the route.
func _left_to_walk(pos: Vector2) -> float:
	var total := 0.0
	var at := pos
	for p in _route:
		var w := vehicle.to_global(p)
		total += at.distance_to(w)
		at = w
	return total


# --- The walk round the body -----------------------------------------------------------


## Waypoints (vehicle frame) from `from` to `to` that keep a walker of the character's radius off
## the body: straight when the line misses it, else round one corner of the body or two, whichever
## is shorter.
func _path(from: Vector2, to: Vector2) -> Array[Vector2]:
	var half: Vector2 = ((vehicle.row["size"] as Vector2) * 0.5
			+ Vector2.ONE * (float(character.radius) + VehicleBoardingConfig.walk_margin))
	var straight: Array[Vector2] = [to]
	if not _crosses(from, to, half):
		return straight
	var corners: Array[Vector2] = []
	for c in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]:
		corners.append((half + Vector2.ONE) * c)
	var best: Array[Vector2] = straight
	var best_length := INF
	for i in corners.size():
		var c: Vector2 = corners[i]
		if not _crosses(from, c, half) and not _crosses(c, to, half):
			var length := from.distance_to(c) + c.distance_to(to)
			if length < best_length:
				best_length = length
				best = [c, to]
		for j in [(i + 1) % 4, (i + 3) % 4]:
			var d: Vector2 = corners[j]
			if not _crosses(from, c, half) and not _crosses(d, to, half):
				var length := from.distance_to(c) + c.distance_to(d) + d.distance_to(to)
				if length < best_length:
					best_length = length
					best = [c, d, to]
	return best


## Whether the segment `a`-`b` passes through the inside of the box of half extents `half` about the
## origin.
static func _crosses(a: Vector2, b: Vector2, half: Vector2) -> bool:
	var inner := half - Vector2.ONE * 0.5
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for axis in 2:
		if absf(d[axis]) < 0.000001:
			if a[axis] <= -inner[axis] or a[axis] >= inner[axis]:
				return false
			continue
		var ta := (-inner[axis] - a[axis]) / d[axis]
		var tb := (inner[axis] - a[axis]) / d[axis]
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
		if t0 >= t1:
			return false
	return true


## A pose phase: a timed move of the character in the vehicle's frame, eased in and out, from where
## it is posed to a point, its fold easing and its facing turning toward a heading. The ride keeps
## one (`_pose`) for every pose phase, begun anew by `begin`.
class Pose:
	## Seconds into the pose phase.
	var clock := 0.0
	## The pose phase's length.
	var duration := 0.0
	## The pose phase's path and fold (vehicle frame).
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var fold_from := 0.0
	var fold_to := 0.0
	## The heading (vehicle frame, rad) the facing turns toward.
	var turn_to := 0.0
	## The facing (vehicle frame, rad).
	var heading := 0.0
	## Where the character is posed (vehicle frame): last frame's, for the step the legs take, until
	## `advance` moves it on.
	var posed := Vector2.ZERO
	## This frame's fold, and the motion through the vehicle's frame per s the legs step with
	## (world, less the further they are folded).
	var fold := 0.0
	var stepped := Vector2.ZERO

	## Begin a pose phase: from where the character is posed to `target` (vehicle frame) in `length`
	## s, the fold easing from where the last one left it to `fold_end` and the facing turning
	## toward `heading_end`.
	func begin(target: Vector2, length: float, fold_end: float, heading_end: float) -> void:
		clock = 0.0
		duration = length
		from = posed
		to = target
		fold_from = fold_to
		fold_to = fold_end
		turn_to = heading_end

	## Advance the pose phase by `delta` s in a vehicle turned `turn` (rad, world): the point, the
	## fold, the heading and the legs' step for this frame. True once the phase is over.
	func advance(delta: float, turn: float) -> bool:
		clock += delta
		var k := smoothstep(0.0, 1.0, clampf(clock / maxf(duration, 0.001), 0.0, 1.0))
		var at := from.lerp(to, k)
		fold = lerpf(fold_from, fold_to, k)
		heading = rotate_toward(heading, turn_to, VehicleBoardingConfig.turn_rate * delta)
		# The legs step with the motion through the vehicle's frame, less the further they are
		# folded.
		stepped = (at - posed).rotated(turn) / maxf(delta, 0.001) * (1.0 - fold)
		posed = at
		return clock >= duration and absf(angle_difference(heading, turn_to)) < 0.01
