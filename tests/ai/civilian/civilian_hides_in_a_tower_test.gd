extends GameTest
## #270, docs/civilians.md CV9 to CV11: a civilian by the front door of a tower that is not the
## house, shot at from across the road, opens the shut door, hides inside and stays crouched there.
## Re-pinned for #343: the road south of the house's block is 340 px, not 200, so block 7, its door
## and both places lie 140 px further south.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## Block 7's tower, its front door, and a civilian on the sidewalk before it.
const BLOCK := 7
const DOOR := Vector2(-86, 1000)
const START := Vector2(-86, 1040)
const GUNMAN := Vector2(-86, 1230)


func describe() -> Dictionary:
	return {
		"name": "A civilian by a tower opens its door and hides inside",
		"description": "Shot at from across the road, a civilian before a tower's shut front door "
			+ "opens it, goes in, and stays crouched where the gunman cannot see it.",
		"tags": ["ai", "civilian", "district", "flight", "door"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	# BLOCK, DOOR, START and GUNMAN are of the district without parking lots.
	s.switch(&"worldgen.lots", false)
	s.switch(&"worldgen.curbs", false)
	s.von_down()
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	var door := Flight.door_at(t, DOOR)
	if not t.require(door != null and door.angle() < 1.0, "premise: the front door is shut"):
		return
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(0, 300))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 20.0, Flight.house(t))
	t.check(seen["hidden"], "it stops, crouched (at %s)" % civ.global_position.round())
	t.check(
		Flight.tower(t, BLOCK).has_point(civ.global_position),
		"it is inside the tower: %s" % civ.global_position.round(),
	)
	t.check(door.angle() > 60.0, "it opened the door (%.0f degrees)" % door.angle())
	t.check(not Flight.seen_from(civ, source), "the gunman's place cannot see it")
	var at := civ.global_position
	await t.seconds(4.0)
	t.check(Flight.hidden(civ), "4 s on it is still crouched")
	t.check(civ.global_position.distance_to(at) < 6.0, "and has not moved")
