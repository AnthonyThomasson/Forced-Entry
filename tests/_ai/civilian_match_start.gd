extends GameTest
## The first seconds of a district match's civilians (not a test itself): none is ever off sidewalk
## or crossing, and all of them get walking. A test extends this and names its seed.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const CIVILIANS := 20
## The seconds watched, a sample this many frames.
const SECONDS := 15.0
const EVERY := 6
## Each walks at least this far (px) in them.
const WALKED := 150.0


## The district seed of the match.
func seed_of() -> int:
	return 0


func describe() -> Dictionary:
	return {
		"name": "Civilians start without leaving the sidewalks (seed %d)" % seed_of(),
		"description": "A district match's civilians in their first 15 s: each walks, none is ever "
			+ "off sidewalk or crossing.",
		"tags": ["ai", "civilian", "district", "walkway", "match"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(seed_of())
	s.von_down()
	s.declared_match(
		{ "defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": CIVILIANS },
	)


func run(t: TestContext) -> void:
	var civilians: Array = t.world.match_handle["civilians"]
	if not t.require(civilians.size() == CIVILIANS, "premise: %d civilians" % civilians.size()):
		return
	var streets := DistrictReads.get_district_street(t.world.district)
	var strips := Walk.crossings(t.world.district)
	var walked := {}
	var last := {}
	var off: Array = []
	for civ: Node2D in civilians:
		walked[civ] = 0.0
		last[civ] = civ.global_position
	var until: float = t.time + SECONDS
	while t.time < until:
		await t.frames(EVERY)
		for civ: Node2D in civilians:
			var p := civ.global_position
			walked[civ] += p.distance_to(last[civ])
			last[civ] = p
			if not Walk.on_foot(streets, strips, p):
				off.append([civ.name, p.round()])
	t.check(off.is_empty(), "none left sidewalk or crossing: %s" % [off.slice(0, 4)])
	var least: float = walked.values().min()
	t.check(least > WALKED, "every one of them walked (the least %.0f px)" % least)
