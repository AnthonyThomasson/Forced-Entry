extends GameTest
## #270, docs/civilians.md CV12: after a flight a civilian walks out toward the nearest sidewalk,
## whatever ways back its calm walk had given up before it.

const Indoors := preload("res://tests/_ai/civilian_indoors_probe.gd")


func describe() -> Dictionary:
	return {
		"name": "After a flight a civilian walks out to the nearest sidewalk",
		"description": "A civilian whose calm walk out of a tower was held up, then shot at, "
			+ "walks out to the nearest sidewalk once all is quiet.",
		"tags": ["ai", "civilian", "district", "flight", "walkway"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	Indoors.configure(s)
	s.set_static(CivilianTuning, &"stall_time", 0.5)
	s.actor(&"civ", &"civilian", Indoors.BY_DOOR)


func run(t: TestContext) -> void:
	var civ := t.actor(&"civ") as Node2D
	var nearest := _nearest_sidewalk(t.world.district, Indoors.BY_DOOR)
	var walk: Object = TestContext.controller_of(civ, &"walk_on").get("_walk")
	var gave_up := func() -> bool: return int(walk.get("_skip")) == 1
	if not t.require(
			await Indoors.pin(t, civ, Indoors.BY_DOOR, gave_up, 10.0),
			"premise: held up, its calm walk gives one way out up",
	):
		return
	Indoors.shot_by(civ)
	var there := func() -> bool: return civ.global_position.distance_to(nearest) < 12.0
	t.check(
		await t.until(there, 20.0),
		"it walks out to %s (at %s)" % [nearest.round(), civ.global_position.round()],
	)


## The nearest point to `from` of a sidewalk edge (one within a block) of `district`.
func _nearest_sidewalk(district: Node2D, from: Vector2) -> Vector2:
	var graph := DistrictWalkways.of(district)
	var nodes: PackedVector2Array = graph["nodes"]
	var best := Vector2.INF
	for a in nodes.size():
		for b: int in graph["neighbours"][a]:
			if graph["blocks"][a] != graph["blocks"][b]:
				continue
			var on := Geometry2D.get_closest_point_to_segment(from, nodes[a], nodes[b])
			if from.distance_to(on) < from.distance_to(best):
				best = on
	return best
