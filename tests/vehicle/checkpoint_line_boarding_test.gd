extends GameTest
## Ticket #344 rule 7: a fighter never ends past the line by a car. It is refused every door of a
## car astride the line or beyond it; a car it leaves at the line lets it out on the city side, by
## another door if the nearest stands past the line. A car astride when it stops being allowed (its
## civilian got out) passes until clear, never flung or stuck, and is stopped again once clear.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
const LINE_Y := -250.0
const HALF_LENGTH := 110.0
const HALF_WIDTH := 55.0
const PARK := Vector2(-90, 800)
## Where each character waits, out of every door's way.
const HOMES := { &"invader": Vector2(-190, 950), &"driver": Vector2(-40, 950) }
const CITY := Vector2(75, 250)


func describe() -> Dictionary:
	return {
		"name": "A car at the unseen line never takes a fighter across",
		"description": "A fighter cannot board a car astride or past the line, gets out on the "
			+ "city side, and a car astride when its civilian leaves it drives clear "
			+ "and is stopped again.",
		"tags": ["checkpoint", "vehicle", "line", "board"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(CITY.x, CITY.y), -PI * 0.5)
	s.actor(&"invader", &"puppet", _home(&"invader"), { "faction": Factions.INVADER })
	s.actor(&"driver", &"puppet", _home(&"driver"), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	# the arms up, as they are for a civilian's car: a car astride the line reaches under them
	if not await _board(t, car, &"driver", &"front_left"):
		return
	for arm: CheckpointPart in [checkpoint.arm_in, checkpoint.arm_out]:
		t.check(arm.request_open(car), "%s opens for the civilian" % arm.name)
	await t.seconds(1.2)
	await _to(t, car, PARK, -PI * 0.5)
	if not t.require(await VehicleRide.exit(t, &"driver"), "the civilian gets out again"):
		return
	await VehicleRide.place(t, &"driver", _home(&"driver"))
	await _gets_out_on_the_city_side(t, car)
	await _exit_past_the_line(t, car)
	await _rests_against(t, car)
	await _astride(t, car)
	await _past(t, car)
	await _clears(t, car)


## A fighter's car driven to the line: getting out leaves the fighter on the city side.
func _gets_out_on_the_city_side(t: TestContext, car: Node2D) -> void:
	if not await _board(t, car, &"invader", &"front_left"):
		return
	await _to(t, car, CITY, -PI * 0.5)
	await _drive(t, &"invader", 3.0)
	t.check(await VehicleRide.exit(t, &"invader"), "the fighter gets out at the line")
	_on_city_side(t, "after getting out at the line")


## A car lying along the line, its left doors (toward -y) past it: the fighter gets out by a right
## one, on the city side.
func _exit_past_the_line(t: TestContext, car: Node2D) -> void:
	# nose toward +x, the body's far side just short of the line
	var at := Vector2(20, LINE_Y + 16.0 + 55.0 + 2.0)
	await _to(t, car, PARK, -PI * 0.5)
	if not t.require(
			await VehicleRide.board_by(t, &"invader", car, &"front_right")
				and await t.until(func(): return car.driver() == t.actor(&"invader"), 3.0),
			"the fighter gets in and slides to the wheel",
	):
		return
	await _to(t, car, at, 0.0)
	t.check(await VehicleRide.exit(t, &"invader"), "the fighter gets out beside the line")
	_on_city_side(t, "with the near door past the line")


## A car resting against the line, a hair into it, is not across it: a fighter still gets back in,
## and after a civilian has got in and out the line still stops it.
func _rests_against(t: TestContext, car: Node2D) -> void:
	var rest := LINE_Y + 16.0 + HALF_LENGTH
	await _to(t, car, Vector2(75, rest + 10.0), -PI * 0.5)
	car.linear_velocity = Maps.dir(0, -200)
	await t.seconds(2.0)
	var gap := _own(car).y - rest
	if not t.require(absf(gap) < 1.5, "the car rests against the line (gap %.3f)" % gap):
		return
	var boarded: bool = await VehicleRide.board_by(t, &"invader", car, &"front_left")
	t.check(boarded, "a fighter gets into a car resting against the line (gap %.3f)" % gap)
	if boarded:
		t.check(await VehicleRide.exit(t, &"invader"), "and gets out again")
	await VehicleRide.place(t, &"invader", _home(&"invader"))
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left")
				and await t.until(func(): return car.driver() == t.actor(&"driver"), 3.0),
			"the civilian takes the wheel of the car at the line",
	):
		return
	if not t.require(await VehicleRide.exit(t, &"driver"), "and gets out"):
		return
	await VehicleRide.place(t, &"driver", _home(&"driver"))
	gap = _own(car).y - rest
	car.linear_velocity = Maps.dir(0, -500)
	await t.seconds(1.5)
	t.check(
		_own(car).y >= rest - 6.0,
		"a car that rested on the line is still stopped (gap %.3f, at %.0f)" % [gap, _own(car).y],
	)


## A civilian leaves its car astride the line: the fighter cannot board it, and it is not flung.
func _astride(t: TestContext, car: Node2D) -> void:
	if not await _drive_out_to(t, car, LINE_Y):
		return
	var rest := car.global_position
	await t.seconds(1.0)
	t.check(car.global_position.distance_to(rest) < 2.0, "the empty car astride is not flung")
	await _refused(t, car, "astride the line")


## A civilian leaves its car lying along the line, wholly past it but within reach across it: the
## fighter cannot board it.
func _past(t: TestContext, car: Node2D) -> void:
	if not await _drive_out_to(t, car, LINE_Y - 16.0 - HALF_WIDTH - 2.0, 0.0):
		return
	await _refused(t, car, "wholly past the line")


## An empty car astride drives clear each way, and is stopped once clear on the city side.
func _clears(t: TestContext, car: Node2D) -> void:
	if not await _drive_out_to(t, car, LINE_Y):
		return
	var y := _own(car).y
	car.linear_velocity = Maps.dir(0, 420)
	await t.seconds(2.0)
	t.check(
		_own(car).y > LINE_Y + 16.0 + HALF_LENGTH,
		"it rolls clear to the city (%.0f)" % _own(car).y,
	)
	car.linear_velocity = Maps.dir(0, -700)
	await t.seconds(1.5)
	t.check(
		_own(car).y >= LINE_Y + 16.0 + HALF_LENGTH - 6.0,
		"and is stopped by the line again (from %.0f, at %.0f)" % [y, _own(car).y],
	)
	if not await _drive_out_to(t, car, LINE_Y):
		return
	car.linear_velocity = Maps.dir(0, -420)
	await t.seconds(2.0)
	t.check(
		_own(car).y < LINE_Y - 16.0 - HALF_LENGTH,
		"astride again, it rolls clear beyond (%.0f)" % _own(car).y,
	)


## The civilian boards in the city and the car is taken out until its centre is at `y`, turned
## `turned` (nose out of the district by default), then the civilian gets out.
func _drive_out_to(t: TestContext, car: Node2D, y: float, turned := -PI * 0.5) -> bool:
	if not await _board(t, car, &"driver", &"front_left"):
		return false
	await _to(t, car, Vector2(75, y + 40.0), turned)
	await _to(t, car, Vector2(75, y), turned)
	if not t.require(await VehicleRide.exit(t, &"driver"), "the civilian gets out"):
		return false
	await VehicleRide.place(t, &"driver", _home(&"driver"))
	return true


## The fighter, on the city side as near each door as the line lets it, gets no prompt and cannot
## get in.
func _refused(t: TestContext, car: Node2D, where: String) -> void:
	var fighter := t.actor(&"invader") as Node2D
	for door: StringName in [&"front_left", &"front_right", &"rear_left", &"rear_right"]:
		var point := VehicleFrame.stand_point(car, door)
		point.y = maxf(point.y, Maps.at(0, LINE_Y + 16.0 + 14.0).y)
		await VehicleRide.place(t, &"invader", point)
		t.puppet(&"invader").aim_at(car)
		await t.frames(3)
		t.check(
			fighter.use.interact_target().is_empty(), "no prompt by %s of a car %s" % [door, where]
		)
		t.puppet(&"invader").use()
		await t.seconds(0.6)
		t.check(fighter.use.vehicle() == null, "cannot board by %s a car %s" % [door, where])


func _on_city_side(t: TestContext, what: String) -> void:
	var y := _own(t.actor(&"invader")).y
	t.check(
		y >= LINE_Y + 16.0 + 14.0 - 2.0,
		"the fighter is on the city side %s (%.0f)" % [what, y],
	)


## `id` gets in by `door` and takes the wheel.
func _board(t: TestContext, car: Node2D, id: StringName, door: StringName) -> bool:
	await _to(t, car, PARK, -PI * 0.5)
	return t.require(
		await VehicleRide.board_by(t, id, car, door) and car.driver() == t.actor(id),
		"%s takes the wheel" % id,
	)


func _home(id: StringName) -> Vector2:
	return Maps.at(HOMES[id].x, HOMES[id].y)


func _to(t: TestContext, car: Node2D, at: Vector2, turned: float) -> void:
	await VehicleRide.move_vehicle(t, car, Maps.at(at.x, at.y), turned)
	car.linear_velocity = Vector2.ZERO
	await t.frames(1)


func _drive(t: TestContext, id: StringName, seconds: float) -> void:
	t.puppet(id).drive(1.0, 0.0, false)
	await t.seconds(seconds)
	t.puppet(id).drive(0.0, 0.0, false)


func _own(node: Node) -> Vector2:
	return Maps.frame().affine_inverse() * (node as Node2D).global_position
