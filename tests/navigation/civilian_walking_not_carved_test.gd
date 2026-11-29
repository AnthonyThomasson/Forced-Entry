extends GameTest
## #270: a walking civilian is no walker the district's steering tiles are re-baked ahead of
## (`NavTiles.walking_at`), as a walking character otherwise is.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")


func describe() -> Dictionary:
	return {
		"name": "A walking civilian is left out of the steering tiles' walkers",
		"description": "A walking civilian and a walking puppet in a district: only the puppet "
			+ "is a walker the steering re-bake looks for.",
		"tags": ["navigation", "bake", "character", "civilian"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"civ", &"civilian", Vector2(0, 200))
	s.actor(&"puppet", &"puppet", Vector2(0, 260))


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ")
	var puppet := t.actor(&"puppet")
	var nodes: PackedVector2Array = DistrictWalkways.of(t.world.district)["nodes"]
	civ.global_position = nodes[0]
	t.controller(&"civ", &"head_for").head_for(0, 1)
	t.puppet(&"puppet").walk_to(puppet.global_position + Vector2(400, 0))
	var walking := func() -> bool:
		return civ.movement.velocity.length() > 30.0 and puppet.movement.velocity.length() > 30.0
	if not t.require(await t.until(walking, 5.0), "premise: both walk"):
		return
	await t.frames(5)
	var walkers := NavTiles.walking_at(t.world)
	var by := func(who: Node2D) -> bool:
		return walkers.any(
			func(p: Vector2) -> bool: return p.distance_to(who.global_position) < 8.0,
		)
	t.check(by.call(puppet), "the puppet is a walker (%s)" % str(walkers))
	t.check(not by.call(civ), "the civilian is not")
