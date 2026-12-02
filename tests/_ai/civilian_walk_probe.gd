extends RefCounted
## Shared reads of the civilian walking tests (not a test itself):
## `const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")`. The ground a civilian may
## stand on is read from the district's published pieces, not from the walkway graph under test.

const District := preload("res://tests/_worldgen/district_probe.gd")
## The district the walking tests are walked in.
const SEED := 23
const PLAN := "garage_home"
## A side is close by a tower where its podium stands this near (px) the line.
const FLUSH := 16.0
## How much of each end of a side is left out when it is timed (px).
const ENDS := 60.0
## A district the walking tests that need sides close by a tower are walked in: with its parking
## lots it has several.
const TOWER_SEED := 9


## The strips of `district`'s roads that are crossings, as its floors drew them (world space).
static func crossings(district: Node2D) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for piece: Dictionary in DistrictReads.get_district_street(district):
		var rect: Rect2 = piece["rect"]
		for mark: Dictionary in piece["node"].marks.get("crossings", []):
			out.append(_end_strip(rect, mark["side"], mark["reach"]))
	return out


## Whether `p` is on a sidewalk floor of `streets` or in one of the crossing `strips`.
static func on_foot(streets: Array, strips: Array[Rect2], p: Vector2) -> bool:
	return District.covered(streets, p, "sidewalk") or strips.any(
		func(strip: Rect2) -> bool: return strip.grow(0.5).has_point(p),
	)


## The tower of `district` whose rooms hold `p` (the house among them), or -1.
static func tower_at(district: Node2D, p: Vector2) -> int:
	for tower: Dictionary in DistrictReads.get_towers(district):
		if (tower["rect"] as Rect2).has_point(p):
			return tower["block"]
	return -1


## The edges of the walkway `graph` along a block's sidewalk, as `Vector2i(from, to)`, each once.
static func sidewalk_edges(graph: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var neighbours: Array = graph["neighbours"]
	var blocks: PackedInt32Array = graph["blocks"]
	for a in neighbours.size():
		for b: int in neighbours[a]:
			if a < b and blocks[a] == blocks[b]:
				out.append(Vector2i(a, b))
	return out


## The strip `reach` px deep along the end of `rect` at `side`, the whole way across it.
static func _end_strip(rect: Rect2, side: Vector2, reach: float) -> Rect2:
	var deep := Vector2(reach, rect.size.y) if side.x != 0.0 else Vector2(rect.size.x, reach)
	var at := rect.position
	if side == Vector2.RIGHT:
		at.x = rect.end.x - reach
	elif side == Vector2.DOWN:
		at.y = rect.end.y - reach
	return Rect2(at, deep)


## Up to `limit` sidewalk sides of the walkway `graph` with a podium within `FLUSH` px of the line
## (a tower hems the side in), and no bench, vending machine or bin on it (one of those by a lamp
## can shut the side).
static func tower_sides(district: Node2D, graph: Dictionary, limit: int) -> Array:
	var nodes: PackedVector2Array = graph["nodes"]
	var podiums := _long_footprints(district)
	var clutter := _solid_clutter(district)
	var out: Array = []
	for edge in sidewalk_edges(graph):
		var from := nodes[edge.x].move_toward(nodes[edge.y], ENDS)
		var to := nodes[edge.y].move_toward(nodes[edge.x], ENDS)
		var near := func(at: Vector2) -> float:
			return at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to))
		var flush := podiums.any(
			func(at: Vector2) -> bool: return near.call(at) < FLUSH + 16.0,
		)
		var cluttered := clutter.any(func(at: Vector2) -> bool: return near.call(at) < 40.0)
		if flush and not cluttered and out.size() < limit:
			out.append(edge)
	return out


## The middle of each long solid footprint of the district (its podiums).
static func _long_footprints(district: Node2D) -> Array:
	var out: Array = []
	for hole: PackedVector2Array in NavBuilder.furniture_holes(district):
		var box := Rect2(hole[0], Vector2.ZERO)
		for point in hole:
			box = box.expand(point)
		if maxf(box.size.x, box.size.y) > 80.0:
			out.append(box.get_center())
	return out


## Where each bench, vending machine and bin stands.
static func _solid_clutter(district: Node2D) -> Array:
	var solid := WorldGen.get_clutter(district).filter(
		func(piece: Dictionary) -> bool:
			return piece["key"] in ["street_bench", "vending_machine", "street_bin"],
	)
	return solid.map(
		func(piece: Dictionary) -> Vector2: return (piece["node"] as Node2D).global_position,
	)
