extends GameTest
## #270, docs/civilians.md CV9: with a corner near and no tower's room in reach, a civilian hides
## round the corner. It stands on the house's north sidewalk, the house being no hiding place, and
## looks no further than the nearest other tower.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const START := Vector2(-200, -800)
const GUNMAN := Vector2(250, -800)
## How far off (px) it may look for a spot here.
const REACH := 300.0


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
	# Short of any tower's room, so there is none to take.
	s.set_static(CivilianFlightTuning, &"search_radius", REACH)
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	t.require(_no_room_within(t, REACH), "premise: no tower's room is in reach")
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


## Whether no room of a tower but the house lies within `reach` px of the start.
func _no_room_within(t: TestContext, reach: float) -> bool:
	for entry: Dictionary in DistrictReads.get_towers(t.world.district):
		if entry["block"] == 4:
			continue
		for room: Dictionary in WorldGen.get_rooms(entry["node"]):
			var rect: Rect2 = room["rect"]
			if START.clamp(rect.position, rect.end).distance_to(START) <= reach:
				return false
	return true
