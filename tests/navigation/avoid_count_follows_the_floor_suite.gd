extends UnitSuite
## Native unit suite (pure logic) for `NavBake.frames_for`, how many frames an avoid map's bake
## lands after its start (`NavBakeConfig.avoid_frames`, `avoid_area`): the avoid map's thread is
## the district's floor baked again, so its count grows with the floor's area over the one the
## count was measured on, and a floor no bigger than that keeps it. The expected values are read
## off that description, not worked out the way the code does.

const REFERENCE := Rect2(0, 0, 3556, 5114)


func _site(size: Vector2) -> NavSite:
	return NavSite.new(null, [], NavBuilder.AGENT_RADIUS, Rect2(Vector2.ZERO, size))


func test_a_floor_no_bigger_than_the_measured_one_keeps_the_count() -> void:
	assert_int(NavBake.frames_for(_site(REFERENCE.size), true)).is_equal(NavBakeConfig.avoid_frames)
	assert_int(NavBake.frames_for(_site(REFERENCE.size * 0.5), true)).is_equal(
		NavBakeConfig.avoid_frames)


func test_a_floor_twice_the_area_takes_twice_the_frames() -> void:
	var twice := _site(Vector2(NavBakeConfig.avoid_area * 2.0 / 1000.0, 1000.0))
	assert_int(NavBake.frames_for(twice, true)).is_equal(2 * NavBakeConfig.avoid_frames)


func test_the_planning_bake_and_the_ring_keep_their_counts_whatever_the_floor() -> void:
	var big := _site(REFERENCE.size * 2.0)
	assert_int(NavBake.frames_for(big)).is_equal(NavBakeConfig.district_frames)
	assert_int(NavBake.frames_for(big, false, true)).is_equal(NavBakeConfig.ring_frames)


func test_a_lone_house_keeps_the_house_count() -> void:
	assert_int(NavBake.frames_for(null, true)).is_equal(NavBakeConfig.house_frames)
	assert_int(NavBake.frames_for(_site(Vector2.ZERO), true)).is_equal(NavBakeConfig.house_frames)


func test_the_measured_floor_is_the_curbs_off_districts() -> void:
	# 3556 x 5114: the district's walkable footprint with no parking lane (curbs off).
	assert_float(REFERENCE.get_area()).is_less_equal(NavBakeConfig.avoid_area)
