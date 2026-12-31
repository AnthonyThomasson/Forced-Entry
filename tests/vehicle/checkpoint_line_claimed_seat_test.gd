extends GameTest
## Ticket #344 rules 6 and 7: a car is civilian-driven only once a civilian sits at its wheel. While
## one is still walking to the door the arms stay down for it and the line stops it; one really
## driving, braking to get out too, is never stopped on the way through.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const LINE_Y := -250.0
const HALF_LENGTH := 110.0
## The car's centre with its nose 1 px short of the line.
const AT_LINE := Vector2(75, LINE_Y + 16.0 + HALF_LENGTH + 1.0)


func describe() -> Dictionary:
	return {
		"name": "A car is a civilian's to drive only once one sits at its wheel",
		"description": "A civilian walking to a car opens no arm and lifts no line; a civilian "
			+ "driving through and braking astride the line is let pass all the way.",
		"tags": ["checkpoint", "vehicle", "line", "board"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(AT_LINE.x, AT_LINE.y), -PI * 0.5)
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"driver", &"puppet", Maps.at(-150, 500), civilian)


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	await _walking_to_it(t, checkpoint, car)
	await _driving_through(t, checkpoint, car)
	await _getting_out(t, checkpoint, car)


## The civilian is on its way in, the seat claimed: no arm opens, and the car shoved at the line
## stops.
func _walking_to_it(t: TestContext, checkpoint: Checkpoint, car: Node2D) -> void:
	var driver := t.actor(&"driver")
	var door := VehicleFrame.stand_point(car, &"front_left")
	await VehicleRide.place(t, &"driver", door)
	t.puppet(&"driver").use()
	await t.seconds(0.2)
	if not t.require(
			car.driver() == driver and not driver.use.is_in_vehicle(),
			"premise: the seat is claimed and the civilian not yet in it",
	):
		return
	t.check(not checkpoint.arm_in.request_open(car), "no arm opens for a car nobody sits in yet")
	# slower than what would end the boarding
	car.linear_velocity = Maps.dir(0, -19)
	await t.seconds(1.5)
	var nose := _own(car).y - HALF_LENGTH
	t.check(nose >= LINE_Y + 16.0 - 3.0, "and the line stops it (nose at %.1f)" % nose)


## The civilian drives it through, asks to get out as it crosses, and brakes to a stop: let pass
## from the first frame at the wheel to the last.
func _driving_through(t: TestContext, checkpoint: Checkpoint, car: Node2D) -> void:
	await t.seconds(1.0)
	await VehicleRide.move_vehicle(t, car, Maps.at(75, 100), -PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	if t.actor(&"driver").use.vehicle() != null:
		await VehicleRide.exit(t, &"driver")
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"),
			"the civilian sits down",
	):
		return
	for arm: CheckpointPart in [checkpoint.arm_in, checkpoint.arm_out]:
		t.check(arm.request_open(car), "%s opens for the civilian at the wheel" % arm.name)
	await t.seconds(1.2)
	var barred := [0]
	var sample := func() -> void:
		if not Passage.vehicle_may_pass(car):
			barred[0] += 1
	t.puppet(&"driver").drive(1.0, 0.0, false)
	await t.until(
		func():
			sample.call()
			return _own(car).y < LINE_Y,
		6.0,
	)
	t.puppet(&"driver").drive(0.0, 0.0, false)
	t.puppet(&"driver").use()
	await t.until(
		func():
			sample.call()
			return car.speed() < 20.0,
		4.0,
	)
	var y := _own(car).y
	t.check(y < LINE_Y, "it drove on into the line (centre at %.0f)" % y)
	t.check(barred[0] <= 0, "and was never barred at the wheel (%d frames)" % barred[0])


## The civilian is on its way out, the seat still held: no arm opens for it any more.
func _getting_out(t: TestContext, checkpoint: Checkpoint, car: Node2D) -> void:
	var driver := t.actor(&"driver")
	await t.until(func(): return driver.use.vehicle() == null, 8.0)
	await VehicleRide.move_vehicle(t, car, Maps.at(75, 100), -PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"),
			"the civilian sits down again",
	):
		return
	t.puppet(&"driver").use()
	await t.seconds(0.3)
	if not t.require(
			car.driver() == driver and not driver.use.is_in_vehicle(),
			"premise: on its way out, the seat still its own",
	):
		return
	for arm: CheckpointPart in [checkpoint.arm_in, checkpoint.arm_out]:
		t.check(not arm.request_open(car), "%s refuses a driver getting out" % arm.name)


func _own(who: Node) -> Vector2:
	return Maps.frame().affine_inverse() * (who as Node2D).global_position
