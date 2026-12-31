extends GameTest
## #346, docs/civilians.md: a walker plans its leg again when a vehicle stops across its way or
## leaves it: it goes round one that pulls up ahead, keeps to the sidewalk when the one ahead
## drives off, comes back from the road when the one it is going round leaves, and goes through
## where there was no way round at all.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const Cars := preload("res://tests/_ai/civilian_car_probe.gd")
const ACROSS := Vector2(0, 70)
## Solid out past the curb beside a car across the sidewalk: no way round the two, though none of
## it is on the sidewalk.
const BEYOND := Rect2(-70, 120, 140, 250)


func describe() -> Dictionary:
	return {
		"name": "A civilian walks on when the car leaves",
		"description": "A car pulling up across a sidewalk is gone round; one driving off leaves "
			+ "the walker to go straight on, from the sidewalk, the road or a dead end.",
		"tags": ["ai", "civilian", "district", "walkway", "vehicle"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.vehicle(&"car", &"car", Vector2(-3000, -3000))
	s.actor(&"civ", &"civilian", Vector2(0, 200))


func run(t: TestContext) -> void:
	var at := Cars.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: a parking lot"):
		return
	await _pulls_up_ahead(t, at)
	await _drives_off_ahead(t, at)
	await _leaves_it_in_the_road(t, at)
	await _no_way_round(t, at)


## It walks the clear side when the car stops across it.
func _pulls_up_ahead(t: TestContext, at: Transform2D) -> void:
	var civ := Cars.send(t, at, &"civ", Cars.ring(at), -125.0)
	await t.until(func() -> bool: return Ground.local(at, civ).x > -110.0, 5.0)
	await Cars.park(t, at, &"car", ACROSS, -PI / 2.0)
	var past := func(p: Vector2) -> bool:
		return p.x > Cars.PAST and absf(p.y) < CivilianTuning.stray
	var seen: Dictionary = await Cars.watch(t, at, civ, past, 25.0)
	t.check(seen["done"], "one pulling up: past it (at %s)" % Ground.local(at, civ))
	t.check(seen["far"] > 180.0, "one pulling up: by the road (%.0f)" % seen["far"])
	t.check(seen["near"] > Cars.AGAINST, "one pulling up: never against it (%.1f)" % seen["near"])
	await Cars.clear_off(t, at, &"car")


## The car across the way leaves before it gets there: it never leaves the sidewalk.
func _drives_off_ahead(t: TestContext, at: Transform2D) -> void:
	await Cars.park(t, at, &"car", ACROSS, -PI / 2.0)
	var civ := Cars.send(t, at, &"civ", Cars.ring(at), -130.0)
	await t.frames(5)
	await Cars.clear_off(t, at, &"car")
	var past := func(p: Vector2) -> bool: return p.x > Cars.PAST
	var seen: Dictionary = await Cars.watch(t, at, civ, past, 15.0)
	t.check(seen["done"], "one driving off: walked on (at %s)" % Ground.local(at, civ))
	t.check(
		seen["far"] < CivilianTuning.stray,
		"one driving off: straight along the sidewalk (%.0f)" % seen["far"],
	)


## The car it is going round leaves while it is out in the road: straight back, and on.
func _leaves_it_in_the_road(t: TestContext, at: Transform2D) -> void:
	await Cars.park(t, at, &"car", ACROSS, -PI / 2.0)
	var civ := Cars.send(t, at, &"civ", Cars.ring(at), -125.0)
	var out := func() -> bool: return Ground.local(at, civ).y > 150.0
	if not t.require(await t.until(out, 15.0), "premise: out in the road"):
		return
	await Cars.clear_off(t, at, &"car")
	var past := func(p: Vector2) -> bool:
		return p.x > Cars.PAST and absf(p.y) < CivilianTuning.stray
	var seen: Dictionary = await Cars.watch(t, at, civ, past, 15.0)
	t.check(seen["done"], "left in the road: back and on (at %s)" % Ground.local(at, civ))
	t.check(seen["west"] < 20.0, "left in the road: without turning back (%.0f)" % seen["west"])
	t.check(seen["far"] < 200.0, "left in the road: no farther out (%.0f)" % seen["far"])


## No way round at all: it turns back, and goes through once the car has gone.
func _no_way_round(t: TestContext, at: Transform2D) -> void:
	await Cars.park(t, at, &"car", ACROSS, -PI / 2.0)
	var civ := Cars.send(t, at, &"civ", Cars.ring(at, [0, 0], [BEYOND]), -125.0)
	var turned := func(p: Vector2) -> bool: return p.y < -60.0
	var seen: Dictionary = await Cars.watch(t, at, civ, turned, 30.0)
	t.check(seen["done"], "no way round: it goes back (at %s)" % Ground.local(at, civ))
	t.check(seen["far"] < CivilianTuning.stray + 2.0, "no way round: not out in the road")
	await Cars.clear_off(t, at, &"car")
	t.controller(&"civ", &"head_for").head_for(0, 1)
	civ.global_position = at * Vector2(-125, 17)
	var past := func(p: Vector2) -> bool: return p.x > Cars.PAST
	seen = await Cars.watch(t, at, civ, past, 15.0)
	t.check(seen["done"], "the car gone: through it goes (at %s)" % Ground.local(at, civ))
