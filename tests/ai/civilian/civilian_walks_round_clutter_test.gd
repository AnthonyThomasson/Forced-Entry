extends GameTest
## #270, docs/civilians.md: solid sidewalk clutter stands on the walkway line, and a civilian walks
## round it, its centre staying on the sidewalk (its body may overhang the road). One civilian each
## for several pieces with no street lamp beside them (a lamp there can seal the side), tower-flush
## sides among them.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const SOLID := ["vending_machine", "street_bench", "street_bin"]
const PIECES := 8
## No lamp stands within this (px) of a piece walked round.
const LAMP_CLEAR := 90.0
## Each starts and finishes this far (px) before and past its piece.
const RUN := 90.0


func describe() -> Dictionary:
	return {
		"name": "Civilians walk round the clutter on their sidewalk",
		"description": "Civilians headed past benches, vending machines and bins on the walkway "
			+ "line each get past, their centres on the sidewalk.",
		"tags": ["ai", "civilian", "district", "walkway", "steering"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	for i in PIECES:
		s.actor(StringName("civ%d" % i), &"civilian", Vector2(i * 40.0, 200))


func run(t: TestContext) -> void:
	var district: Node2D = t.world.district
	var graph := DistrictWalkways.of(district)
	var spots := _spots(district, graph)
	if not t.require(spots.size() == PIECES, "premise: %d pieces on the line" % spots.size()):
		return
	var walkers: Array = []
	for i in PIECES:
		walkers.append(_send(t, StringName("civ%d" % i), spots[i], graph["nodes"]))
	var streets := DistrictReads.get_district_street(district)
	var strips := Walk.crossings(district)
	var all_past := func() -> bool:
		for w: Dictionary in walkers:
			if w["past"]:
				continue
			var at: Vector2 = w["civ"].global_position
			if not Walk.on_foot(streets, strips, at):
				w["off"] = at.round()
			w["past"] = (at - w["on"]).dot(w["along"]) > RUN * 0.6
		return walkers.all(func(w: Dictionary) -> bool: return w["past"])
	await t.until(all_past, 10.0)
	for w: Dictionary in walkers:
		var what: String = "%s past the %s at %s" % [w["civ"].name, w["key"], w["on"].round()]
		t.check(w["past"], "%s (it stands at %s)" % [what, w["civ"].global_position.round()])
		t.check(w["off"] == Vector2.INF, "%s left the sidewalk at %s" % [what, w["off"]])


## Stand civilian `id` short of `spot`'s piece and head it along the edge past it.
func _send(
	t: TestContext,
	id: StringName,
	spot: Dictionary,
	nodes: PackedVector2Array,
) -> Dictionary:
	var edge: Vector2i = spot["edge"]
	var along := (nodes[edge.y] - nodes[edge.x]).normalized()
	var civ := t.actor(id)
	civ.global_position = spot["on"] - along * RUN
	t.controller(id, &"head_for").head_for(edge.x, edge.y)
	return {
		"civ": civ, "on": spot["on"], "along": along, "past": false, "off": Vector2.INF,
		"key": spot["key"],
	}


## Solid pieces on a sidewalk side's line, away from its corners, one a side:
## `{ edge, on, key }`, `on` the point of the line by the piece.
func _spots(district: Node2D, graph: Dictionary) -> Array:
	var nodes: PackedVector2Array = graph["nodes"]
	var out: Array = []
	for edge in Walk.sidewalk_edges(graph):
		var a := nodes[edge.x]
		var b := nodes[edge.y]
		for piece: Dictionary in WorldGen.get_clutter(district):
			if not piece["key"] in SOLID:
				continue
			var at: Vector2 = piece["node"].global_position
			if _by_lamp(district, at):
				continue
			var on := Geometry2D.get_closest_point_to_segment(at, a, b)
			if (at.distance_to(on) < 12.0
					and on.distance_to(a) > RUN + 8.0
					and on.distance_to(b) > RUN + 8.0):
				out.append({ "edge": edge, "on": on, "key": piece["key"] })
				break
		if out.size() == PIECES:
			break
	return out


## Whether a street lamp stands beside `at`.
func _by_lamp(district: Node2D, at: Vector2) -> bool:
	return WorldGen.get_streetlights(district).any(
		func(lamp: Dictionary) -> bool: return at.distance_to(lamp["pos"]) < LAMP_CLEAR,
	)
