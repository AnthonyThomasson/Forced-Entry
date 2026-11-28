extends GameTest
## #270, docs/civilians.md CV9: with a corner near and no tower's room as near, a civilian hides
## round the corner. It stands on the house's north sidewalk, the house being no hiding place, and
## the nearest other tower lies across a road.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const START := Vector2(-200, -800)
const GUNMAN := Vector2(250, -800)


func describe() -> Dictionary:
	return {
		"name": "A civilian with no tower near hides round a corner",
		"description": "Shot at along the house's north sidewalk, a civilian by its corner runs "
			+ "round it and crouches, outdoors.",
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
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(300, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	t.require(Flight.seen_from(civ, source), "premise: the gunman sees the civilian")
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 20.0, Flight.house(t))
	t.check(seen["hidden"], "it stops, crouched (at %s)" % civ.global_position.round())
	var at := civ.global_position
	var house := Flight.house(t)
	# Past the building's west end and off the line of the gunman's sidewalk, behind the house and
	# its podium.
	t.check(
		at.x < house.position.x and at.y > START.y + 15.0,
		"it is round the house's north-west corner: %s" % at.round(),
	)
	t.check(not Flight.seen_from(civ, source), "the gunman's place cannot see it")
	var indoors := range(9).any(
		func(block: int) -> bool: return Flight.tower(t, block).has_point(at),
	)
	t.check(not indoors, "outdoors")
	t.check(not seen["entered"], "it never enters the house")
