extends GameTest
## Ticket #344 rule 7: the unseen line stops every vehicle the arm would refuse, with the arms up: a
## car driven by the player, a defender or an invader, one carrying any of them as a passenger (one
## tailgating a civilian's car too) and an empty one, however fast. A civilian-driven car passes.
## Stopping there is no crash: no crash event, no dent, nobody hurt.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## Where a car's centre stops: the line's city face and half its length.
const STOP_Y := -250.0 + 16.0 + 110.0
## Where a car's centre is once it is through: its tail beyond the line.
const THROUGH := -380.0
const FIGHTERS := [&"player", &"defender", &"invader"]
const START := Vector2(75, 250)
const PARK := Vector2(-90, 800)
## The lead car's own spot, beside it: two vehicles never stand in one place.
const LEAD_PARK := Vector2(150, 800)
## Where each character waits, out of every door's way.
const HOMES := {
	&"player": Vector2(-190, 950), &"defender": Vector2(-140, 950),
	&"invader": Vector2(-90, 950), &"driver": Vector2(-40, 950), &"leader": Vector2(10, 950),
}


func describe() -> Dictionary:
	return {
		"name": "The unseen line stops vehicles a fighter is aboard, and empty ones",
		"description": "Fighter-driven cars, cars with a fighter passenger (one tailgating) and "
			+ "empty cars stop at the line with the arms up; a civilian's car drives through.",
		"tags": ["checkpoint", "vehicle", "line"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(START.x, START.y), -PI * 0.5)
	s.vehicle(&"lead_car", &"car", Maps.at(LEAD_PARK.x, LEAD_PARK.y), -PI * 0.5)
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"player", &"puppet", _home(&"player"))
	s.actor(&"defender", &"puppet", _home(&"defender"), { "faction": Factions.HOUSEHOLD })
	s.actor(&"invader", &"puppet", _home(&"invader"), { "faction": Factions.INVADER })
	s.actor(&"driver", &"puppet", _home(&"driver"), civilian)
	s.actor(&"leader", &"puppet", _home(&"leader"), civilian)


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	var lead_car := t.vehicle(&"lead_car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"leader", lead_car, &"front_left")
				and lead_car.driver() == t.actor(&"leader"),
			"a civilian takes the wheel of the lead car",
	):
		return
	for arm: CheckpointPart in [checkpoint.arm_in, checkpoint.arm_out]:
		t.check(arm.request_open(lead_car), "%s opens" % arm.name)
	await t.seconds(1.2)
	for id: StringName in FIGHTERS:
		await _driven_by(t, car, id)
		await _with_passenger(t, car, id)
	await _tailgating(t, car, lead_car)
	await _empty(t, car)
	await _civilian(t, car)
	_unharmed(t, [car, lead_car])


## Nothing that ran into the line crashed, dented or hurt anyone. A civilian's car, once through,
## ends against the arena's far wall: that crash is well past the line.
func _unharmed(t: TestContext, cars: Array) -> void:
	var crashes := t.events_of(&"vehicle", func(d): return d.get("stage") == &"crash")
	var at_line := crashes.filter(
		func(d): return (Maps.frame().affine_inverse() * (d["position"] as Vector2)).y > THROUGH,
	)
	t.expect_eq(at_line.size(), 0, "no crash at the line")
	for car: Node2D in cars:
		t.expect_eq(car.hit_marks().size(), 0, "%s: no dent" % car.name)
	for id: StringName in HOMES:
		var health: Variant = t.actor(id).health
		t.expect_eq(health.current, health.maximum, "%s is unhurt" % id)


## Fighter `id` at the wheel drives flat out at the line and is stopped.
func _driven_by(t: TestContext, car: Node2D, id: StringName) -> void:
	if not await _board(t, car, id, &"front_left"):
		return
	await _to(t, car, START)
	await _drive(t, id, 3.0)
	_stopped(t, car, "a car %s drives" % id)
	await _leave(t, car, [id])


