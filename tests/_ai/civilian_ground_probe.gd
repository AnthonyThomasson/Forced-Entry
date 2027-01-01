extends RefCounted
## Walking grounds of a test's own (not a test itself), laid on an open stretch of a district's
## road: `const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")`. Points are in the
## road's own frame: x along it, y across.

## An inner road this wide and long (px) holds the grounds.
const WIDE := 190.0
const LONG := 280.0


## The frame of such a road of `district`, or the identity when it has none.
static func frame(district: Node2D) -> Transform2D:
	for piece: Dictionary in DistrictReads.get_district_street(district):
		var rect: Rect2 = piece["rect"]
		var wide := minf(rect.size.x, rect.size.y)
		var long := maxf(rect.size.x, rect.size.y)
		if piece["role"] == "road" and wide >= WIDE and long >= LONG:
			var along := Vector2.RIGHT if rect.size.x > rect.size.y else Vector2.DOWN
			return Transform2D(along, along.rotated(PI * 0.5), rect.get_center())
	return Transform2D.IDENTITY


## A walking ground of the nodes `spots`, each in a block of `blocks`, joined by `edges` (pairs of
## their indices), with nothing solid.
static func of(at: Transform2D, spots: Array, blocks: Array, edges: Array) -> CivilianGround:
	var nodes: Array = spots.map(func(spot: Vector2) -> Vector2: return at * spot)
	var neighbours: Array = spots.map(func(_spot: Vector2) -> Array: return [])
	for edge: Array in edges:
		for k in 2:
			neighbours[edge[k]].append(edge[1 - k])
	return graph(nodes, neighbours, blocks)


## A walking ground of the walkway graph of `nodes`, `neighbours[i]` the nodes node `i` is joined
## to and `blocks[i]` its block, with nothing else in it.
static func graph(nodes: Array, neighbours: Array, blocks: Array) -> CivilianGround:
	var ground := CivilianGround.new()
	ground.nodes = PackedVector2Array(nodes)
	ground.neighbours.assign(neighbours)
	ground.blocks = PackedInt32Array(blocks)
	return ground


## Civilian `id` walking `ground` from the world point `from`, its choices drawn from `walk_seed`.
static func put(
	t: TestContext,
	id: StringName,
	ground: CivilianGround,
	from: Vector2,
	walk_seed: int,
) -> Node2D:
	var civ := t.actor(id)
	t.controller(id, &"walk_on").walk_on(ground, walk_seed)
	civ.global_position = from
	return civ


## Where `civ` stands in the frame `at`.
static func local(at: Transform2D, civ: Node2D) -> Vector2:
	return at.affine_inverse() * civ.global_position


## The footprint of each of `pieces`, as the streets' solids are read.
static func footprints(t: TestContext, pieces: Array) -> Array:
	var out: Array = []
	for hole: PackedVector2Array in NavBuilder.furniture_holes(t.world):
		var rect := Rect2(hole[0], Vector2.ZERO)
		for point in hole:
			rect = rect.expand(point)
		if pieces.any(func(piece: Node2D) -> bool: return rect.has_point(piece.global_position)):
			out.append(rect)
	return out
