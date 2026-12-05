extends UnitSuite
## Native unit suite for Navigation's counts that tests read (`NavHoles.walks` / `cuts`,
## `NavBands.most_at_once`, `NavSeams.rounds_exhausted_total`): the first bump of each registers its
## reset with the `StaticLedger` (interface 11), so one case's work is never counted in the next.
## Each case makes one kind of work only, so each bump is seen to register on its own.

## The side (plan px) of a tile of the welded row.
const SIDE := 64.0


## A footprint cut alone.
func test_a_footprint_cut_registers_the_holes_counts_reset() -> void:
	var body: Node2D = auto_free(Node2D.new())
	NavHoles.cut(body)
	assert_int(NavHoles.cuts).is_greater(0)
	StaticLedger.restore()
	assert_int(NavHoles.cuts).is_equal(0)


## A walk for the pieces of an empty house, which cuts nothing.
func test_a_walk_for_the_pieces_registers_the_holes_counts_reset() -> void:
	var house: Node2D = auto_free(Node2D.new())
	add_child(house)
	NavHoles.furniture(house)
	assert_int(NavHoles.walks).is_greater(0)
	StaticLedger.restore()
	assert_int(NavHoles.walks).is_equal(0)


## A band being baked.
func test_a_baked_band_registers_the_gauge_reset() -> void:
	NavBands.bake(AABB(Vector3.ZERO, Vector3(8, 1, 8)), 1, 0, func(_band: AABB) -> Dictionary:
		return { "vertices": PackedVector2Array(), "polygons": [] })
	assert_int(NavBands.most_at_once).is_greater(0)
	StaticLedger.restore()
	assert_int(NavBands.most_at_once).is_equal(0)


## A weld that runs out of rounds: a row of walkable tiles whose first holds nothing, over sources
## wholly obstructed, so each tile baked again loses its borders and the next must follow, a round
## each.
func test_a_weld_out_of_rounds_registers_the_seam_counts_reset() -> void:
	var holder: Node3D = auto_free(Node3D.new())
	add_child(holder)
	var row: Array = []
	for i in NavSeams.MAX_ROUNDS + 4:
		row.append(_tile(holder, i))
	row.reverse()  # far end first, so a round carries the change one tile on
	NavSeams.weld(row)
	assert_int(NavSeams.rounds_exhausted_total).is_greater(0)
	StaticLedger.restore()
	assert_int(NavSeams.rounds_exhausted_total).is_equal(0)


## The `at`th tile of a row under `holder`, baked to its whole square (the first to nothing), from
## a source whose floor is wholly obstructed.
func _tile(holder: Node3D, at: int) -> NavigationRegion3D:
	var rect := Rect2(at * SIDE, 0, SIDE, SIDE)
	var square := PackedVector2Array([
		rect.position, Vector2(rect.end.x, 0), rect.end, Vector2(rect.position.x, SIDE),
	])
	var tile := NavigationRegion3D.new()
	tile.enabled = false
	tile.set_meta(NavTiles.RECT_META, rect)
	holder.add_child(tile)
	var poly := NavigationPolygon.new()
	if at > 0:
		poly.vertices = square
		poly.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	var source := NavigationMeshSourceGeometryData2D.new()
	source.add_traversable_outline(square)
	source.add_obstruction_outline(square)
	poly.set_meta(NavSource.SOURCE_META, source)
	poly.set_meta(NavSource.ORIGIN_META, rect.position)
	NavSeams.take(tile, poly)
	return tile
