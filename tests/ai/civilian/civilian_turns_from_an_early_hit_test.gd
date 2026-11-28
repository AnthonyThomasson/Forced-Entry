extends GameTest
## #270, docs/civilians.md CV11: a hit from another side turns a running civilian at once, however
## early in its flight.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(800, 350)
const FIRST := Vector2(1200, 350)
## Well north of the civilian's way west, past what counts as close.
const SECOND := Vector2(700, 40)
const LEAD := 40.0


func describe() -> Dictionary:
	return {
		"name": "A hit early in a flight turns a civilian at once",
		"description": "A civilian running west is shot from the north a moment after it set off: "
			+ "it turns south at once.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1400, 840))
	s.actor(&"civ", &"civilian", START)
	s.actor(&"first", &"puppet", FIRST, { "start_slot": 3 })
	s.actor(&"second", &"puppet", SECOND, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	var marksman := t.puppet(&"second")
	marksman.aim_at(civ)
	var first: Vector2 = await Flight.shot(t, &"first", FIRST + Vector2(100, 0))
	if not t.require(first != Vector2.INF, "premise: the first gunman fires"):
		return
	var began := t.time
	await t.seconds(0.2)
	# Lead the running body by what it covers while the round is aimed and flies.
	marksman.aim_at(civ.global_position + Vector2(-LEAD, 0))
	await t.frames(3)
	marksman.shoot()
	var hit := func(d: Dictionary) -> bool: return d.get("victim") == civ
	if not t.require(
			await t.until(func() -> bool: return t.happened(&"hit", hit), 1.0),
			"premise: the round hits",
	):
		return
	t.require(t.time - began < 0.6, "premise: early in the flight")
	t.require(
		civ.global_position.distance_to(SECOND) > 260.0,
		"premise: not from close by (%.0f px)" % civ.global_position.distance_to(SECOND),
	)
	var at := civ.global_position
	await t.seconds(0.8)
	t.check(
		civ.global_position.y > at.y + 50.0,
		"it has turned south: %s from %s" % [civ.position, at],
	)
