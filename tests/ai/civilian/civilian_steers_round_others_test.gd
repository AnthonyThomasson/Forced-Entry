extends GameTest
## #270, docs/civilians.md: civilians keep out of each other's way and out of an NPC's. Two walking
## the same sidewalk toward each other, an NPC (a puppet standing in for one) between them on their
## line: both get past it and each other to the far corner, without shoving it off its spot.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## Nothing solid (a parking lot's fence among it) stands within `OPEN` px of the edge walked,
## `STRETCH` px either way of the NPC's spot on it: room for a civilian (28 px across) to pass an
## NPC on the line either side, and a margin.
const OPEN := 48.0
const STRETCH := 170.0
## The NPC's spots are tried along an edge this far apart (px).
const SPOT_EVERY := 120.0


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
	s.von_down()
	s.actor(&"a", &"civilian", Vector2(0, 200))
	s.actor(&"b", &"civilian", Vector2(40, 200))
	s.actor(&"npc", &"puppet", Vector2(80, 200))


func run(t: TestContext) -> void:
	var graph := DistrictWalkways.of(t.world.district)
	var spot := _open_spot(t, graph)
	if not t.require(not spot.is_empty(), "premise: an open sidewalk side"):
		return
	var edge: Vector2i = spot["edge"]
	var nodes: PackedVector2Array = graph["nodes"]
	var along := (nodes[edge.y] - nodes[edge.x]).normalized()
	var middle: Vector2 = spot["middle"]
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


## A spot on a sidewalk side with room on both sides of its line: `{ edge, middle }`, nothing solid
## (a hole of the nav map, a tower's podium or a lot's fence) within `OPEN` px of the line
## `STRETCH` px either way of `middle`, and the line `STRETCH` px short of each end of the side.
func _open_spot(t: TestContext, graph: Dictionary) -> Dictionary:
	var nodes: PackedVector2Array = graph["nodes"]
	var holes := NavBuilder.furniture_holes(t.world.district)
	for edge in Walk.sidewalk_edges(graph):
		var way := nodes[edge.y] - nodes[edge.x]
		var at := STRETCH + SPOT_EVERY * 0.5
		while at <= way.length() - STRETCH - SPOT_EVERY * 0.5:
			var middle := nodes[edge.x] + way.normalized() * at
			var half := way.normalized() * STRETCH
			var crowded := false
			for hole: PackedVector2Array in holes:
				crowded = crowded or _near(hole, middle - half, middle + half)
			if not crowded:
				return { "edge": edge, "middle": middle }
			at += SPOT_EVERY
	return {}


## Whether the `hole` polygon comes within `OPEN` px of the segment `from` to `to`.
func _near(hole: PackedVector2Array, from: Vector2, to: Vector2) -> bool:
	for i in hole.size():
		var a := hole[i]
		var b := hole[(i + 1) % hole.size()]
		if Geometry2D.segment_intersects_segment(a, b, from, to) != null:
			return true
		for point: Vector2 in [a, b]:
			if point.distance_to(Geometry2D.get_closest_point_to_segment(point, from, to)) < OPEN:
				return true
		for point: Vector2 in [from, to]:
			if point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b)) < OPEN:
				return true
	return false
