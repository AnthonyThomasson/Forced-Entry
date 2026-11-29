extends GameTest
## #270, docs/civilians.md CV9: the house is never a hiding place. A civilian before its front
## door, shot at from across the road, hides elsewhere: never inside, the door left shut.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const START := Vector2(0, 40)
const GUNMAN := Vector2(0, 260)


func describe() -> Dictionary:
	return {
		"name": "A civilian before the house never hides in it",
		"description": "Shot at from across the road before the house's front door, a civilian "
			+ "hides elsewhere and the door stays shut.",
		"tags": ["ai", "civilian", "district", "flight"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	var door := Flight.door_at(t, Vector2.ZERO)
	var shut: float = 0.0 if door == null else door.angle()
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(0, 300))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 20.0, Flight.house(t))
	t.check(seen["ran"], "it runs")
	t.check(seen["hidden"], "it stops, crouched (at %s)" % civ.global_position.round())
	t.check(not seen["entered"], "it never enters the house")
	t.check(not Flight.seen_from(civ, source), "the gunman's place cannot see it")
	if door != null:
		t.check(is_equal_approx(door.angle(), shut), "the house's front door is as it was")
