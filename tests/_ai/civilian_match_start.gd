extends GameTest
## The first seconds of a district match's civilians (not a test itself): none is ever more than a
## few px off sidewalk or crossing (docs/civilians.md CV1), and all of them get walking. A test
## extends this and names its seed.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const CIVILIANS := 100
## The seconds watched, a sample this many frames.
const SECONDS := 15.0
const EVERY := 6
## Each walks at least this far (px) in them, and all but `SLOW_MOST` at least `WALKED`: among a
## hundred a few wait behind others for much of the time (CV4).
const WALKED_LEAST := 60.0
const WALKED := 150.0
const SLOW_MOST := 4
## CV1's few px: how far past the kerb one may be carried for a moment.
const PAST := 8.0


## The district seed of the match.
func seed_of() -> int:
	return 0


## Whether the district's parking lots may have angled bays. A seed in which a civilian starts
## deep in a grown block's sidewalk (`MatchSpawner._civilian_ground`) and its leg to the ring
## crosses the lot says no.
func angled_lots() -> bool:
	return true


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
	s.switch(&"worldgen.lot_angles", angled_lots())
	s.von_down()
	s.declared_match(
		{ "defenders": { "count": 0 }, "invaders": { "count": 0 }, "civilians": CIVILIANS },
	)


func run(t: TestContext) -> void:
	var civilians: Array = t.world.match_handle.civilians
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
			if not _near_foot(streets, strips, p):
				off.append([civ.name, p.round()])
	t.check(off.is_empty(), "none left sidewalk or crossing: %s" % [off.slice(0, 4)])
	var least: float = walked.values().min()
	t.check(least > WALKED_LEAST, "every one of them walked (the least %.0f px)" % least)
	var slow := walked.values().filter(func(far: float) -> bool: return far <= WALKED).size()
	t.check(slow <= SLOW_MOST, "few of them walked under %.0f px (%d did)" % [WALKED, slow])


## Whether `p` is on sidewalk or crossing, or within `PAST` px of one across a kerb.
static func _near_foot(streets: Array, strips: Array[Rect2], p: Vector2) -> bool:
	return [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN].any(
		func(way: Vector2) -> bool: return Walk.on_foot(streets, strips, p + way * PAST),
	)
