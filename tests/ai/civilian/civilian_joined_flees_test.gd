extends GameTest
## #345, docs/civilians.md CV9, CV17: a civilian who joins mid-match flees a shot like the others
## and takes no spot another holds. One already in the world hides and is moved off, its spot still
## its own; one then joins where that one set off and, shot at from the same place, runs to another
## spot and hides there out of sight.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## A civilian on the house's north sidewalk and the gunman along it, as
## `civilian_hides_round_a_corner`: the spot is outdoors.
const START := Vector2(-200, -800)
const GUNMAN := Vector2(250, -800)
## How far off (px) a spot is looked for: short of any tower's room.
const REACH := 300.0
## Out of earshot of the gunman.
const AWAY := Vector2(9000, 9000)
## Two spots are 22 px apart or more; a civilian stops within a few px of its own.
const APART := 12.0
## A rounded corner may bring it this much (px) nearer the source than where it set off.
const SLACK := 4.0


func describe() -> Dictionary:
	return {
		"name": "A civilian who joins flees and takes no taken spot",
		"description": "One civilian hides and is moved off; another joins where it set off, is "
			+ "shot at from the same place, and hides at another spot.",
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
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var first := t.actor(&"first") as Node2D
	await t.frames(5)
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(300, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var seen: Dictionary = await Flight.until_hidden(t, first, source, 20.0)
	if not t.require(seen["hidden"], "premise: the first hides"):
		return
	var spot := first.global_position
	first.global_position = AWAY
	var joiner: Node2D = t.world.match_handle.crowd.join(START)
	if not t.require(joiner != null, "one joins"):
		return
	await t.frames(5)
	source = await Flight.shot(t, &"gunman", GUNMAN + Vector2(300, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires again"):
		return
	var began := joiner.global_position.distance_to(source)
	seen = await Flight.until_hidden(t, joiner, source, 20.0)
	if not t.require(seen["hidden"], "the joiner runs and hides"):
		return
	t.check(seen["least"] >= began - SLACK, "never nearer the gunman (%.0f px)" % seen["least"])
	t.check(not Flight.seen_from(joiner, source), "out of the gunman's sight")
	t.check(
		joiner.global_position.distance_to(spot) > APART,
		"it takes another spot: %s, the first's %s" % [
			joiner.global_position.round(),
			spot.round(),
		],
	)
