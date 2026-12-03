extends GameTest
## A finished parking lot stays walkable (#295): its fence and lamp posts are carved out of the
## baked nav map, and a path runs from the driveway's road end to every bay's centre round them
## (`lot_reach_probe.gd`), the angled bays of the 45 and the 60 degree lots (#296) among them.
## Seed 10's district has a fence and lamps on a `b` lot and lamps on a `c` lot.

const Reach := preload("res://tests/_worldgen/lot_reach_probe.gd")
const SEED := 10
## What the district's lots are finished with, `<position> <structure>`.
const WANTED := ["b fence", "b lamps", "c lamps"]


func describe() -> Dictionary:
	return {
		"name": "A fenced or lamp-lit lot is carved on the nav map but every bay is reachable",
		"description": "Fence pieces and lot lamp posts are holes in the nav map; a path runs from "
			+ "the driveway to the centre of every bay of every lot.",
		"tags": ["worldgen", "district", "parking", "lot", "navigation", "fence", "streetlight"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.von_down()
	s.declared_match({ "defenders": { "count": 0 }, "invaders": { "count": 0 } })


func run(t: TestContext) -> void:
	var seen: Dictionary = await Reach.check_district(t)
	for kind: String in WANTED:
		t.check(
			seen.has(kind),
			"premise: a lot finished '%s' is checked (%s)" % [kind, seen.keys()],
		)
