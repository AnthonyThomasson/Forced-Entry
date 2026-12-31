extends UnitSuite
## Native unit suite (pure logic) for a walker's lanes among stopped vehicles (`civilian_lanes.gd`,
## docs/civilians.md CV19): a lane weighs only the vehicles near its edge, and lays the same way as
## one that weighs them all. `LONG` runs along the sidewalk, its block to the north.

const Lane := preload("res://scenes/ai/civilian/civilian_lane.gd")
const Lanes := preload("res://scenes/ai/civilian/civilian_lanes.gd")
const LONG := [Vector2(0.0, 0.0), Vector2(600.0, 0.0)]
## A car's length and width (px).
const CAR := Vector2(96.0, 44.0)
## Cars this far off stand by no edge of these.
const FAR := 3000.0


## Lanes over one sidewalk edge from `a` to `b`, with a third node making its block's side.
func _lanes(a: Vector2, b: Vector2, cars: Array) -> RefCounted:
	var ground := CivilianGround.new()
	var block := a + a.direction_to(b).orthogonal() * 200.0
	ground.nodes = PackedVector2Array([a, b, block])
	ground.neighbours.assign([
		PackedInt32Array([1, 2]), PackedInt32Array([0]), PackedInt32Array([0]),
	])
	ground.blocks = PackedInt32Array([0, 0, 0])
	var lanes := Lanes.new()
	lanes.ground = ground
	lanes.take(cars)
	return lanes


## The outline of a car with its middle at `at`, turned by `turn`.
func _car(at: Vector2, turn := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for corner: Vector2 in [
		Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5),
	]:
		out.append(at + (corner * CAR).rotated(turn))
	return out


func test_a_lane_weighs_only_the_cars_near_its_edge() -> void:
	var cars: Array = [_car(Vector2(300.0, 0.0))]
	for k in 19:
		cars.append(_car(Vector2(FAR + 200.0 * k, FAR)))
	var lanes := _lanes(LONG[0], LONG[1], cars)
	var path: PackedVector2Array = lanes.way(Lane.new(), 0, 1, LONG[0])
	assert_int(lanes.weighed).override_failure_message(
		"cars weighed laying one lane past 1 near car of 20: %d" % lanes.weighed,
	).is_equal(1)
	# And the one that is near it goes round: off the line by more than half its width.
	var aside := 0.0
	for point in path:
		aside = maxf(aside, absf(point.y))
	assert_float(aside).is_greater(CAR.y * 0.5)


## Every car a lane that weighs them all would be bent by is weighed: along the streets and on a
## slant, with cars all round the edge, its ends and its sides.
func test_the_way_is_the_one_laid_weighing_every_car() -> void:
	var bent := 0
	var differ: Array[String] = []
	for b: Vector2 in [Vector2(600.0, 0.0), Vector2(0.0, 600.0), Vector2(420.0, 420.0)]:
		var none := _lanes(Vector2.ZERO, b, [])
		var bare: PackedVector2Array = none.way(Lane.new(), 0, 1, Vector2.ZERO)
		for spot: Vector2 in _spots(b):
			var cars: Array = [_car(spot, spot.x * 0.01 + spot.y * 0.013)]
			var want := _weighing_all(b, cars)
			# A sealed one goes on to lay a wider way (`vehicle_out`): another test's business.
			if want.is_empty():
				continue
			var got: PackedVector2Array = _lanes(Vector2.ZERO, b, cars).way(
					Lane.new(), 0, 1, Vector2.ZERO)
			bent += 1 if want != bare else 0
			if got != want:
				differ.append("edge to %s, car at %s: %s, not %s" % [b, spot, got, want])
	assert_int(bent).override_failure_message(
		"premise: many cars bend the way (%d)" % bent,
	).is_greater(50)
	assert_array(differ).is_empty()


## Spots all round the edge from the origin to `b`: behind it, past it and to both sides.
func _spots(b: Vector2) -> Array[Vector2]:
	var along := Vector2.ZERO.direction_to(b)
	var out: Array[Vector2] = []
	for x in range(-6, 17):
		for y in range(-6, 7):
			out.append(along * (x * 50.0) + along.orthogonal() * (y * 30.0))
	return out


## The way of the sidewalk edge to `b` laid with every one of `cars` weighed; empty when sealed.
func _weighing_all(b: Vector2, cars: Array) -> PackedVector2Array:
	var lane := Lane.new()
	var bounds := Vector2(-CivilianTuning.stray, CivilianTuning.stray)
	lane.lay(Vector2.ZERO, b, bounds, -CivilianTuning.apart * 0.5, [])
	lane.block(cars)
	var out := lane.way(Vector2.ZERO)
	return PackedVector2Array() if lane.sealed else out