## A civilian at the wheel and fighter `id` beside: stopped all the same.
func _with_passenger(t: TestContext, car: Node2D, id: StringName) -> void:
	if not await _board(t, car, &"driver", &"front_left"):
		return
	if not await _board(t, car, id, &"front_right"):
		return
	await _to(t, car, START)
	await _drive(t, &"driver", 3.0)
	_stopped(t, car, "a car with %s aboard" % id)
	await _leave(t, car, [id, &"driver"])


## A fighter's car close behind a civilian's, through open arms: the civilian passes, it does not.
func _tailgating(t: TestContext, car: Node2D, lead_car: Node2D) -> void:
	if not await _board(t, car, &"invader", &"front_left"):
		return
	await _to(t, lead_car, Vector2(75, 120))
	await _to(t, car, Vector2(75, 380))
	var lead := t.puppet(&"leader")
	var tail := t.puppet(&"invader")
	lead.drive(1.0, 0.0, false)
	tail.drive(1.0, 0.0, false)
	await t.seconds(3.0)
	lead.drive(0.0, 0.0, false)
	tail.drive(0.0, 0.0, false)
	t.check(_own(lead_car).y < THROUGH, "the civilian's car passes (%.0f)" % _own(lead_car).y)
	_stopped(t, car, "the car tailgating it")
	await _to(t, lead_car, LEAD_PARK)
	await _leave(t, car, [&"invader"])


## A parked, empty car thrown at the line, at a car's top speed and well over it, ends on the city
## side. It may rebound, so how near it came is the closest it got.
func _empty(t: TestContext, car: Node2D) -> void:
	for speed: float in [500.0, 1280.0, 3000.0]:
		await _to(t, car, START)
		car.linear_velocity = Maps.dir(0, -speed)
		var nearest := _own(car).y
		for i in 90:
			await t.frames(1)
			nearest = minf(nearest, _own(car).y)
		var y := _own(car).y
		t.check(y >= STOP_Y - 6.0, "an empty car at %.0f px/s ends this side (%.0f)" % [speed, y])
		t.check(nearest <= STOP_Y + 30.0, "and reached the line (nearest %.0f)" % nearest)


## A civilian-driven car drives straight through.
func _civilian(t: TestContext, car: Node2D) -> void:
	if not await _board(t, car, &"driver", &"front_left"):
		return
	await _to(t, car, START)
	await _drive(t, &"driver", 3.0)
	t.check(_own(car).y < THROUGH, "a civilian's car passes (%.0f)" % _own(car).y)


## `id` gets in by `door`, and into the seat in front of it.
func _board(t: TestContext, car: Node2D, id: StringName, door: StringName) -> bool:
	await _to(t, car, PARK)
	var seat := &"driver" if door == &"front_left" else &"passenger"
	return t.require(
		await VehicleRide.board_by(t, id, car, door) and Maps.holder(car, seat) == t.actor(id),
		"%s takes the %s seat" % [id, seat],
	)


func _leave(t: TestContext, car: Node2D, ids: Array) -> void:
	await _to(t, car, PARK)
	for id: StringName in ids:
		t.check(await VehicleRide.exit(t, id), "%s gets out" % id)
		await VehicleRide.place(t, id, _home(id))


## Stand the car at own point `at`, nose out of the district, at rest.
func _to(t: TestContext, car: Node2D, at: Vector2) -> void:
	await VehicleRide.move_vehicle(t, car, Maps.at(at.x, at.y), -PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	await t.frames(1)


func _drive(t: TestContext, id: StringName, seconds: float) -> void:
	t.puppet(id).drive(1.0, 0.0, false)
	await t.seconds(seconds)
	t.puppet(id).drive(0.0, 0.0, false)


## The car is on the city side of the line, up against it.
func _stopped(t: TestContext, car: Node2D, what: String) -> void:
	var y := _own(car).y
	t.check(y >= STOP_Y - 6.0, "%s does not cross the line (centre at %.0f)" % [what, y])
	t.check(y <= STOP_Y + 30.0, "%s reaches the line (centre at %.0f)" % [what, y])


func _home(id: StringName) -> Vector2:
	return Maps.at(HOMES[id].x, HOMES[id].y)


func _own(car: Node2D) -> Vector2:
	return Maps.frame().affine_inverse() * car.global_position
