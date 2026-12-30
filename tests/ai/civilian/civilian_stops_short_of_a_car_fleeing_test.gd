extends GameTest
## #346, docs/civilians.md CV17: running straight away from a shot, a civilian never shoves a car
## lying across its way: it bends round it or stops short of it.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const Cars := preload("res://tests/_ai/civilian_car_probe.gd")
## Where it stands, the car broadside between it and the block, and the gunman beyond it on the
## road, in the ring's frame: straight away is toward the block, into the car.
const START := Vector2(0, 200)
const BROADSIDE := Vector2(0, 110)
const GUNMAN := Vector2(0, 420)


func describe() -> Dictionary:
	return {
		"name": "A civilian fleeing does not shove a car",
		"description": "Shot at with a car lying across its straight way out, a civilian bends "
			+ "round it or stops short of it.",
		"tags": ["ai", "civilian", "district", "flight", "vehicle"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	# No hiding spot: the straight run, which has no route to take it round anything.
	s.set_static(CivilianFlightTuning, &"search_radius", 0.0)
	s.vehicle(&"car", &"car", Vector2(-3000, -3000))
	s.actor(&"civ", &"civilian", Vector2(0, 200))
	s.actor(&"gunman", &"puppet", Vector2(-3000, -2000), { "start_slot": 3 })


func run(t: TestContext) -> void:
	var at := Cars.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: a parking lot"):
		return
	await Cars.park(t, at, &"car", BROADSIDE, 0.0)
	await t.seconds(1.5)
	var civ := Ground.put(t, &"civ", Cars.ring(at), at * START, 1)
	t.actor(&"gunman").global_position = at * GUNMAN
	await t.frames(5)
	var source: Vector2 = await Flight.shot(t, &"gunman", at * (GUNMAN + Vector2(0, 300)))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var ran := [false]
	var stopped := func(_p: Vector2) -> bool:
		ran[0] = ran[0] or civ.movement.run_input
		return ran[0] and Flight.hidden(civ)
	var seen: Dictionary = await Cars.watch(t, at, civ, stopped, 25.0)
	t.check(ran[0], "premise: it runs")
	t.check(seen["done"], "it stops, crouched (at %s)" % Ground.local(at, civ))
	t.check(seen["moved"] < 1.0, "the car is not shoved (%.1f)" % seen["moved"])
	t.check(seen["near"] > Cars.AGAINST, "never against it (%.1f)" % seen["near"])
