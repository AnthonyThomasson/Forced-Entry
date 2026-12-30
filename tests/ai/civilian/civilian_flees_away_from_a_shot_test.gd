extends GameTest
## #270, docs/civilians.md CV8 and CV9: a shot to the east of a civilian sends it west, or into
## cover, never east. It runs, never comes nearer where the shot came from than it started, and
## ends crouched where that place cannot see it.
## Re-pinned for #343: the road south of the house's block is 340 px, not 200, so the block START
## and GUNMAN stand on lies 140 px further south.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## On the south sidewalk of the block south of the house, and a gunman east of it.
const START := Vector2(150, 1040)
const GUNMAN := Vector2(600, 1040)


func describe() -> Dictionary:
	return {
		"name": "A shot to the east sends a civilian west into cover",
		"description": "A puppet 450 px east of a civilian fires: the civilian runs, never east, "
			+ "and crouches where the gunman cannot see it.",
		"tags": ["ai", "civilian", "district", "flight"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	# START and GUNMAN are places in the district without parking lots.
	s.switch(&"worldgen.lots", false)
	s.switch(&"worldgen.curbs", false)
	s.von_down()
	s.actor(&"civ", &"civilian", START)
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3 })


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	await t.frames(5)
	var source: Vector2 = await Flight.shot(t, &"gunman", GUNMAN + Vector2(300, 0))
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return
	var start := civ.global_position
	t.require(Flight.seen_from(civ, source), "premise: the gunman sees the civilian")
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 20.0, Flight.house(t))
	t.check(seen["hidden"], "it stops, crouched (at %s)" % civ.global_position.round())
	t.check(seen["ran"], "it runs")
	t.check(
		seen["least"] >= start.distance_to(source) - 6.0,
		"it never comes nearer the shot: %.0f px from %.0f"
			% [seen["least"], start.distance_to(source)],
	)
	t.check(civ.global_position.x <= start.x + 8.0, "it went west, not east: %s" % civ.position)
	t.check(not Flight.seen_from(civ, source), "the gunman's place cannot see it")
	t.check(not seen["entered"], "it never enters the house")
