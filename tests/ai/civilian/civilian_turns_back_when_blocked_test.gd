extends GameTest
## #270, docs/civilians.md: a civilian that cannot get on does not push: with people right across
## the sidewalk ahead it stops short of them and waits, shoving none, then turns back the way it
## came.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## Where across the walkway line (px) the three in the way stand.
const ACROSS := [-28.0, 0.0, 28.0]
## It waits this far (px) off, well short of touching (28).
const SHORT := 38.0


func describe() -> Dictionary:
	return {
		"name": "A civilian that is blocked turns back",
		"description": "Three people across a sidewalk: a civilian walking up to them stops short, "
			+ "shoves none, turns round and walks back.",
		"tags": ["ai", "civilian", "district", "walkway", "steering"],
		"timeout": 50.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	# Edge 0 has a tower hemming it in only in the district without parking lots.
	s.switch(&"worldgen.lots", false)
	s.von_down()
	s.actor(&"civ", &"civilian", Vector2(0, 200))
	for i in ACROSS.size():
		s.actor(StringName("wall%d" % i), &"puppet", Vector2(40.0 * (i + 1), 200))


func run(t: TestContext) -> void:
	var graph := DistrictWalkways.of(t.world.district)
	var nodes: PackedVector2Array = graph["nodes"]
	var edge: Vector2i = Walk.sidewalk_edges(graph)[0]
	var along := (nodes[edge.y] - nodes[edge.x]).normalized()
	var middle := (nodes[edge.x] + nodes[edge.y]) * 0.5
	for i in ACROSS.size():
		var wall := t.actor(StringName("wall%d" % i))
		wall.global_position = middle + along.orthogonal() * ACROSS[i]
	# They settle where they can stand before anyone walks up.
	await t.seconds(0.5)
	var stood: Array = range(ACROSS.size()).map(
		func(i: int) -> Vector2: return t.actor(StringName("wall%d" % i)).global_position,
	)
	await _walk_into(t, edge, [middle, along], stood)


## Walk the civilian at them along `edge` (`line`: its middle and way), who `stood` there.
func _walk_into(t: TestContext, edge: Vector2i, line: Array, stood: Array) -> void:
	var middle: Vector2 = line[0]
	var along: Vector2 = line[1]
	var civ: Node2D = t.actor(&"civ")
	civ.global_position = middle - along * 100.0
	t.controller(&"civ", &"head_for").head_for(edge.x, edge.y)
	var seen := { "shoved": 0.0, "nearest": INF }
	var back := func() -> bool:
		for i in ACROSS.size():
			var wall := t.actor(StringName("wall%d" % i))
			var moved: float = wall.global_position.distance_to(stood[i])
			seen["shoved"] = maxf(seen["shoved"], moved)
			var apart: float = wall.global_position.distance_to(civ.global_position)
			seen["nearest"] = minf(seen["nearest"], apart)
		return (civ.global_position - middle).dot(along) < -180.0
	t.check(await t.until(back, 20.0), "it turned back (at %s)" % (civ.global_position - middle))
	t.check(seen["shoved"] < 4.0, "it shoved none of them (%.1f px)" % seen["shoved"])
	t.check(seen["nearest"] > SHORT, "it waited short of them (%.1f px)" % seen["nearest"])
