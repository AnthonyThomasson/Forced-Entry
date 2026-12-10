extends GameTest
## #316, docs/civilians.md CV9: civilians bound to a district together, as a match's are, take no
## spot another has taken. One hides and is moved away, its spot still its own; a second shot at
## from where the first set off hides elsewhere.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## A civilian on the house's north sidewalk and the gunman along it, as
## `civilian_hides_round_a_corner`: the spot is outdoors, so no door the first opens bears on the
## second's choice.
const START := Vector2(-200, -800)
const GUNMAN := Vector2(250, -800)
## How far off (px) a spot is looked for: short of any tower's room.
const REACH := 300.0
## Out of earshot of the gunman.
const AWAY := Vector2(9000, 9000)
## Two spots are 22 px apart or more; a civilian stops within a few px of its own.
const APART := 12.0


func describe() -> Dictionary:
	return {
		"name": "Civilians bound together do not hide in one spot",
		"description": "One civilian of a district hides and is moved off; a second, shot at from "
			+ "the same place, takes another spot than the first's.",
		"tags": ["ai", "civilian", "district", "flight"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.set_static(CivilianFlightTuning, &"search_radius", REACH)
	# The first stays at its spot for the length of the test.
	s.set_static(CivilianFlightTuning, &"quiet_time", 60.0)
	s.actor(&"first", &"civilian", START)
	s.actor(&"second", &"civilian", AWAY)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var first := t.actor(&"first") as Node2D
	var second := t.actor(&"second") as Node2D
	await t.frames(5)
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(300, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var seen: Dictionary = await Flight.until_hidden(t, first, source, 20.0)
	if not t.require(seen["hidden"], "premise: the first hides"):
		return
	var spot := first.global_position
	first.global_position = AWAY + Vector2(200, 0)
	second.global_position = START
	await t.frames(5)
	source = await Flight.shot(t, &"gunman", GUNMAN + Vector2(300, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires again"):
		return
	seen = await Flight.until_hidden(t, second, source, 20.0)
	if not t.require(seen["hidden"], "premise: the second hides"):
		return
	t.check(
		second.global_position.distance_to(spot) > APART,
		"it takes another spot: %s, the first's %s" % [
			second.global_position.round(),
			spot.round(),
		],
	)
