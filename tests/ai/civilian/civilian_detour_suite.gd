extends UnitSuite
## Native unit suite (pure logic) for the way back (`civilian_detour.gd`, docs/civilians.md CV3), on
## ground built by hand: where it ends and the way there.

const Detour := preload("res://scenes/ai/civilian/civilian_detour.gd")
const Lane := preload("res://scenes/ai/civilian/civilian_lane.gd")
## A piece a match of seed 7 stood by a walkway, and where a civilian took the way back. The third
## step of 8 px up the edge is 0.01 px past what is kept off the piece: `Rect2.has_point` calls it
## clear, `Geometry2D.is_point_in_polygon`, which the legs are tested with, does not.
const PIECE := Rect2(-2931.867, -1497.551, 46.0, 52.0)
const BESIDE_IT := Vector2(-2811.5, -1482.561)


## A way back from `from` over `solids`, with nothing it may not cross.
func _back(from: Vector2, solids: Array[Rect2]) -> RefCounted:
	var ground := CivilianGround.new()
	ground.solids = solids
	var allows := func(_a: Vector2, _b: Vector2) -> bool: return true
	var no_cars: Array[PackedVector2Array] = []
	return Detour.new(from, ground, false, no_cars, allows)


func test_a_way_ending_a_hair_past_a_piece_does_not_brush_it() -> void:
	var back := _back(BESIDE_IT, [PIECE])
	var on := Vector2(-2904.867, BESIDE_IT.y)
	var end: Vector2 = back.end_on(Vector2(-2904.867, -2034.9), Vector2(-2904.867, -1234.9), on)
	# Not that step (-1506.561) but the next.
	assert_vector(end).is_equal_approx(Vector2(-2904.867, -1514.561), Vector2.ONE * 0.001)
	var at := BESIDE_IT
	for point: Vector2 in back.way(end):
		for step in ceili(at.distance_to(point)) + 1:
			var here := at.move_toward(point, step)
			assert_bool(PIECE.grow(Lane.CLEAR - 0.5).has_point(here)).override_failure_message(
				"the way passes %s, within %s of the piece" % [here, Lane.CLEAR],
			).is_false()
		at = point


func test_with_no_way_to_be_had_no_point_of_the_edge_is_asked_about_twice() -> void:
	var asked: Array[Vector2] = []
	var allows := func(_a: Vector2, b: Vector2) -> bool:
		asked.append(b)
		return false
	var no_cars: Array[PackedVector2Array] = []
	var back := Detour.new(Vector2(30.0, 200.0), CivilianGround.new(), false, no_cars, allows)
	var end := back.end_on(Vector2.ZERO, Vector2(100.0, 0.0), Vector2(30.0, 0.0))
	assert_vector(end).is_equal(Vector2(30.0, 0.0))
	# On the edge: the point itself, 22, 14, 6 and the end 0 one way, 38 to 94 and 100 the other.
	var along: Array = asked.map(func(point: Vector2) -> int: return roundi(point.x))
	along.sort()
	assert_array(along).is_equal([0, 6, 14, 22, 30, 38, 46, 54, 62, 70, 78, 86, 94, 100])


## An edge across the arena, a point of it to start from, pieces and a car about it, and the band of
## it (`shut`, x from and to) the straight walk does not reach: drawn for `trial`.
func _scene(rng: RandomNumberGenerator, trial: int) -> Dictionary:
	var a := Vector2(rng.randf_range(-500, -100), rng.randf_range(-60, 60))
	var b := Vector2(rng.randf_range(100, 500), rng.randf_range(-60, 60))
	var solids: Array[Rect2] = []
	for i in 30:
		solids.append(Rect2(rng.randf_range(-600, 600), rng.randf_range(-90, 60),
			rng.randf_range(8, 90), rng.randf_range(8, 60)))
	var car := Rect2(rng.randf_range(-400, 400), rng.randf_range(-60, 20), 90, 48)
	var cars: Array[PackedVector2Array] = [Lane.corners(car)]
	# The walk reaches all of the edge, a band of it, or none of it.
	var low := rng.randf_range(-600, 500)
	var width: float = [0.0, 300.0, 2000.0][floori(trial / 3.0) % 3]
	var on := a.lerp(b, [0.0, 1.0, rng.randf()][trial % 3])
	return {
		"a": a, "b": b, "on": on, "solids": solids, "cars": cars,
		"shut": Vector2(low, low + width),
	}


## Where the way ends by the plain scan: every step each way from `on`, every test on each point,
## for the whole length of the edge.
func _plain_scan(scene: Dictionary, allows: Callable) -> Vector2:
	var a: Vector2 = scene["a"]
	var b: Vector2 = scene["b"]
	var on: Vector2 = scene["on"]
	var free := Vector2.INF
	for k in ceili(a.distance_to(b) / 8.0) + 1:
		for end: Vector2 in [a, b]:
			var at := on.move_toward(end, k * 8.0)
			if _on_a_car(at, scene["cars"]):
				continue
			if not _on_a_piece(at, scene["solids"]) and allows.call(Vector2.ZERO, at):
				return at
			if free == Vector2.INF:
				free = at
	return free


func _on_a_car(at: Vector2, cars: Array[PackedVector2Array]) -> bool:
	var keep := Lane.CLEAR + Lane.ROUND_SPARE + 2.0
	return cars.any(
		func(car: PackedVector2Array) -> bool:
			return Geometry2D.is_point_in_polygon(at, Lane.grown(car, keep)))


func _on_a_piece(at: Vector2, solids: Array[Rect2]) -> bool:
	return solids.any(
		func(rect: Rect2) -> bool:
			return Geometry2D.is_point_in_polygon(at, Lane.corners(rect.grow(Lane.CLEAR))))


func test_the_end_is_the_one_a_plain_scan_finds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 343
	for trial in 200:
		var scene := _scene(rng, trial)
		var shut: Vector2 = scene["shut"]
		var allows := func(_from: Vector2, to: Vector2) -> bool:
			return to.x < shut.x or to.x > shut.y
		var ground := CivilianGround.new()
		ground.solids = scene["solids"]
		var back := Detour.new(Vector2(0, 300), ground, false, scene["cars"], allows)
		assert_vector(back.end_on(scene["a"], scene["b"], scene["on"])).override_failure_message(
			"trial %d" % trial,
		).is_equal(_plain_scan(scene, allows))
