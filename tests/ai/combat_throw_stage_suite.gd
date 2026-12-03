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


## A throw hand with a body that stands facing the spot, holding `count` of the grenade.
func _hand(count: int) -> Array:
	var body := Body.new()
	body.inventory.count = count
	var throw := Throw.new()
	throw.bind(body)
	return [throw, body]


func test_a_thrown_grenade_goes_aim_windup_away() -> void:
	var pair := _hand(1)
	var throw: Throw = pair[0]
	var body: Body = pair[1]
	throw.begin(7, Vector2(10, 0), 40.0)
	assert_that(throw.step(0.1)).is_equal(&"")
	assert_int(throw.stage).is_equal(Throw.Stage.WINDUP)
	body.inventory.count = 0  # the grenade has left the hand
	assert_bool(throw.released()).is_true()
	assert_int(throw.stage).is_equal(Throw.Stage.AWAY)
	assert_bool(throw.released()).is_false()
	body.free()


func test_an_empty_hand_fails_to_away() -> void:
	var pair := _hand(0)
	var throw: Throw = pair[0]
	throw.begin(7, Vector2(10, 0), 40.0)
	assert_that(throw.step(0.1)).is_equal(&"failed")
	assert_int(throw.stage).is_equal(Throw.Stage.AWAY)
	pair[1].free()


func test_a_cut_short_windup_fails_to_away() -> void:
	var pair := _hand(1)
	var throw: Throw = pair[0]
	throw.begin(7, Vector2(10, 0), 40.0)
	throw.step(0.1)
	assert_that(throw.step(Throw.RELEASE_CAP + 0.1)).is_equal(&"failed")
	assert_int(throw.stage).is_equal(Throw.Stage.AWAY)
	pair[1].free()


## The slice of an inventory the throw reads: `count` grenades in slot 7, held.
class Inventory:
	extends RefCounted
	var count := 1

	func item_count(_slot := -1) -> int:
		return count

	func select_slot(_slot: int) -> void:
		pass

	func current_slot() -> int:
		return 7

	func gun_slot() -> int:
		return 1


## The slice of a weapon the throw reads: a click always starts the wind-up.
class Weapon:
	extends RefCounted

	func shoot() -> bool:
		return true


## The slice of movement the throw writes.
class Movement:
	extends RefCounted
	var move_input := Vector2.ZERO
	var aim_point := Vector2.ZERO


## A body at the origin facing +x, which is where the spot is.
class Body:
	extends Node2D
	var facing := Vector2.RIGHT
	var inventory := Inventory.new()
	var weapon := Weapon.new()
	var movement := Movement.new()
