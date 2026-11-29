extends GameTest
## #270, docs/civilians.md CV11: a shot that did not turn a civilian on its way is judged again
## where it stops: seen there from that shot's place, it flees on. (Here the flight may never be
## turned on the way.)

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(500, 420)
const FIRST := Vector2(120, 420)
const SECOND := Vector2(1030, 420)
## Out of the first gunman's sight, in the second's.
const SPOT := Vector2(800, 420)
## Out of the second's sight too.
const NEXT := Vector2(800, 170)


func describe() -> Dictionary:
	return {
		"name": "A civilian judges a shot again where it stops",
		"description": "A second gunman fires at a running civilian that may not turn: it reaches "
			+ "its spot, is in that gunman's sight, and runs on to another.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1200, 840))
	s.object(&"cover", "wardrobe", Vector2(730, 420), { "rotated": true })
	s.object(&"cover_next", "wardrobe", Vector2(870, 240), { "rotated": true })
	s.set_static(CivilianFlightTuning, &"settle_time", 100.0)
	s.actor(&"civ", &"civilian", START)
	s.actor(&"first", &"puppet", FIRST, { "start_slot": 3 })
	s.actor(&"second", &"puppet", SECOND, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	Flight.hand_ground(civ, [Flight.spot_room(SPOT), Flight.spot_room(NEXT)])
	var first: Vector2 = await Flight.shot(t, &"first", FIRST + Vector2(-100, 0))
	if not t.require(first != Vector2.INF, "premise: the first gunman fires"):
		return
	var runs := func() -> bool: return civ.movement.is_running()
	if not t.require(await t.until(runs, 5.0), "premise: it runs"):
		return
	var second: Vector2 = await Flight.shot(t, &"second", SECOND + Vector2(100, 0))
	if not t.require(second != Vector2.INF, "premise: the second gunman fires"):
		return
	t.require(civ.movement.is_running(), "premise: the second fires while it runs")
	var there := func() -> bool: return civ.global_position.distance_to(SPOT) < 25.0
	t.check(await t.until(there, 6.0), "it goes on to its spot (%s)" % civ.position)
	t.require(Flight.seen_from(civ, second), "premise: the second gunman sees that spot")
	var on := func() -> bool:
		return civ.global_position.distance_to(NEXT) < 20.0 and Flight.hidden(civ)
	t.check(await t.until(on, 10.0), "then flees on to the next (%s)" % civ.position)
	t.check(not Flight.seen_from(civ, second), "out of the second gunman's sight")
