extends UnitSuite
## Native unit suite (pure logic): the combat throw part's `stage` is a typed `Stage` enum, the
## public seam callers compare (`begin` / `end`), not a string.

const Throw := preload("res://scenes/ai/behavior/combat_throw.gd")


func test_a_fresh_throw_is_idle() -> void:
	assert_int(Throw.new().stage).is_equal(Throw.Stage.IDLE)


func test_begin_without_a_spot_aims() -> void:
	var throw := Throw.new()
	throw.begin(7, Vector2(10, 0), 40.0)
	assert_int(throw.stage).is_equal(Throw.Stage.AIM)


func test_begin_with_a_spot_walks_first() -> void:
	var throw := Throw.new()
	throw.begin(7, Vector2(10, 0), 40.0, Vector2(0, 5))
	assert_int(throw.stage).is_equal(Throw.Stage.WALK)


func test_end_returns_to_idle() -> void:
	var throw := Throw.new()
	throw.begin(7, Vector2(10, 0), 40.0)
	throw.end()
	assert_int(throw.stage).is_equal(Throw.Stage.IDLE)
