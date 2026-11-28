extends GameTest
## #270, docs/civilians.md: a civilian sent over a road walks it inside the crossing's strip and
## arrives on the sidewalk over it.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")


func describe() -> Dictionary:
	return {
		"name": "A civilian crosses a road inside the crossing",
		"description": "A civilian headed along a crossing edge walks over it inside the strip.",
		"tags": ["ai", "civilian", "district", "walkway", "crossing"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"civ", &"civilian", Vector2(0, 200))


func run(t: TestContext) -> void:
	var district: Node2D = t.world.district
	var graph := DistrictWalkways.of(district)
	var edge := _crossing_edge(graph)
	if not t.require(edge.x >= 0, "premise: the graph has a crossing"):
		return
	var nodes: PackedVector2Array = graph["nodes"]
	var civ := t.actor(&"civ")
	civ.global_position = nodes[edge.x]
	t.controller(&"civ", &"head_for").head_for(edge.x, edge.y)
	var streets := DistrictReads.get_district_street(district)
	var strips := Walk.crossings(district)
	var off: Array = []
	var over := func() -> bool:
		var at: Vector2 = civ.global_position
		if not Walk.on_foot(streets, strips, at):
			off.append(at.round())
		return at.distance_to(nodes[edge.y]) < 12.0
	t.check(await t.until(over, 12.0), "it got over (at %s)" % civ.global_position)
	t.check(off.is_empty(), "it kept to the crossing (%s)" % str(off.slice(0, 3)))


## The first edge of `graph` over a road, or (-1, -1).
func _crossing_edge(graph: Dictionary) -> Vector2i:
	var blocks: PackedInt32Array = graph["blocks"]
	for a in blocks.size():
		for b: int in graph["neighbours"][a]:
			if blocks[a] != blocks[b]:
				return Vector2i(a, b)
	return Vector2i(-1, -1)
