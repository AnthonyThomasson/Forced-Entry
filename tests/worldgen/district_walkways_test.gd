extends GameTest
## The walkway graph of a district (#270, interface 1): every block's sidewalk has a node in each of
## its corners and an edge along each of its sides; nodes lie on the sidewalk floors and edges walk
## them, leaving the sidewalk only inside a crossing's strip, one edge over each
## crossing of the inner roads; none meets a tower (the house among them) or its podium, or a lamp;
## a walk over a parking lot's driveway stays on the sidewalk (#295); and the graph hangs together.
## Read through `DistrictWalkways` against the district's published
## pieces (`DistrictReads`, `WorldGen.get_streetlights`) and the crossings its floors drew.

const District := preload("res://tests/_worldgen/district_probe.gd")
const Curbs := preload("res://tests/_worldgen/curb_probe.gd")
## `[seed, forced house plan]`.
const WORLDS := [[1, ""], [2, ""], [3, "garage_home"]]
## A tower's body past its rooms: its wall (6) and the podium band (20).
const TOWER_BODY := 26.0
## An edge is walked in steps of this (px).
const STEP := 4.0
## An edge keeps this far (px) from a lamp's centre: its post (7) and a walker's body.
const LAMP_CLEAR := 24.0
## The inner roads' crossings: 2 roads of 3 segments with 2 ends, in each of the 2 axes.
const INNER_CROSSINGS := 24
## A probe this far (px) past a crossing's end lies on the sidewalk there, if there is one.
const PAST := 8.0
## The sidewalk's depth (px): the square this big in a corner of a block's pavement is that corner.
const SIDEWALK := 80.0
## A block's corners in turn round it, as fractions of its pavement's size.
const CORNERS := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]

## How many inner crossings, over all the worlds, run over a parking lane and over a kerb extension.
var _parked := { "curb_lane": 0, "kerb": 0 }


func describe() -> Dictionary:
	return {
		"name": "A district's walkway graph keeps to sidewalks and crossings",
		"description": "Nodes lie on sidewalk floors and edges walk them, crossing a road only "
			+ "inside an inner crossing, never into a tower or a lamp; the graph hangs together.",
		"tags": ["worldgen", "district", "street", "walkway", "crossing"],
		"timeout": 180.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))


## Every node: on a sidewalk floor and outside every tower's body.
func _check_nodes(t: TestContext, label: String, nodes: PackedVector2Array, world: Array) -> void:
	var streets: Array = world[0]
	var towers: Array = world[1]
	for p: Vector2 in nodes:
		t.check(
			District.covered(streets, p, "sidewalk"),
			"%s: the node at %s is not on a sidewalk" % [label, p.round()],
		)
		for tower: Dictionary in towers:
			t.check(
				not (tower["rect"] as Rect2).grow(TOWER_BODY).has_point(p),
				"%s: the node at %s is in the tower of block %d"
					% [label, p.round(), tower["block"]],
			)


## Every block's sidewalk, the house's too, has a node by each of its four corners and an edge along
## each of its four sides.
func _check_every_block(t: TestContext, label: String, graph: Dictionary, streets: Array) -> void:
	var pavements := _pavements(streets)
	if not t.require(
		pavements.size() == District.GRID * District.GRID,
		"premise: %s has a sidewalk round every block (%d)" % [label, pavements.size()],
	):
		return
	for block: int in pavements:
		var found := _corner_nodes(graph["nodes"], pavements[block])
		for c in CORNERS.size():
			var at := "%s: block %d, corner %s" % [label, block, CORNERS[c]]
			var next := (c + 1) % CORNERS.size()
			if not t.check(found[c] >= 0, "%s has no node" % at) or found[next] < 0:
				continue
			t.check(
				graph["neighbours"][found[c]].has(found[next]),
				"%s has no edge along the side to corner %s" % [at, CORNERS[next]],
			)


## The sidewalk of each block (`block` -> Rect2): its tiles merged.
func _pavements(streets: Array) -> Dictionary:
	var pavements := {}
	for piece: Dictionary in streets:
		if piece["role"] != "block":
			continue
		var block: int = piece["block"]
		pavements[block] = (
			(pavements[block] as Rect2).merge(piece["rect"]) if pavements.has(block)
			else piece["rect"]
		)
	return pavements


