extends GameTest
## #270, docs/civilians.md: two civilians meeting head on on a crossing pass each other inside the
## strip: both get over, neither turning back.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const CROSSINGS := 6
## The seconds each crossing may take. Measured over the six: 5.4 to 5.6 s over a plain road (420 px
## of walk, sidewalk to sidewalk) and 7.4 to 9.7 s over a road with parking (565 to 710 px, its
## lane or kerb extension and the sidewalk beyond); 12 s leaves about a quarter over the longest.
const CROSS_TIME := 12.0


func describe() -> Dictionary:
	return {
		"name": "Civilians pass each other on a crossing",
		"description": "Two civilians walk at each other over six crossings in turn: both get "
			+ "over each time, neither goes back, neither leaves the crossing.",
		"tags": ["ai", "civilian", "district", "walkway", "crossing", "steering"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"a", &"civilian", Vector2(0, 200))
	s.actor(&"b", &"civilian", Vector2(40, 200))


func run(t: TestContext) -> void:
	var graph := DistrictWalkways.of(t.world.district)
	var edges := _crossing_edges(graph)
	if not t.require(edges.size() >= CROSSINGS, "premise: %d crossings" % edges.size()):
		return
	var ground := {
		"streets": DistrictReads.get_district_street(t.world.district),
		"strips": Walk.crossings(t.world.district),
		"nodes": graph["nodes"],
	}
	for edge: Vector2i in edges.slice(0, CROSSINGS):
		await _meet(t, ground, edge)


## Send the two over `edge` from its two ends and watch them across.
func _meet(t: TestContext, ground: Dictionary, edge: Vector2i) -> void:
	var nodes: PackedVector2Array = ground["nodes"]
	var walkers: Array = []
	for pair: Array in [[&"a", edge], [&"b", Vector2i(edge.y, edge.x)]]:
		var way: Vector2i = pair[1]
		var civ := t.actor(pair[0])
		civ.global_position = nodes[way.x]
		t.controller(pair[0], &"head_for").head_for(way.x, way.y)
		walkers.append({
			"civ": civ, "to": nodes[way.y], "left": INF, "over": false, "back": 0.0,
			"off": Vector2.INF,
		})
	var both := func() -> bool:
		for w: Dictionary in walkers:
			_look(w, ground)
		return walkers.all(func(w: Dictionary) -> bool: return w["over"])
	var what := "crossing %s" % edge
	t.check(await t.until(both, CROSS_TIME), "%s: both got over" % what)
	for w: Dictionary in walkers:
		var who: String = "%s: %s" % [what, w["civ"].name]
		t.check(w["back"] < 12.0, "%s went %.0f px back" % [who, w["back"]])
		t.check(w["off"] == Vector2.INF, "%s left the crossing at %s" % [who, w["off"]])


func _look(w: Dictionary, ground: Dictionary) -> void:
	if w["over"]:
		return
	var at: Vector2 = w["civ"].global_position
	var left := at.distance_to(w["to"])
	w["back"] = maxf(w["back"], left - float(w["left"]))
	w["left"] = minf(w["left"], left)
	if not Walk.on_foot(ground["streets"], ground["strips"], at):
		w["off"] = at.round()
	w["over"] = left < 36.0


## Each edge of `graph` over a road, once.
func _crossing_edges(graph: Dictionary) -> Array:
	var blocks: PackedInt32Array = graph["blocks"]
	var out: Array = []
	for a in blocks.size():
		for b: int in graph["neighbours"][a]:
			if a < b and blocks[a] != blocks[b]:
				out.append(Vector2i(a, b))
	return out
