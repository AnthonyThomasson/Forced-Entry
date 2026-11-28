extends GameTest
## #270, docs/civilians.md CV11: a shot from close ahead turns a running civilian at once, however
## early in its flight: it comes no nearer that gunman.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(700, 420)
## East of the civilian; and about 120 px ahead of it once it is running west.
const FIRST := Vector2(1100, 420)
const SECOND := Vector2(560, 420)


func describe() -> Dictionary:
	return {
		"name": "A gunman close ahead turns a civilian at once",
		"description": "A civilian runs west from one gunman; another fires a quarter second on, "
			+ "close ahead: the civilian comes no nearer.",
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
	var first: Vector2 = await Flight.shot(t, &"first", FIRST + Vector2(100, 0))
	if not t.require(first != Vector2.INF, "premise: the first gunman fires"):
		return
	var began := t.time
	await t.seconds(0.2)
	var second: Vector2 = await Flight.shot(t, &"second", SECOND + Vector2(-100, 0))
	if not t.require(second != Vector2.INF, "premise: the second gunman fires"):
		return
	t.require(t.time - began < 0.5, "premise: early in the flight")
	var then := civ.global_position.distance_to(second)
	t.require(civ.global_position.x < START.x - 10.0, "premise: it runs west (%s)" % civ.position)
	t.require(then > 60.0 and then < 170.0, "premise: close ahead (%.0f px)" % then)
	var seen: Dictionary = await Flight.until_hidden(t, civ, second, 15.0)
	# A running body takes a few px to turn.
	t.check(
		seen["least"] >= then - 12.0,
		"it comes no nearer: %.0f px from %.0f" % [seen["least"], then],
	)
	t.check(civ.global_position.distance_to(second) > then + 150.0, "and gets away from it")
