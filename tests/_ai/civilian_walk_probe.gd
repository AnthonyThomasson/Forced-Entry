extends RefCounted
## Shared reads of the civilian walking tests (not a test itself):
## `const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")`. The ground a civilian may
## stand on is read from the district's published pieces, not from the walkway graph under test.

const District := preload("res://tests/_worldgen/district_probe.gd")
## The district the walking tests are walked in.
const SEED := 23
const PLAN := "garage_home"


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
