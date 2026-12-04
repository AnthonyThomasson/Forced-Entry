extends UnitSuite
## Native unit suite for Navigation's counts that tests read (`NavHoles.walks` / `cuts`,
## `NavBands.most_at_once`): the first bump of each registers its reset with the `StaticLedger`
## (interface 11), so one case's work is never counted in the next. Each case makes one kind of work
## only, so each bump is seen to register on its own.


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
