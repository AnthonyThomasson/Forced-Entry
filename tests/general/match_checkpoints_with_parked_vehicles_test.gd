extends GameTest
## Ticket #344 with #346's parked vehicles (`docs/vehicles.md` V9): in a district match, a parked
## car and a parked van that a civilian drives out through a checkpoint are stopped at its unseen
## line when the human player takes them by Space and drives at it with the arm up (rule 7); and
## in that match a civilian still walks through every gate, both ways. The walk is from gate point
## to gate point with the vehicles in their bays, none in the walker's way, so it does not show a
## walker getting round one (`navigation/checkpoint_car_left_stopped` does).

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Ways := preload("res://tests/_worldgen/checkpoint_ways.gd")
const SEED := 7
## Enough parked vehicles for a van among them.
const PARKED := 40
## How far (px) short of the line a vehicle's nose starts.
const RUN_UP := 120.0


func describe() -> Dictionary:
	return {
		"name": "Checkpoints in a match with parked vehicles",
		"description": "District match with parked vehicles: a civilian drives a parked car and "
			+ "a van out through a raised arm, the player in the same one stops at the line, and "
			+ "a civilian walks through each gate.",
		"tags": ["setup", "match", "vehicle", "parking", "player", "input", "district",
			"checkpoint"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.von_down()
	s.declared_match({
		"vehicles": PARKED,
		"defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": 0,
		"human": { "actor": &"you", "side": &"defender" },
	})
	s.actor(&"you", &"player", Vector2(0, -40))
	s.actor(&"driver", &"puppet", Vector2(60, -40), { "faction": Factions.CIVILIAN })
	s.actor(&"walker", &"puppet", Vector2(-60, -40), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	var built := Ways.standing(t.world.match_handle.district)
	# a road with parking: its lanes take a van
	var wide := built.filter(
		func(c: Checkpoint) -> bool: return float(c.record["half"]) > 100.0,
	)
	if not t.require(not wide.is_empty(), "premise: a checkpoint on a road that takes a van"):
		return
	for kind: StringName in [&"car", &"van"]:
		var parked: Array = t.world.match_handle.vehicles().filter(
			func(v: Node2D) -> bool: return v.get("kind") == kind,
		)
		if not t.require(not parked.is_empty(), "premise: a %s is parked" % kind):
			return
		var bay: Vector2 = parked[0].global_position
		var turned: float = parked[0].global_rotation
		if not await _through_with_a_civilian(t, wide[0], parked[0]):
			return
		if not await _stopped_with_the_player(t, wide[0], parked[0]):
			return
		await VehicleRide.move_vehicle(t, parked[0], bay, turned)
	for checkpoint: Checkpoint in built:
		await Ways.walk_through(t, checkpoint, "place %d" % checkpoint.record["place"])


## The control: the civilian takes `vehicle` out through the raised arm, and leaves it up.
func _through_with_a_civilian(t: TestContext, checkpoint: Checkpoint, vehicle: Node2D) -> bool:
	var kind: String = vehicle.get("kind")
	await _to_the_line(t, checkpoint, vehicle)
	if not t.require(
			await VehicleRide.board_by(t, &"driver", vehicle, &"front_left")
				and vehicle.driver() == t.actor(&"driver"),
			"the civilian takes the parked %s" % kind,
	):
		return false
	t.check(checkpoint.arm_out.request_open(vehicle), "the arm opens for the civilian's %s" % kind)
	await t.seconds(1.2)
	var puppet := t.puppet(&"driver")
	puppet.drive(1.0, 0.0, false)
	var past := _line_y(checkpoint) - _half_length(vehicle) - 40.0
	var through := await t.until(func(): return Ways.own(checkpoint, vehicle).y < past, 5.0)
	puppet.drive(0.0, 0.0, false)
	t.check(through, "the civilian drives the %s out (%v)" % [kind, Ways.own(checkpoint, vehicle)])
	vehicle.linear_velocity = Vector2.ZERO
	await t.seconds(0.5)
	if not t.require(await VehicleRide.exit(t, &"driver"), "and gets out"):
		return false
	await VehicleRide.place(t, &"driver", Vector2(60, -40))
	var shut := func(): return vehicle.doors().all(func(d): return d["open"] == 0.0)
	return t.require(await t.until(shut, 3.0), "its door shuts behind them")


## The player takes `vehicle` by Space and drives at the checkpoint, the arm still up.
func _stopped_with_the_player(t: TestContext, checkpoint: Checkpoint, vehicle: Node2D) -> bool:
	var kind: String = vehicle.get("kind")
	await _to_the_line(t, checkpoint, vehicle)
	var you := t.actor(&"you")
	you.global_position = VehicleFrame.stand_point(vehicle, &"front_left")
	await t.seconds(0.3)
	Input.action_press(Keybinds.INTERACT)
	await t.frames(2)
	Input.action_release(Keybinds.INTERACT)
	if not t.require(
			await t.until(func(): return you.use.is_in_vehicle(), 6.0),
			"Space gets the player into the %s" % kind,
	):
		return false
	t.expect_eq(Probe.seat_of(vehicle, you), &"driver", "at its wheel")
	t.check(checkpoint.arm_out.is_open(), "premise: the arm is up")
	Input.action_press(Keybinds.MOVE_UP)
	await t.seconds(3.0)
	Input.action_release(Keybinds.MOVE_UP)
	var y := Ways.own(checkpoint, vehicle).y
	var stop := _line_y(checkpoint) + _half_length(vehicle)
	stop += CheckpointPartConfig.line_thickness * 0.5
	t.check(
		y >= stop - 6.0,
		"the player's %s does not cross the line (%.0f, %.0f)" % [kind, y, stop],
	)
	t.check(y <= stop + 30.0, "and reaches it (%.0f, %.0f)" % [y, stop])
	Input.action_press(Keybinds.INTERACT)
	await t.frames(2)
	Input.action_release(Keybinds.INTERACT)
	return t.require(
		await t.until(func(): return you.use.vehicle() == null, 8.0), "the player gets out",
	)


## Stand `vehicle` in the lane out, nose to the checkpoint, `RUN_UP` px short of the line.
func _to_the_line(t: TestContext, checkpoint: Checkpoint, vehicle: Node2D) -> void:
	var y := (_line_y(checkpoint) + _half_length(vehicle)
			+ CheckpointPartConfig.line_thickness * 0.5 + RUN_UP)
	var lane := float(checkpoint.record["half"]) * 0.5
	var at: Vector2 = checkpoint.record["frame"] * Vector2(lane, y)
	await VehicleRide.move_vehicle(
		t,
		vehicle,
		at,
		(checkpoint.record["outward"] as Vector2).angle(),
	)
	vehicle.linear_velocity = Vector2.ZERO
	await t.frames(2)


func _line_y(checkpoint: Checkpoint) -> float:
	return checkpoint.record["line_y"]


func _half_length(vehicle: Node2D) -> float:
	return (VehicleConfig.kinds[vehicle.get("kind")]["size"] as Vector2).x * 0.5
