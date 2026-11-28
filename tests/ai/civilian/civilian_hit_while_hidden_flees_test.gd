extends GameTest
## #270, docs/civilians.md CV11: a hidden civilian that is hit starts a new flight.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(500, 420)
const GUNMAN := Vector2(120, 420)
const HIDE := Vector2(500, 170)


func describe() -> Dictionary:
	return {
		"name": "A hidden civilian that is punched flees again",
		"description": "A civilian crouched out of a gunman's sight is punched: it gets "
			+ "up and runs.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1000, 840))
	s.object(&"cover", "wardrobe", Vector2(430, 220), { "rotated": true })
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })
	s.actor(&"brute", &"puppet", HIDE + Vector2(24, 0), { "start_slot": 2 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	Flight.hand_ground(civ, [Flight.spot_room(HIDE)])
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(-100, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 15.0)
	if not t.require(seen["hidden"], "premise: it hides (%s)" % civ.position):
		return
	await t.seconds(1.0)
	t.require(Flight.hidden(civ), "premise: it stays hidden")
	var at := civ.global_position
	var brute := t.puppet(&"brute")
	brute.aim_at(civ)
	await t.seconds(0.3)
	brute.punch()
	var hit := func(d: Dictionary) -> bool: return d.get("victim") == civ
	if not t.require(
			await t.until(func() -> bool: return t.happened(&"hit", hit), 2.0),
			"premise: the punch lands",
	):
		return
	var runs := func() -> bool: return civ.movement.is_running()
	t.check(await t.until(runs, 5.0), "it runs again")
	var away := func() -> bool: return civ.global_position.distance_to(at) > 80.0
	t.check(await t.until(away, 5.0), "and leaves the spot (%s)" % civ.position)
