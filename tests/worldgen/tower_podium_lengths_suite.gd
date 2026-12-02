extends UnitSuite
## Native unit suite (pure logic) for `TowerDressing.plan_segment_lengths`: the lengths of the
## podium segments a tower plan stands with are the same wherever the tower stands. A segment's art
## is cached by its size and the district's pre-warm asks for the plan's own lengths, so a length
## that moved by a hair with the tower's place would be art the warm lacks (#295,
## `objects/furniture_prewarm`). The tower is moved far from the origin (and by a half px, as a
## district's shift can) and its lengths compared with those in the plan's own frame.

## Where a tower may stand (px): far from the origin in every quarter, on and off the whole px and
## the half, with a tower across a power of two (where the float's step doubles).
const OFFSETS: Array[Vector2] = [
	Vector2(6000, 6000),
	Vector2(7123.5, -4321.5),
	Vector2(-9001.5, 12_345.5),
	Vector2(30_000.5, 29_999.5),
	Vector2(7123.3719, 30_000.123),
	Vector2(-6543.2107, 9876.5432),
	Vector2(0.3719, 21_000.0079),
	Vector2(7900.3719, 16_100.123),
	Vector2(4000.3333, 8100.2468),
	Vector2(7900.0004883, 16_100.0009766),
	Vector2(16_200.0009766, 8000.0004883),
]


## `rooms` and `openings` moved by `by`.
func _moved(rooms: Array, openings: Array, by: Vector2) -> Array:
	var shifted_rooms: Array = rooms.map(
		func(room: Dictionary) -> Dictionary:
			var one := room.duplicate()
			one["rect"] = Rect2((room["rect"] as Rect2).position + by, (room["rect"] as Rect2).size)
			return one
	)
	var shifted_openings: Array = openings.map(
		func(door: Dictionary) -> Dictionary:
			var one := door.duplicate()
			one["pos"] = (door["pos"] as Vector2) + by
			return one
	)
	return [shifted_rooms, shifted_openings]


func test_a_plans_segment_lengths_do_not_depend_on_where_it_stands() -> void:
	var checked := 0
	for key: String in TowerDefinitions.get_all():
		var plan := TowerDefinitions.get_plan(key)
		var home := TowerDressing.plan_segment_lengths(plan["rooms"], plan["openings"])
		assert_bool(home.size() > 1).override_failure_message(
			"premise: the plan %s has several lengths" % key
		).is_true()
		for by in OFFSETS:
			var there := _moved(plan["rooms"], plan["openings"], by)
			var lengths := TowerDressing.plan_segment_lengths(there[0], there[1])
			var same := lengths.size() == home.size()
			for length in lengths:
				same = same and home.has(length)
			assert_bool(same).override_failure_message(
				"plan %s at %s has other segment lengths: %s, not %s" % [key, by, lengths, home]
			).is_true()
			checked += 1
	assert_int(checked).is_greater(10)
