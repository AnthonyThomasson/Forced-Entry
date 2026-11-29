class_name DistrictWalkways
## World Generation domain: a district's walkway graph, where someone on foot goes, as pure data
## worked out from its layout (`DistrictLayout.compute`): a ring along the middle of every block's
## sidewalk and one edge over every crossing of the inner roads. A node is a corner of a ring,
## which is also the landing of the crossings leaving that corner. The ring stands
## `walkway_inset` in from the curb, so no node or edge meets a tower or its podium, and a crossing
## edge runs inside the crossing's strip. The crossings of the outer ring roads, which lead only to
## the shells, are no part of it. Street furniture is not routed round.

## The corners of a ring, in the order their nodes are laid: block `b`'s corner `c` is node
## `b * CORNERS + c`.
enum Corner {
	TOP_LEFT,
	TOP_RIGHT,
	BOTTOM_RIGHT,
	BOTTOM_LEFT,
}

const CORNERS := 4


## The walkway graph of a generated `district` in WORLD space: `{ nodes, neighbours }`, `nodes` a
## PackedVector2Array of waypoints, `neighbours` an Array parallel to it, each a PackedInt32Array
## of the nodes a straight walk away (both ways round: `b` in `neighbours[a]` has `a` in
## `neighbours[b]`), and `blocks` a PackedInt32Array parallel to them of each node's block (an edge
## between two blocks is a crossing). A copy: the caller may change it. All empty for a null
## district.
static func of(district: Node2D) -> Dictionary:
	if district == null or not district.has_meta("walkways"):
		return { "nodes": PackedVector2Array(), "neighbours": [], "blocks": PackedInt32Array() }
	return (district.get_meta("walkways") as Dictionary).duplicate(true)


## The node of `graph` (`of`) nearest `point`, -1 for a graph with none. Straight-line distance:
## the walk there may have to go round something.
static func nearest(graph: Dictionary, point: Vector2) -> int:
	var nodes: PackedVector2Array = graph["nodes"]
	var best := -1
	for i in nodes.size():
		if best < 0 or point.distance_squared_to(nodes[i]) < point.distance_squared_to(nodes[best]):
			best = i
	return best


## The graph of the district of `layout` (`DistrictLayout.compute`) shifted by `delta`, as `of`
## describes it. For `DistrictSpawner`.
static func build(layout: Dictionary, delta: Vector2) -> Dictionary:
	var nodes := PackedVector2Array()
	var neighbours: Array = []
	for block: Dictionary in layout["blocks"]:
		var pavement := DistrictLayout.shifted(block["area"], delta).grow(
			WorldGenDistrictConfig.sidewalk,
		)
		var ring := pavement.grow(-WorldGenDistrictConfig.walkway_inset)
		# In `Corner`'s order.
		nodes.append_array(PackedVector2Array([
			ring.position,
			Vector2(ring.end.x, ring.position.y),
			ring.end,
			Vector2(ring.position.x, ring.end.y),
		]))
	var blocks := PackedInt32Array()
	for i in nodes.size():
		neighbours.append(PackedInt32Array())
		blocks.append(floori(float(i) / CORNERS))
	for edge: Vector2i in _rings() + _crossings():
		neighbours[edge.x].append(edge.y)
		neighbours[edge.y].append(edge.x)
	return { "nodes": nodes, "neighbours": neighbours, "blocks": blocks }


## The edges along the sidewalks: each block's corners joined round in turn.
static func _rings() -> Array[Vector2i]:
	var edges: Array[Vector2i] = []
	for block in DistrictLayout.GRID * DistrictLayout.GRID:
		for corner in CORNERS:
			edges.append(Vector2i(_node(block, corner), _node(block, (corner + 1) % CORNERS)))
	return edges


## The edges over the inner roads: between each block and the one east of it, and the one south of
## it, the two crossings at the ends of the road between them.
static func _crossings() -> Array[Vector2i]:
	var edges: Array[Vector2i] = []
	var grid := DistrictLayout.GRID
	for block in grid * grid:
		if block % grid < grid - 1:
			var east := block + 1
			edges.append(Vector2i(_node(block, Corner.TOP_RIGHT), _node(east, Corner.TOP_LEFT)))
			edges.append(
				Vector2i(_node(block, Corner.BOTTOM_RIGHT), _node(east, Corner.BOTTOM_LEFT)),
			)
		if block + grid < grid * grid:
			var south := block + grid
			edges.append(Vector2i(_node(block, Corner.BOTTOM_LEFT), _node(south, Corner.TOP_LEFT)))
			edges.append(
				Vector2i(_node(block, Corner.BOTTOM_RIGHT), _node(south, Corner.TOP_RIGHT)),
			)
	return edges


## The node at `corner` of block `block`'s ring.
static func _node(block: int, corner: int) -> int:
	return block * CORNERS + corner
