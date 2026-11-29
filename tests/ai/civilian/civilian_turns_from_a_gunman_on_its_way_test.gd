extends GameTest
## #270, docs/civilians.md CV11: a gunman close ahead on the way a civilian is running turns it at
## once, though not much round from the shooting it flees (here the civilian runs across the line
## to that).

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(600, 500)
const FIRST := Vector2(1000, 500)
## North of the civilian, where it hides from the first, and by its way there.
const SPOT := Vector2(600, 150)
const SECOND := Vector2(624, 320)


func describe() -> Dictionary:
	return {
		"name": "A gunman on a civilian's way turns it at once",
		"description": "A civilian runs north to hide from a gunman east; another fires early, "
			+ "just ahead of it: it comes no nearer that one.",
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
	var off := func() -> bool: return civ.global_position.y < START.y - 15.0
	if not t.require(await t.until(off, 2.0), "premise: it runs north (%s)" % civ.position):
		return
	var second: Vector2 = await Flight.shot(t, &"second", SECOND + Vector2(-100, 0))
	if not t.require(second != Vector2.INF, "premise: the second gunman fires"):
		return
	var then := civ.global_position.distance_to(second)
	t.require(then > 60.0 and then < 200.0, "premise: close ahead (%.0f px)" % then)
	var here := civ.global_position
	var turned := absf(here.direction_to(second).angle_to(here.direction_to(first)))
	t.require(turned < 1.9, "premise: not far round from the first (%.2f rad)" % turned)
	var seen: Dictionary = await Flight.until_hidden(t, civ, second, 15.0)
	t.check(
		seen["least"] >= then - 12.0,
		"it comes no nearer: %.0f px from %.0f" % [seen["least"], then],
	)
