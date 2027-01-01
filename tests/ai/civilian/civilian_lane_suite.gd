extends UnitSuite
## Native unit suite (pure logic) for the civilian lane (`civilian_lane.gd`, docs/civilians.md CV3):
## a solid's rect is laid in the frame of the edge, whatever way the edge runs, so a body's centre
## is clear of it wherever it is not on it. The expected points are read off the picture: a lot
## `Rect2(90, 90, 100, 100)` and a leg from (0, 0) to (300, 300).

const Lane := preload("res://scenes/ai/civilian/civilian_lane.gd")
## A lane's bounds across the edge that never limit it.
const WIDE := Vector2(-10_000.0, 10_000.0)
const LOT := Rect2(90.0, 90.0, 100.0, 100.0)


## A lane from `a` to `b` with `solids` alone solid.
func _lane(a: Vector2, b: Vector2, solids: Array) -> RefCounted:
	var lane := Lane.new()
	lane.lay(a, b, WIDE, 0.0, solids)
	return lane


func test_a_diagonal_leg_reads_a_solid_across_it_as_the_solid() -> void:
	var lane := _lane(Vector2.ZERO, Vector2(300.0, 300.0), [LOT])
	# Inside the lot, off the leg's own line.
	for inside: Vector2 in [Vector2(100.0, 180.0), Vector2(180.0, 100.0), Vector2(140.0, 140.0)]:
		assert_bool(lane.is_clear_at(inside)).override_failure_message(
			"%s is inside the lot" % inside,
		).is_false()


func test_a_diagonal_leg_reads_what_is_off_the_solid_as_clear() -> void:
	var lane := _lane(Vector2.ZERO, Vector2(300.0, 300.0), [LOT])
	# Past its margin on every side, and clear of the box that holds it in the leg's own frame (the
	# lane reads a solid by that box: one slanted to the leg is read a little wide, never narrow).
	for outside: Vector2 in [
		Vector2(60.0, 180.0), Vector2(180.0, 60.0), Vector2(260.0, 100.0), Vector2(100.0, 260.0),
		Vector2(20.0, 20.0), Vector2(280.0, 280.0),
	]:
		assert_bool(lane.is_clear_at(outside)).override_failure_message(
			"%s is off the lot" % outside,
		).is_true()


func test_an_axis_aligned_leg_reads_a_solid_as_before() -> void:
	var lane := _lane(Vector2.ZERO, Vector2(300.0, 0.0), [Rect2(90.0, -20.0, 100.0, 40.0)])
	assert_bool(lane.is_clear_at(Vector2(140.0, 0.0))).is_false()
	assert_bool(lane.is_clear_at(Vector2(140.0, 60.0))).is_true()
	assert_bool(lane.is_clear_at(Vector2(40.0, 0.0))).is_true()


## A stopped vehicle over an edge's end, across the whole of the bounds, and a walker just short of
## that end or past it: there is nowhere further along the edge to go.
func test_a_vehicle_over_the_end_leaves_one_beside_it_no_further_to_go() -> void:
	for x: float in [118.0, 125.0, 130.0]:
		var lane := Lane.new()
		lane.lay(Vector2(-130.0, 0.0), Vector2(130.0, 0.0), Vector2(-38.0, 38.0), -17.0, [])
		lane.block([PackedVector2Array([
			Vector2(8, -122), Vector2(252, -122), Vector2(252, 122), Vector2(8, 122),
		])])
		var here := Vector2(x, 17.0)
		var path := lane.way(here)
		assert_bool(lane.sealed).is_false()
		for point: Vector2 in path:
			assert_float(point.distance_to(here)).override_failure_message(
				"from x %.0f it walks on into the vehicle, to %s" % [x, point],
			).is_less(1.0)


## A leg sampled is a rect's by the same answer as looking at every one of its points.
func test_a_leg_is_in_a_rect_when_one_of_its_points_is() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 343
	var hits := 0
	for trial in 4000:
		# Whole steps of 8 px, every other trial, so that points land on the rect's edges.
		var snap := 8.0 if trial % 2 == 0 else 0.001
		var at := func() -> float: return snappedf(rng.randf_range(-200, 200), snap)
		var a := Vector2(at.call(), at.call())
		var b := Vector2(at.call(), a.y if trial % 5 == 0 else at.call())
		var rect := Rect2(at.call(), at.call(), absf(at.call()), absf(at.call()))
		var steps := maxi(ceili(a.distance_to(b) / 8.0), 1)
		var plain := false
		for k in steps + 1:
			plain = plain or rect.has_point(a.lerp(b, float(k) / steps))
		hits += int(plain)
		assert_bool(Lane.sampled_in(a, b, rect, 8.0)).override_failure_message(
			"%s to %s, %s" % [a, b, rect],
		).is_equal(plain)
	# Both answers are had often.
	assert_int(hits).is_between(400, 3600)
