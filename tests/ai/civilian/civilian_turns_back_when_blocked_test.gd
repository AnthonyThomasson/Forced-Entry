extends GameTest
## #270, docs/civilians.md: a civilian that cannot get on does not stand there pushing: with
## people right across the sidewalk ahead it turns back the way it came.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
## Where across the walkway line (px) the three in the way stand.
const ACROSS := [-28.0, 0.0, 28.0]


func describe() -> Dictionary:
	return {
		"name": "A civilian that is blocked turns back",
		"description": "Three people across a sidewalk: a civilian walking into them turns round "
			+ "and walks back.",
		"tags": ["ai", "civilian", "district", "walkway", "steering"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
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
	var civ := t.actor(&"civ")
	civ.global_position = middle - along * 100.0
	t.controller(&"civ", &"head_for").head_for(edge.x, edge.y)
	var back := func() -> bool: return (civ.global_position - middle).dot(along) < -180.0
	t.check(await t.until(back, 12.0), "it turned back (at %s)" % (civ.global_position - middle))