## The node in each corner square of `pavement`, in `CORNERS`' order (-1 for none).
func _corner_nodes(nodes: PackedVector2Array, pavement: Rect2) -> Array:
	var found: Array = []
	for corner: Vector2 in CORNERS:
		var square := Rect2(
			pavement.position + pavement.size * corner - corner * SIDEWALK,
			Vector2(SIDEWALK, SIDEWALK),
		)
		var index := -1
		for i in nodes.size():
			if square.has_point(nodes[i]):
				index = i
		found.append(index)
	return found


## The crossing strips of `streets` in world space, as their floors drew them, that have a sidewalk
## at both ends: the inner roads'. The strips of a road tile and of the parking lanes beside it are
## one crossing, from the sidewalk at one side of the road to the sidewalk at the other.
func _inner_crossings(streets: Array) -> Array:
	var drawn: Array = []
	for piece: Dictionary in streets:
		var layer: Node = piece["node"].get_node_or_null("StreetMarks")
		if layer == null:
			continue
		for strip: Rect2 in layer.laid("crossing"):
			drawn.append(Rect2((piece["rect"] as Rect2).position + strip.position, strip.size))
	var strips: Array = []
	for strip: Rect2 in _joined(drawn):
		var across := Vector2.RIGHT if strip.size.x > strip.size.y else Vector2.DOWN
		var reach := across * (maxf(strip.size.x, strip.size.y) * 0.5 + PAST)
		if (District.covered(streets, strip.get_center() - reach, "sidewalk")
				and District.covered(streets, strip.get_center() + reach, "sidewalk")):
			strips.append(strip)
	return strips


## `strips` with each run of them that lie end to end across a road, level along it, made one.
func _joined(strips: Array) -> Array:
	var out: Array = strips.duplicate()
	var merged := true
	while merged:
		merged = false
		for a in out.size():
			for b in range(a + 1, out.size()):
				if _abut(out[a], out[b]):
					out[a] = (out[a] as Rect2).merge(out[b])
					out.remove_at(b)
					merged = true
					break
			if merged:
				break
	return out


## Whether crossing strips `a` and `b` touch side by side, with the same extent along the road.
func _abut(a: Rect2, b: Rect2) -> bool:
	var level_x := absf(a.position.x - b.position.x) < 0.5 and absf(a.size.x - b.size.x) < 0.5
	var level_y := absf(a.position.y - b.position.y) < 0.5 and absf(a.size.y - b.size.y) < 0.5
	var touch_y := absf(a.end.y - b.position.y) < 0.5 or absf(b.end.y - a.position.y) < 0.5
	var touch_x := absf(a.end.x - b.position.x) < 0.5 or absf(b.end.x - a.position.x) < 0.5
	return (level_x and touch_y) or (level_y and touch_x)


