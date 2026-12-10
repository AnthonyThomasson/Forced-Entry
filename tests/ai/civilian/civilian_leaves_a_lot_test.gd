extends GameTest
## #296, docs/civilians.md CV1, CV5: a civilian put on a parking lot's floor (no sidewalk) walks out
## of it to a sidewalk: from the lot's middle, and from 5 px inside its rim.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## How far inside the lot's rim the second one stands (px).
const RIM := 5.0
const SECONDS := 25.0


func describe() -> Dictionary:
	return {
		"name": "A civilian put on a parking lot walks out of it",
		"description": "In a district with parking lots, a civilian stood in the middle of a lot's "
			+ "floor and one stood 5 px inside its rim each walk out onto a sidewalk.",
		"tags": ["ai", "civilian", "district", "walkway", "parking"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.TOWER_SEED)
	s.von_down()
	s.actor(&"mid", &"civilian", Vector2(0, 200))
	s.actor(&"rim", &"civilian", Vector2(0, 240))


func run(t: TestContext) -> void:
	var lots := DistrictReads.get_lots(t.world.district)
	if not t.require(not lots.is_empty(), "premise: the district has parking lots"):
		return
	var lot: Rect2 = lots[0]["rect"]
	var streets := DistrictReads.get_district_street(t.world.district)
	var strips := Walk.crossings(t.world.district)
	var mid := t.actor(&"mid")
	var rim := t.actor(&"rim")
	# Bound afresh, so each walks from where it is put as one just spawned there would.
	MatchCivilians.populate(t.world.match_handle, 0, 11, [mid, rim])
	mid.global_position = lot.get_center()
	rim.global_position = Vector2(lot.position.x + RIM, lot.get_center().y)
	for civ: Node2D in [mid, rim]:
		var p := civ.global_position
		if not t.require(lot.has_point(p), "premise: %s stands on the lot at %s" % [civ.name, p]):
			return
	for civ: Node2D in [mid, rim]:
		var out := func() -> bool: return Walk.on_foot(streets, strips, civ.global_position)
		t.check(
			await t.until(out, SECONDS),
			"%s walks out onto a sidewalk (at %s)" % [civ.name, civ.global_position.round()],
		)
