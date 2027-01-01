extends UnitSuite
## Native unit suite (pure logic): the walking time an entry's approach allows itself (E2,
## `Entry.approach.walk_time`), with a stand-in for the walk that measures straight lines and keeps
## what it was asked. An approach often lays the same point twice (the crossing's depth is the
## slot's own): a walk from a point to itself is 0 px, so it is not asked for. The times are worked
## out by hand from the points.

const EntryApproach := preload("res://scenes/ai/behavior/entry/entry_approach.gd")
const EntryState := preload("res://scenes/ai/behavior/entry/entry_state.gd")
const EntryWorld := preload("res://scenes/ai/behavior/entry/entry_world.gd")


func test_a_point_laid_twice_is_walked_to_once() -> void:
	var approach := _approach(Vector2(300, 400))
	approach.waypoints = [Vector2(300, 0), Vector2(300, 0)]
	# 300 px to the waypoint, then 400 into the slot, at 50 px/s.
	assert_float(approach.walk_time()).is_equal_approx(14.0, 0.0001)
	assert_array(approach.world.perception.views.asked).is_equal([
		[Vector2.ZERO, Vector2(300, 0)], [Vector2(300, 0), Vector2(300, 400)],
	])


func test_points_that_differ_are_each_walked_to() -> void:
	var approach := _approach(Vector2(300, 400))
	approach.waypoints = [Vector2(0, 100), Vector2(300, 100)]
	# 100 + 300 + 300 px at 50 px/s.
	assert_float(approach.walk_time()).is_equal_approx(14.0, 0.0001)
	assert_int(approach.world.perception.views.asked.size()).is_equal(3)


func test_points_a_px_apart_are_each_walked_to() -> void:
	var approach := _approach(Vector2(300, 400))
	approach.waypoints = [Vector2(300, 0), Vector2(300, 1)]
	# 300 + 1 + 399 px at 50 px/s.
	assert_float(approach.walk_time()).is_equal_approx(14.0, 0.0001)
	assert_array(approach.world.perception.views.asked).is_equal([
		[Vector2.ZERO, Vector2(300, 0)], [Vector2(300, 0), Vector2(300, 1)],
		[Vector2(300, 1), Vector2(300, 400)],
	])


## An approach from (0, 0) into the slot at `slot`.
func _approach(slot: Vector2) -> EntryApproach:
	var state := EntryState.new()
	state.member.point = slot
	var world := EntryWorld.new()
	world.perception = auto_free(Sense.new())
	world.character = auto_free(Body.new())
	return EntryApproach.new(state, world)


## The walk, straight: `[from, to]` of every ask.
class Walk:
	extends RefCounted
	var asked: Array = []

	func walk_route(to: Vector2, _entering: String, from: Vector2) -> Dictionary:
		asked.append([from, to])
		return { "len": from.distance_to(to) }


class Sense:
	extends Node
	var views := Walk.new()


class Legs:
	extends RefCounted

	func walk_speed() -> float:
		return 50.0


class Body:
	extends Node
	var movement := Legs.new()
	var global_position := Vector2.ZERO