## The points every `STEP` px along the straight walk from `a` to `b`, both ends included.
func _along(a: Vector2, b: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps := maxi(1, ceili(a.distance_to(b) / STEP))
	for i in steps + 1:
		points.append(a.lerp(b, float(i) / steps))
	return points


## Each edge of `graph` once, as `[from, to]` points, checked to be listed from both its ends.
func _edges(t: TestContext, label: String, graph: Dictionary) -> Array:
	var nodes: PackedVector2Array = graph["nodes"]
	var neighbours: Array = graph["neighbours"]
	var edges: Array = []
	if not t.require(
		neighbours.size() == nodes.size(),
		"%s: %d neighbour lists for %d nodes" % [label, neighbours.size(), nodes.size()],
	):
		return edges
	for a in nodes.size():
		t.check(
			neighbours[a].size() >= 2,
			"%s: the node at %s is a dead end" % [label, nodes[a].round()],
		)
		for b: int in neighbours[a]:
			t.check(a != b and neighbours[b].has(a), "%s: %d-%d is one-way" % [label, a, b])
			if a < b:
				edges.append([nodes[a], nodes[b]])
	return edges


## Every edge keeps off the towers and the lamps and, wherever it leaves the sidewalk, runs inside
## an inner crossing; each inner crossing carries exactly one edge.
func _check_edges(t: TestContext, label: String, edges: Array, district: Node2D) -> void:
	var streets := DistrictReads.get_district_street(district)
	var crossings := _inner_crossings(streets)
	if not t.require(
		crossings.size() == INNER_CROSSINGS,
		"premise: %s has %d inner crossings" % [label, crossings.size()],
	):
		return
	_note_parked(t, label, streets, crossings)
	_check_parked_zebras(t, label, streets)
	var carried := {}
	for edge: Array in edges:
		var used := {}
		var at := "%s: the edge %s to %s" % [label, edge[0].round(), edge[1].round()]
		for p: Vector2 in _along(edge[0], edge[1]):
			if District.covered(streets, p, "sidewalk"):
				continue
			var over := crossings.filter(func(c: Rect2) -> bool: return c.has_point(p))
			if not t.check(
				not over.is_empty(),
				"%s leaves the sidewalk outside a crossing at %s" % [at, p.round()],
			):
				break
			used[over[0]] = true
		for strip: Rect2 in used:
			carried[strip] = carried.get(strip, 0) + 1
		_check_clear(t, at, edge, district)
	for strip: Rect2 in crossings:
		t.check(
			carried.get(strip, 0) == 1,
			"%s: the crossing %s carries %d edges" % [label, strip, carried.get(strip, 0)],
		)


## Counts the `crossings` that run over a parking lane or a kerb extension (a floor of `streets`
## with that role under it); each is one strip over the whole road and its parked side at least:
## the road's driving width and a lane.
func _note_parked(t: TestContext, label: String, streets: Array, crossings: Array) -> void:
	for strip: Rect2 in crossings:
		var over := streets.filter(
			func(piece: Dictionary) -> bool: return (piece["rect"] as Rect2).intersects(strip),
		)
		for role: String in _parked:
			if over.any(func(piece: Dictionary) -> bool: return piece["role"] == role):
				_parked[role] += 1
				_check_wide(t, "%s: the crossing %s over a %s" % [label, strip, role], strip)


## Every parked side that ends at a junction where its road tile has a zebra has its own zebra, laid
## across it: the crossing runs kerb to kerb over a parking lane or a kerb extension too. Fails for
## a parked side with none (it is not dropped from the count the way a strip with no sidewalk
## at both ends is).
func _check_parked_zebras(t: TestContext, label: String, streets: Array) -> void:
	var roads := Curbs.of_role(streets, "road")
	var parked := Curbs.of_role(streets, "curb_lane") + Curbs.of_role(streets, "kerb")
	var checked := 0
	for road: Dictionary in roads:
		var rect: Rect2 = road["rect"]
		var along_x: bool = road["node"].marks["along_x"]
		for entry: Dictionary in road["node"].marks["crossings"]:
			var side: Vector2 = entry["side"]
			for lane: Dictionary in parked:
				var lane_rect: Rect2 = lane["rect"]
				if lane["node"].marks["along_x"] != along_x:
					continue
				if Curbs.beside(lane_rect, rect, along_x) == Vector2.ZERO:
					continue
				if not _ends_with(lane_rect, rect, side):
					continue
				checked += 1
				var at := "%s: the %s at %s, by the road ending at %s" % [
					label, lane["role"], lane_rect.position, side,
				]
				var entries: Array = lane["node"].marks["crossings"]
				t.check(
					entries.any(func(c: Dictionary) -> bool: return c["side"] == side),
					"%s, has no crossing" % at,
				)
				var layer: Node = lane["node"].get_node_or_null("StreetMarks")
				t.check(
					layer != null and not layer.laid("crossing").is_empty(),
					"%s, has no zebra laid" % at,
				)
	t.check(checked > 0, "premise: %s has a parked side at a junction end" % label)


## Whether `lane` ends level with `road` at its `side` end.
func _ends_with(lane: Rect2, road: Rect2, side: Vector2) -> bool:
	match side:
		Vector2.UP:
			return absf(lane.position.y - road.position.y) < 0.5
		Vector2.DOWN:
			return absf(lane.end.y - road.end.y) < 0.5
		Vector2.LEFT:
			return absf(lane.position.x - road.position.x) < 0.5
	return absf(lane.end.x - road.end.x) < 0.5


## The crossing `strip` is its road's driving width and a lane across at the least.
func _check_wide(t: TestContext, at: String, strip: Rect2) -> void:
	t.check(
		maxf(strip.size.x, strip.size.y) >= Curbs.DRIVING + Curbs.LANE - 0.5,
		"%s is not its road and lane wide" % at,
	)


## The straight walk of `edge` enters no tower and passes no lamp closer than `LAMP_CLEAR`.
func _check_clear(t: TestContext, at: String, edge: Array, district: Node2D) -> void:
	var points := _along(edge[0], edge[1])
	var lamps := WorldGen.get_streetlights(district)
	if not t.require(not lamps.is_empty(), "premise: %s: the district has no lamps" % at):
		return
	for tower: Dictionary in DistrictReads.get_towers(district):
		var body := (tower["rect"] as Rect2).grow(TOWER_BODY)
		t.check(
			not Array(points).any(func(p: Vector2) -> bool: return body.has_point(p)),
			"%s enters the tower of block %d" % [at, tower["block"]],
		)
	for lamp: Dictionary in lamps:
		var near := Geometry2D.get_closest_point_to_segment(lamp["pos"], edge[0], edge[1])
		t.check(
			near.distance_to(lamp["pos"]) >= LAMP_CLEAR,
			"%s runs into the lamp at %s" % [at, lamp["pos"]],
		)


## Every driveway of a lot is walked over by an edge along its block's sidewalk, on sidewalk all
## the way across it.
func _check_driveways(t: TestContext, label: String, edges: Array, district: Node2D) -> void:
	var lots := DistrictReads.get_lots(district)
	t.require(not lots.is_empty(), "premise: %s has parking lots" % label)
	var streets := DistrictReads.get_district_street(district)
	for lot: Dictionary in lots:
		var driveway: Rect2 = lot["driveway"]
		var over := 0
		var off := 0
		for edge: Array in edges:
			var across := Array(_along(edge[0], edge[1])).filter(
				func(p: Vector2) -> bool: return driveway.has_point(p),
			)
			over += 1 if across.size() * STEP >= SIDEWALK else 0
			off += across.filter(
				func(p: Vector2) -> bool: return not District.covered(streets, p, "sidewalk"),
			).size()
		var at := "%s: the driveway of block %d" % [label, lot["block"]]
		t.check(over == 1, "%s is crossed by %d walkway edges" % [at, over])
		t.check(off == 0, "%s: its walk leaves the sidewalk at %d points" % [at, off])


## Every node can be walked to from the first.
func _check_connected(t: TestContext, label: String, graph: Dictionary) -> void:
	var neighbours: Array = graph["neighbours"]
	var reached := { 0: true }
	var open: Array = [0]
	while not open.is_empty():
		for b: int in neighbours[open.pop_back()]:
			if not reached.has(b):
				reached[b] = true
				open.append(b)
	t.check(
		reached.size() == neighbours.size(),
		"%s: only %d of %d nodes are connected" % [label, reached.size(), neighbours.size()],
	)


## A point by a node snaps to it; a graph with no nodes has none to snap to.
func _check_nearest(t: TestContext, label: String, graph: Dictionary) -> void:
	var nodes: PackedVector2Array = graph["nodes"]
	for i in nodes.size():
		var got := DistrictWalkways.nearest(graph, nodes[i] + Vector2(7, -5))
		t.check(got == i, "%s: the point by node %d snaps to %d" % [label, i, got])
	var none := DistrictWalkways.of(null)
	t.check(none["nodes"].is_empty(), "no district still has walkway nodes")
	t.check(DistrictWalkways.nearest(none, Vector2.ZERO) == -1, "an empty graph snaps to a node")


## What `of` hands out is the caller's own: changing it leaves the district's graph as it was.
func _check_copy(t: TestContext, label: String, district: Node2D) -> void:
	var mine := DistrictWalkways.of(district)
	var nodes: PackedVector2Array = mine["nodes"]
	var first: Vector2 = nodes[0]
	var links: int = mine["neighbours"][0].size()
	mine["nodes"][0] = first + Vector2.ONE
	mine["neighbours"][0].append(0)
	var again := DistrictWalkways.of(district)
	t.check(again["nodes"][0] == first, "%s: a caller's change moved a node" % label)
	t.check(again["neighbours"][0].size() == links, "%s: a caller's change added a link" % label)


func run(t: TestContext) -> void:
	for world: Array in WORLDS:
		var label := "seed %d %s" % world
		var district := WorldGen.generate_district(
			world[0],
			world[1],
			District.ENTRANCE,
			t.world,
		)
		var streets := DistrictReads.get_district_street(district)
		var graph := DistrictWalkways.of(district)
		var nodes: PackedVector2Array = graph["nodes"]
		_check_nodes(t, label, nodes, [streets, DistrictReads.get_towers(district)])
		_check_every_block(t, label, graph, streets)
		var edges := _edges(t, label, graph)
		_check_edges(t, label, edges, district)
		_check_driveways(t, label, edges, district)
		_check_connected(t, label, graph)
		_check_nearest(t, label, graph)
		_check_copy(t, label, district)
		district.queue_free()
		await t.frames(2)
	for role: String in _parked:
		t.check(_parked[role] > 0, "premise: the worlds cross a road with a %s" % role)
