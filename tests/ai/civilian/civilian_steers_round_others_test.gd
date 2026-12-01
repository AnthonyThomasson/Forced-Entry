extends GameTest
## #270, docs/civilians.md: civilians keep out of each other's way and out of an NPC's. Two walking
## the same sidewalk toward each other, an NPC (a puppet standing in for one) between them on their
## line: both get past it and each other to the far corner, without shoving it off its spot.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## Nothing solid stands within `OPEN` px of the edge walked, `STRETCH` px either way of its middle.
const OPEN := 18.0
const STRETCH := 170.0


func describe() -> Dictionary:
	return {
		"name": "Civilians steer round each other and an NPC",
		"description": "Two civilians walk at each other along a sidewalk with an NPC standing "
			+ "between: both reach the far corner and the NPC is not shoved.",
		"tags": ["ai", "civilian", "district", "walkway", "steering"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	# The first open sidewalk side is of the district without parking lots (a lot's fence stands by
	# some).
	s.switch(&"worldgen.lots", false)
	s.von_down()
	s.actor(&"a", &"civilian", Vector2(0, 200))
	s.actor(&"b", &"civilian", Vector2(40, 200))
	s.actor(&"npc", &"puppet", Vector2(80, 200))


func run(t: TestContext) -> void:
	var graph := DistrictWalkways.of(t.world.district)
	var edge := _open_edge(t, graph)
	if not t.require(edge.x >= 0, "premise: an open sidewalk side"):
		return
	var nodes: PackedVector2Array = graph["nodes"]
	var along := (nodes[edge.y] - nodes[edge.x]).normalized()
	var middle := (nodes[edge.x] + nodes[edge.y]) * 0.5
	var npc := t.actor(&"npc")
	npc.global_position = middle
	_send(t, &"a", middle - along * 140.0, edge)
	_send(t, &"b", middle + along * 140.0, Vector2i(edge.y, edge.x))
	var st := { "a": false, "b": false }
	var past := func() -> bool:
		st["a"] = st["a"] or _gone(t, &"a", middle, along) > 100.0
		st["b"] = st["b"] or _gone(t, &"b", middle, along) < -100.0
		return st["a"] and st["b"]
	await t.until(past, 10.0)
	t.check(st["a"], "a got past (%.0f px past)" % _gone(t, &"a", middle, along))
	t.check(st["b"], "b got past (%.0f px past)" % -_gone(t, &"b", middle, along))
	var shoved: float = npc.global_position.distance_to(middle)
	t.check(shoved < 6.0, "the NPC was not shoved (%.1f px)" % shoved)


## Stand civilian `id` at `at` and head it along `edge`.
func _send(t: TestContext, id: StringName, at: Vector2, edge: Vector2i) -> void:
	t.actor(id).global_position = at
	t.controller(id, &"head_for").head_for(edge.x, edge.y)


## How far actor `id` stands past `middle` the way of `along`.
func _gone(t: TestContext, id: StringName, middle: Vector2, along: Vector2) -> float:
	return (t.actor(id).global_position - middle).dot(along)


## A sidewalk side with room on both sides of its line: nothing solid within `OPEN` px of the
## middle of it (a tower-flush side has its podium there).
func _open_edge(t: TestContext, graph: Dictionary) -> Vector2i:
	var nodes: PackedVector2Array = graph["nodes"]
	var holes := NavBuilder.furniture_holes(t.world.district)
	for edge in Walk.sidewalk_edges(graph):
		var middle := (nodes[edge.x] + nodes[edge.y]) * 0.5
		var half := (nodes[edge.y] - nodes[edge.x]).normalized() * STRETCH
		var near := func(hole: PackedVector2Array) -> bool:
			for point in hole:
				var on := Geometry2D.get_closest_point_to_segment(
					point,
					middle - half,
					middle + half,
				)
				if point.distance_to(on) < OPEN:
					return true
			return false
		if not holes.any(near):
			return edge
	return Vector2i(-1, -1)
