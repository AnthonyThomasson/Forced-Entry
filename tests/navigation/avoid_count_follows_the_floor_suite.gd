extends UnitSuite
## Native unit suite (pure logic) for `NavBake.frames_for`, how many frames an avoid map's bake
## lands after its start (`NavBakeConfig.avoid_frames`, `avoid_area`): the avoid map's thread is
## the district's floor baked again, so its count grows with the floor's area over the one the
## count was measured on, and a floor no bigger than that keeps it. The expected values are read
## off that description (the numbers are the spec's, not read back from `NavBakeConfig`).

## The district's walkable footprint with no parking lane (curbs off): 3556 x 5114 px, under the
## 18.2 million px squared the count of 22 frames was measured on (`domain-navigation`,
## `rebake.md`).
const REFERENCE := Rect2(0, 0, 3556, 5114)


func _site(size: Vector2) -> NavSite:
	return NavSite.new(null, [], NavBuilder.AGENT_RADIUS, Rect2(Vector2.ZERO, size))


## A floor of `million` million px squared, 1000 px wide.
func _floor(million: float) -> NavSite:
	return _site(Vector2(1000.0, million * 1000.0))


func test_a_floor_no_bigger_than_the_measured_one_keeps_the_count() -> void:
	assert_int(NavBake.frames_for(_site(REFERENCE.size), true)).is_equal(22)
	assert_int(NavBake.frames_for(_site(REFERENCE.size * 0.5), true)).is_equal(22)
	assert_int(NavBake.frames_for(_floor(18.2), true)).is_equal(22)


func test_a_bigger_floor_takes_frames_in_proportion_to_its_area() -> void:
	# 22 x 36.4 / 18.2 = 44 (twice the area); 22 x 24.7 / 18.2 = 29.86, so 30 (the match seed with
	# parking lanes); 22 x 30.6 / 18.2 = 36.99, so 37 (the biggest floor of 200 seeds).
	assert_int(NavBake.frames_for(_floor(36.4), true)).is_equal(44)
	assert_int(NavBake.frames_for(_floor(24.7), true)).is_equal(30)
	assert_int(NavBake.frames_for(_floor(30.6), true)).is_equal(37)


func test_the_frames_a_floor_adds_to_the_base_count() -> void:
	assert_int(NavBake.avoid_frames_over(_floor(24.7))).is_equal(8)
	assert_int(NavBake.avoid_frames_over(_floor(30.6))).is_equal(15)
	assert_int(NavBake.avoid_frames_over(_site(REFERENCE.size))).is_equal(0)


func test_the_planning_bake_and_the_ring_keep_their_counts_whatever_the_floor() -> void:
	var big := _site(REFERENCE.size * 2.0)
	assert_int(NavBake.frames_for(big)).is_equal(36)
	assert_int(NavBake.frames_for(big, false, true)).is_equal(7)


func test_a_lone_house_keeps_the_house_count() -> void:
	assert_int(NavBake.frames_for(null, true)).is_equal(3)
	assert_int(NavBake.frames_for(_site(Vector2.ZERO), true)).is_equal(3)
