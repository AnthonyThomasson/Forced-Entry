extends GameTest
## #270, docs/civilians.md: on a real block whose four sides are all sealed (seed 109's block 6), a
## civilian at any of its corners walks on: over a crossing and away where its corner has one, and
## up and down what is open to it at the district's outer corner, which has none.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const SEED := 109
const BLOCK := 6
const SIDES := 4
## It has got away once it is this far (px) from where it started.
const AWAY := 150.0
## What each walks at least (px) in the time watched.
const WALKED := 250.0
const SECONDS := 30.0


func describe() -> Dictionary:
	return {
		"name": "A civilian walks on from a block with every side sealed",
		"description": "Civilians at the corners of a block whose sidewalks are all shut by "
			+ "clutter: each walks, and those with a crossing get away over it.",
		"tags": ["ai", "civilian", "district", "walkway"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.von_down()
	for i in SIDES:
		s.actor(StringName("civ%d" % i), &"civilian", Vector2(0, 200 + 40 * i))


func run(t: TestContext) -> void:
	var graph := DistrictWalkways.of(t.world.district)
	var blocks: PackedInt32Array = graph["blocks"]
	var corners: Array = range(blocks.size()).filter(
		func(i: int) -> bool: return blocks[i] == BLOCK,
	)
	if not t.require(corners.size() == SIDES, "premise: four corners (%d)" % corners.size()):
		return
	var civs: Array = range(SIDES).map(
		func(i: int) -> Node2D: return t.actor(StringName("civ%d" % i)),
	)
	# Bound afresh, so each starts from its corner as one just spawned there would.
	MatchCivilians.populate(t.world.match_handle, 0, 11, civs)
	for i in SIDES:
		(civs[i] as Node2D).global_position = graph["nodes"][corners[i]]
	await _watch(t, graph, civs, corners)


## Watch `civs`, started at the nodes `corners` of `graph`.
func _watch(t: TestContext, graph: Dictionary, civs: Array, corners: Array) -> void:
	var blocks: PackedInt32Array = graph["blocks"]
	var over: Array = range(SIDES).filter(
		func(i: int) -> bool:
			return Array(graph["neighbours"][corners[i]]).any(
				func(b: int) -> bool: return blocks[b] != BLOCK,
			),
	)
	t.check(over.size() == SIDES - 1, "premise: one corner has no crossing (%s)" % [over])
	var streets := DistrictReads.get_district_street(t.world.district)
	var strips := Walk.crossings(t.world.district)
	var last: Array = civs.map(func(c: Node2D) -> Vector2: return c.global_position)
	var walked: Array = [0.0, 0.0, 0.0, 0.0]
	var seen := { "away": {}, "off": 0 }
	var watch := func() -> bool:
		for i in SIDES:
			var p: Vector2 = civs[i].global_position
			walked[i] += p.distance_to(last[i])
			last[i] = p
			seen["off"] += 0 if Walk.on_foot(streets, strips, p) else 1
			if p.distance_to(graph["nodes"][corners[i]]) > AWAY:
				seen["away"][i] = true
		return false
	await t.until(watch, SECONDS)
	t.check(
		over.all(func(i: int) -> bool: return seen["away"].has(i)),
		"those with a crossing got away (%s of %s)" % [seen["away"].keys(), over],
	)
	t.check(walked.min() > WALKED, "every one walked (the least %.0f px)" % walked.min())
	t.check(seen["off"] == 0, "none left sidewalk or crossing")
