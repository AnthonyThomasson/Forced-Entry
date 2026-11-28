extends GameTest
## #270, docs/civilians.md CV10: a way routed afresh when a civilian is stuck keeps the flight's
## rule. Thrown into a nook whose way on to its spot lies through the house, it gives that spot up
## and does not go in.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(500, 420)
const GUNMAN := Vector2(120, 420)
const SPOT := Vector2(850, 420)
## In the corner of two wardrobes, off its way.
const NOOK := Vector2(525, 705)
## Between the nook and the spot; the first way does not meet it.
const HOUSE := Rect2(620, 500, 150, 250)


func describe() -> Dictionary:
	return {
		"name": "A stuck civilian routes no way through the house",
		"description": "A running civilian is put in a nook: the way on from there goes "
			+ "through the house, and it does not take it.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1100, 840))
	s.object(&"cover", "wardrobe", Vector2(780, 420), { "rotated": true })
	# Anchored: a civilian would shove a free wardrobe aside.
	var fixed: Dictionary = WorldGen.object_definition("wardrobe").duplicate(true)
	fixed["anchored"] = true
	s.object(&"nook_north", fixed, Vector2(500, 660))
	s.object(&"nook_east", fixed, Vector2(572, 692), { "rotated": true })
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	Flight.hand_ground(civ, [Flight.spot_room(SPOT)], HOUSE)
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(-100, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var under_way := func() -> bool: return civ.global_position.x > START.x + 40.0
	if not t.require(await t.until(under_way, 3.0), "premise: it runs for its spot"):
		return
	civ.global_position = NOOK
	await t.frames(3)
	t.require(civ.global_position.distance_to(NOOK) < 20.0, "premise: it is in the nook")
	var inside := { "ever": false }
	var watch := func() -> bool:
		inside["ever"] = inside["ever"] or HOUSE.has_point(civ.global_position)
		return false
	await t.until(watch, 8.0)
	t.check(not inside["ever"], "it never goes into the house")
	t.check(Flight.hidden(civ), "it gives the spot up and crouches (%s)" % civ.position)
