extends GameTest
## #270, docs/civilians.md CV11: a gunman close by on the far side from the shooting a civilian
## flees turns it at once, though not on the way it is running.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(600, 500)
const FIRST := Vector2(1000, 500)
## North of the civilian, where it hides from the first, and by its way there.
const SPOT := Vector2(600, 150)
## West of where the civilian has got to when it fires.
const SECOND := Vector2(480, 478)


func describe() -> Dictionary:
	return {
		"name": "A close gunman across the way turns a civilian at once",
		"description": "A civilian running north from a gunman east is fired on early from close "
			+ "to the west: it turns east.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1200, 840))
	s.object(&"cover", "wardrobe", Vector2(670, 211), { "rotated": true })
	s.actor(&"civ", &"civilian", START)
	s.actor(&"first", &"puppet", FIRST, { "start_slot": 3 })
	s.actor(&"second", &"puppet", SECOND, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	Flight.hand_ground(civ, [Flight.spot_room(SPOT)])
	var first: Vector2 = await Flight.shot(t, &"first", FIRST + Vector2(100, 0))
	if not t.require(first != Vector2.INF, "premise: the first gunman fires"):
		return
	var began := t.time
	var off := func() -> bool: return civ.global_position.y < START.y - 15.0
	if not t.require(await t.until(off, 1.0), "premise: it runs north (%s)" % civ.position):
		return
	var second: Vector2 = await Flight.shot(t, &"second", SECOND + Vector2(-100, 0))
	if not t.require(second != Vector2.INF, "premise: the second gunman fires"):
		return
	t.require(t.time - began < 0.6, "premise: early in the flight")
	t.require(civ.global_position.distance_to(second) < 170.0, "premise: close by")
	var at := civ.global_position
	await t.seconds(0.7)
	t.check(
		civ.global_position.x > at.x + 60.0,
		"it has turned east: %s from %s" % [civ.position, at],
	)
