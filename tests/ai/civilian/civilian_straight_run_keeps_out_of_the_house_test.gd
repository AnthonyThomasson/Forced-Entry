extends GameTest
## #270, docs/civilians.md CV9: running straight away with nowhere to hide, a civilian does not
## run into the house that lies that way.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const START := Vector2(500, 420)
const GUNMAN := Vector2(120, 420)
const HOUSE := Rect2(600, 220, 300, 400)


func describe() -> Dictionary:
	return {
		"name": "Running straight away, a civilian keeps out of the house",
		"description": "With nowhere to hide and the house straight ahead, a civilian "
			+ "runs away without going in.",
		"tags": ["ai", "civilian", "flight"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1100, 840))
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	Flight.hand_ground(civ, [], HOUSE)
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(-100, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 15.0, HOUSE)
	t.check(seen["ran"], "it runs")
	t.check(seen["hidden"], "it stops, crouched (at %s)" % civ.global_position.round())
	t.check(not seen["entered"], "it never enters the house")
