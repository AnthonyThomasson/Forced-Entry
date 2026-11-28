extends GameTest
## #270, docs/civilians.md: a civilian put off the walkway, here in the middle of a road, walks
## back onto a sidewalk and goes on walking it; one with no walkway graph (a world that is no
## district) stands where it is.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")


func describe() -> Dictionary:
	return {
		"name": "A civilian off the walkway walks back to it",
		"description": "A civilian put in the middle of a road walks back to a sidewalk and "
			+ "keeps walking there.",
		"tags": ["ai", "civilian", "district", "walkway", "navigation"],
		"timeout": 45.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"civ", &"civilian", Vector2(0, 200))


func run(t: TestContext) -> void:
	var district: Node2D = t.world.district
	var streets := DistrictReads.get_district_street(district)
	var roads := streets.filter(func(s: Dictionary) -> bool: return s["role"] == "road")
	var strips := Walk.crossings(district)
	var civ := t.actor(&"civ")
	civ.global_position = (roads[int(roads.size() * 0.5)]["rect"] as Rect2).get_center()
	var back := func() -> bool: return Walk.on_foot(streets, strips, civ.global_position)
	if not t.require(not back.call(), "premise: it stands on the road"):
		return
	if not t.require(await t.until(back, 10.0), "it walks back (at %s)" % civ.global_position):
		return
	await t.seconds(2.0)
	await _walks_on(t, civ, back)


## Eight more seconds of `civ` walking: always on foot (`on_foot`), and going somewhere.
func _walks_on(t: TestContext, civ: Node2D, on_foot: Callable) -> void:
	var from := civ.global_position
	var off: Array = []
	var until := t.time + 8.0
	var walked := 0.0
	while t.time < until:
		await t.frames(6)
		walked += civ.global_position.distance_to(from)
		from = civ.global_position
		if not on_foot.call():
			off.append(from.round())
	t.check(off.is_empty(), "it stays on the walkway (%s)" % str(off.slice(0, 3)))
	t.check(walked > 150.0, "it walks on (%.0f px)" % walked)
