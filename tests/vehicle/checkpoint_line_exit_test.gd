extends GameTest
## Ticket #344 rule 7: a door that was this side of the unseen line when a fighter chose it may not
## be by the time the fighter steps off. Its car pushed to the line during the exit, the fighter
## gets out by another door, or stays seated when there is none; never past the line, never left
## half out.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## Where a body's centre stops: the line's city face and its radius.
const STOP_Y := -250.0 + 16.0 + 14.0
## The car lies along the line, nose toward +x, its left doors (toward -y) just this side of it.
const PARK := Vector2(20, -125)
## Another car lying right beside it on the city side: no right door can open.
const BESIDE := Vector2(20, -125 + 55 + 55 + 1)
const AWAY := Vector2(0, 700)
const HOMES := { &"invader": Vector2(-190, 950), &"driver": Vector2(-40, 950) }


func describe() -> Dictionary:
	return {
		"name": "A car moved during an exit never puts a fighter past the line",
		"description": "A fighter getting out has its car pushed to the line, or driven on by its "
			+ "civilian driver; it gets out by another door or stays in.",
		"tags": ["checkpoint", "vehicle", "line", "exit"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(PARK.x, PARK.y), 0.0)
	s.vehicle(&"blocker", &"car", Maps.at(AWAY.x, AWAY.y), 0.0)
	s.actor(&"invader", &"puppet", _home(&"invader"), { "faction": Factions.INVADER })
	s.actor(&"driver", &"puppet", _home(&"driver"), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	await Maps.spawn(t)
	var car := t.vehicle(&"car") as Node2D
	# pushed while the door opens, while the body unfolds and on the last step out
	for delay: float in [0.1, 0.5, 0.8, 1.0]:
		await _pushed(t, car, delay)
	await _nowhere_to_go(t, car)
	await _driven_on(t, car)


## The car is pushed to the line `delay` s into the exit: the fighter gets out by a right door.
func _pushed(t: TestContext, car: Node2D, delay: float) -> void:
	if not await _seated(t, car, PARK, 0.0, &"front_left"):
		return
	t.puppet(&"invader").use()
	await t.seconds(delay)
	var fighter := t.actor(&"invader")
	if fighter.use.vehicle() == null:
		t.check(delay >= 1.0, "premise: still getting out %.1f s in" % delay)
	car.linear_velocity = Maps.dir(0, -500)
	await t.seconds(5.0)
	t.check(fighter.use.vehicle() == null, "pushed %.1f s in: the fighter still gets out" % delay)
	_not_past(t, "pushed %.1f s in" % delay)


## Pushed with another car against its city side: no door is left, so the fighter stays seated; it
## gets out once the other car is gone.
func _nowhere_to_go(t: TestContext, car: Node2D) -> void:
	var blocker := t.vehicle(&"blocker") as Node2D
	if not await _seated(t, car, PARK, 0.0, &"front_left"):
		return
	await _to(t, blocker, BESIDE, 0.0)
	var fighter := t.actor(&"invader")
	t.puppet(&"invader").use()
	await t.seconds(0.3)
	car.linear_velocity = Maps.dir(0, -500)
	blocker.linear_velocity = Maps.dir(0, -500)
	await t.seconds(5.0)
	t.check(fighter.use.is_in_vehicle(), "with no door left the fighter is back in its seat")
	t.check(car.engine_state()["running"], "with its engine running again")
	await _to(t, blocker, AWAY, 0.0)
	t.check(await VehicleRide.exit(t, &"invader"), "and gets out once the way is clear")
	_not_past(t, "after waiting in the seat")


## A fighter passenger gets out by a door facing the line while its civilian driver drives on,
## turning toward the line.
func _driven_on(t: TestContext, car: Node2D) -> void:
	await _leave(t, car)
	await _to(t, car, Vector2(60, -125), PI)
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left")
				and await VehicleRide.board_by(t, &"invader", car, &"front_right"),
			"the civilian at the wheel, the fighter beside",
	):
		return
	var fighter := t.actor(&"invader")
	t.puppet(&"invader").use()
	await t.seconds(0.15)
	t.puppet(&"driver").drive(1.0, 1.0, false)
	await t.seconds(2.5)
	t.puppet(&"driver").drive(0.0, 0.0, false)
	await t.seconds(4.0)
	t.check(
		fighter.use.vehicle() == null or fighter.use.is_in_vehicle(),
		"driven on: the fighter is out or seated, not half out",
	)
	if fighter.use.vehicle() == null:
		_not_past(t, "driven on")


## The fighter takes the wheel by `door` of the car parked at `at` turned `turned`.
func _seated(t: TestContext, car: Node2D, at: Vector2, turned: float, door: StringName) -> bool:
	await _leave(t, car)
	await _to(t, car, at, turned)
	return t.require(
		await VehicleRide.board_by(t, &"invader", car, door)
			and await t.until(func(): return car.driver() == t.actor(&"invader"), 3.0),
		"the fighter takes the wheel",
	)


## Get whoever is aboard out, out of harm's way.
func _leave(t: TestContext, car: Node2D) -> void:
	await _to(t, car, Vector2(0, 400), 0.0)
	for id: StringName in [&"invader", &"driver"]:
		if t.actor(id).use.vehicle() != null:
			await VehicleRide.exit(t, id)
		await VehicleRide.place(t, id, _home(id))


func _not_past(t: TestContext, what: String) -> void:
	var y := (Maps.frame().affine_inverse() * (t.actor(&"invader") as Node2D).global_position).y
	t.check(y >= STOP_Y - 2.0, "%s: the fighter is on the city side (%.0f)" % [what, y])


func _home(id: StringName) -> Vector2:
	return Maps.at(HOMES[id].x, HOMES[id].y)


func _to(t: TestContext, car: Node2D, at: Vector2, turned: float) -> void:
	await VehicleRide.move_vehicle(t, car, Maps.at(at.x, at.y), turned)
	car.linear_velocity = Vector2.ZERO
	await t.frames(1)
