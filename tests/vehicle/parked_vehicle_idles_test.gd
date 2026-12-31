extends GameTest
## Issue #346 rule 10: a vehicle asleep, engine off, doors still, does no per-frame work
## (`is_physics_processing()` false) and reads as stood still for good until it first moves
## (`still_for()`); boarding, a shot, a blast, a shove and another vehicle running into it wake it,
## and it goes back to doing nothing once all is at rest again.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## A still time no run of the test could reach: "from the start" reads as longer than any.
const FOR_GOOD := 1.0e6
## The shove, an impulse that rolls a car well over its stop speed.
const SHOVE := 60_000.0
## A shot's height (px) that meets a car's bodywork: under its belt.
const BODY_HEIGHT := 25.0


func describe() -> Dictionary:
	return {
		"name": "A parked vehicle does no per-frame work",
		"description": "Cars and a van at rest do nothing each frame; boarding, a shot, a blast, "
			+ "a shove and a ramming wake them, and they idle again once all is still.",
		"tags": ["vehicle", "car", "van", "sleep", "perf"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 2400, 1400), { "floor": "concrete" })
	s.vehicle(&"car", &"car", Vector2(500, 300))
	s.vehicle(&"van", &"van", Vector2(500, 900))
	s.vehicle(&"ram", &"car", Vector2(1500, 900), PI)
	s.vehicle(&"shot", &"car", Vector2(1500, 300))
	s.actor(&"rider", &"puppet", Vector2(150, 100))
	s.actor(&"shooter", &"puppet", Vector2(1500, 80), { "start_slot": 3 })


func run(t: TestContext) -> void:
	if not Probe.ready(t, &"car", [&"rider"]):
		return
	await t.seconds(0.5)
	for id: StringName in [&"car", &"van", &"ram", &"shot"]:
		var v := t.vehicle(id)
		t.check(not v.is_physics_processing(), "the parked %s does nothing each frame" % id)
		t.check(v.still_for() > FOR_GOOD, "the %s has stood still from the start" % id)
	await _passenger(t)
	await _driver(t)
	await _shot(t)
	await _blast(t)
	await _shoved_and_rammed(t)


## A passenger wakes the car it boards and gets out of; seated with the engine off and the door
## shut, the car idles again with someone aboard.
func _passenger(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	var rider := t.actor(&"rider")
	if not t.require(
		await VehicleRide.board_by(t, &"rider", car, &"rear_left"), "the rider boards in the back",
	):
		return
	t.check(
		await t.until(func(): return Probe.open_of(car, &"rear_left") == 0.0, 3.0),
		"the door shuts behind the rider",
	)
	await t.seconds(1.0)
	t.check(rider.use.is_in_vehicle(), "premise: the rider is still seated")
	t.check(not car.is_physics_processing(), "a car with only a passenger and shut doors idles")
	t.check(car.still_for() > FOR_GOOD, "it has not moved")
	t.check(await VehicleRide.exit(t, &"rider"), "the rider gets out")
	t.check(
		await t.until(func(): return Probe.open_of(car, &"rear_left") == 0.0, 3.0),
		"the door it left by shuts",
	)
	await t.seconds(1.0)
	t.check(not car.is_physics_processing(), "and the car idles again")


## A driver's engine keeps the car working though nothing moves; it idles once left.
func _driver(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
		await VehicleRide.board_by(t, &"rider", car, &"front_left"), "the rider takes the wheel",
	):
		return
	await t.seconds(2.0)
	t.check(car.engine_state()["running"], "premise: the engine runs")
	t.check(car.is_physics_processing(), "a car with its engine running works each frame")
	t.check(car.still_for() > FOR_GOOD, "and still reads as stood still from the start")
	t.check(await VehicleRide.exit(t, &"rider"), "the driver gets out")
	await t.seconds(3.0)
	t.check(not car.is_physics_processing(), "left, shut and engine off, it idles")


## A shot wakes a parked car.
func _shot(t: TestContext) -> void:
	var car := t.vehicle(&"shot") as Node2D
	var shooter := t.puppet(&"shooter")
	shooter.aim_at(car, BODY_HEIGHT)
	await t.seconds(0.3)
	t.require(not car.is_physics_processing(), "premise: the car idles before the shot")
	shooter.shoot()
	t.check(
		await t.until(func(): return car.is_physics_processing(), 1.0), "a shot wakes the car",
	)
	await t.seconds(4.0)
	t.check(not car.is_physics_processing(), "and it idles again")


## A blast's shove wakes a parked van.
func _blast(t: TestContext) -> void:
	var van := t.vehicle(&"van") as Node2D
	var blast := BlastHit.new()
	blast.impulse = SHOVE
	blast.away = Vector2.RIGHT
	blast.height = 20.0
	blast.from = van.global_position - Vector2(200, 0)
	t.require(not van.is_physics_processing(), "premise: the van idles before the blast")
	van.take_blast(blast)
	t.check(
		await t.until(func(): return van.is_physics_processing(), 0.5), "a blast wakes the van",
	)
	t.check(
		await t.until(func(): return not van.is_physics_processing(), 8.0), "and it idles again",
	)


## A shove wakes a car, which the view then does not remember until it rests, and `still_for()`
## counts from when it came to rest. A car rolling into the van wakes the van.
func _shoved_and_rammed(t: TestContext) -> void:
	var car := t.vehicle(&"car") as Node2D
	var from := car.global_position
	Knockback.push(car, Vector2(SHOVE, 0.0))
	if not t.require(
		await t.until(func(): return car.is_physics_processing() and car.speed() > 1.0, 0.5),
		"a shove wakes the car and rolls it",
	):
		return
	await t.frames(2)  # the vehicle's own step of the frame has run
	t.check(car.still_for() == 0.0, "rolling, it has not stood still")
	t.check(
		car.visibility_layer == ViewLayers.MOVING, "rolling, the view does not remember it",
	)
	if not t.require(await t.until(func(): return car.speed() < 1.0, 8.0), "it comes to rest"):
		return
	t.require(car.global_position.distance_to(from) > 5.0, "premise: it rolled")
	await t.seconds(2.0)
	t.check(
		absf(car.still_for() - 2.0) < 0.2, "it has stood still 2 s (%.2f)" % car.still_for(),
	)
	t.check(not car.is_physics_processing(), "at rest it idles again")
	t.check(car.visibility_layer == ViewLayers.WORLD, "and the view remembers it")

	var van := t.vehicle(&"van") as Node2D
	var ram := t.vehicle(&"ram") as Node2D
	t.require(not van.is_physics_processing(), "premise: the van idles before it is rammed")
	await VehicleRide.move_vehicle(t, ram, van.global_position + Vector2(300, 0), PI)
	ram.set("linear_velocity", Vector2(-200, 0))
	t.check(
		await t.until(func(): return van.is_physics_processing(), 4.0),
		"a car running into it wakes the van",
	)
	await t.seconds(10.0)
	t.check(
		not van.is_physics_processing() and not ram.is_physics_processing(),
		"both idle once they are at rest",
	)
