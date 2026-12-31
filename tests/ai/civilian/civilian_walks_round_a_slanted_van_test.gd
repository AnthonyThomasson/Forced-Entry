extends GameTest
## #346, docs/civilians.md CV19: a van left at a slant is walked round by its own outline: a
## walker beside it, clear of its body, does not step into it, on the walkway or on the way back.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const Cars := preload("res://tests/_ai/civilian_car_probe.gd")
## A van turned 45 degrees across the sidewalk, and one out past the curb for the way back.
const ACROSS := Vector2(0, 90)
const OUT := Vector2(0, 130)


func describe() -> Dictionary:
	return {
		"name": "A civilian walks round a slanted van",
		"description": "A van at 45 degrees is passed by its outline, without walking into it, "
			+ "from beside it and from the road.",
		"tags": ["ai", "civilian", "district", "walkway", "vehicle"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.vehicle(&"van", &"van", Vector2(-3000, -2600))
	s.actor(&"civ", &"civilian", Vector2(0, 200))


func run(t: TestContext) -> void:
	var at := Cars.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: a parking lot"):
		return
	await _beside_it(t, at)
	await _from_the_road(t, at)


## Starting inside the van's bounding box, well clear of its side.
func _beside_it(t: TestContext, at: Transform2D) -> void:
	await Cars.park(t, at, &"van", ACROSS, -PI / 4.0)
	await t.seconds(1.5)
	var civ := Cars.send(t, at, &"civ", Cars.ring(at), -125.0)
	var past := func(p: Vector2) -> bool:
		return p.x > Cars.PAST and absf(p.y) < CivilianTuning.stray
	var seen: Dictionary = await Cars.watch(t, at, civ, past, 25.0)
	t.check(seen["done"], "beside it: past it and back (at %s)" % Ground.local(at, civ))
	# It steps back a little to clear the van's tip, and no further.
	t.check(seen["west"] < 40.0, "beside it: without turning back (%.0f)" % seen["west"])
	t.check(seen["near"] > Cars.AGAINST, "beside it: never against it (%.1f)" % seen["near"])
	t.check(seen["moved"] < 1.0, "beside it: without shoving it (%.1f)" % seen["moved"])
	await Cars.clear_off(t, at, &"van")


## Off the walkway, inside the box on the road side of its body.
func _from_the_road(t: TestContext, at: Transform2D) -> void:
	await Cars.park(t, at, &"van", OUT, -PI / 4.0)
	await t.seconds(1.5)
	var civ := Ground.put(t, &"civ", Cars.ring(at), at * Vector2(60, 200), 1)
	var on := func(p: Vector2) -> bool: return absf(p.y) < CivilianTuning.stray
	var seen: Dictionary = await Cars.watch(t, at, civ, on, 25.0)
	t.check(seen["done"], "from the road: onto the sidewalk (at %s)" % Ground.local(at, civ))
	t.check(seen["near"] > Cars.AGAINST, "from the road: never against it (%.1f)" % seen["near"])
	t.check(seen["moved"] < 1.0, "from the road: without shoving it (%.1f)" % seen["moved"])
	await Cars.clear_off(t, at, &"van")
