extends UnitSuite
## Native unit suite (pure logic): how a running leaf (`behavior/running_leaf.gd`) gets its
## primitive's module, over a stand-in behaviour and no world: by the primitive's name, with `hold`
## for a name that has none; one per leaf until its primitive is written. A module stepped alone
## reaches only what the stand-in gives it.

const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
const PRIMITIVES: Array[StringName] = [
	&"move",
	&"engage",
	&"melee",
	&"interact",
	&"hold",
	&"reload",
	&"entry",
	&"throw",
	&"defend",
	&"ambush",
	&"follow",
]


func _behavior() -> FakeBehavior:
	return auto_free(FakeBehavior.new())


## The module script's file name, less its extension.
func _file_of(module: RefCounted) -> String:
	return (module.get_script() as Script).resource_path.get_file().get_basename()


func test_each_primitive_loads_the_module_of_its_name() -> void:
	var behavior := _behavior()
	for primitive in PRIMITIVES:
		assert_str(_file_of(RunningLeaf.named(primitive, behavior))).is_equal(String(primitive))


func test_a_name_with_no_module_gets_holds() -> void:
	assert_str(_file_of(RunningLeaf.named(&"juggle", _behavior()))).is_equal("hold")


func test_a_leaf_keeps_its_module_until_its_primitive_is_written() -> void:
	var behavior := _behavior()
	var task := RunningLeaf.new()
	task.primitive = &"follow"
	var first: RefCounted = task.module(behavior)
	assert_object(task.module(behavior)).is_same(first)
	task.primitive = &"follow"  # The next leaf of the same primitive.
	assert_object(task.module(behavior)).is_not_same(first)
	task.drop_to_hold()
	assert_str(task.primitive).is_equal("hold")
	assert_str(_file_of(task.module(behavior))).is_equal("hold")


func test_a_follower_whose_squad_is_freed_drops_to_hold() -> void:
	var behavior := _behavior()
	var character: FakeCharacter = auto_free(FakeCharacter.new())
	character.movement.move_input = Vector2.RIGHT
	behavior.host.character = character
	var squad := Node.new()
	behavior.orders.squad = squad
	squad.free()
	behavior.task.primitive = &"follow"
	behavior.task.module(behavior).step(0.1)
	assert_str(behavior.task.primitive).is_equal("hold")
	assert_bool(behavior.task.resolved).is_true()
	assert_vector(character.movement.move_input).is_equal(Vector2.ZERO)


## The behaviour's side of a module: what its `_init` reads, and what a stepped follower reaches.
class FakeBehavior:
	extends Node
	var host := BehaviorHost.new()
	var task := RunningLeaf.new()
	var orders := FakeOrders.new()


class FakeOrders:
	extends RefCounted
	var squad: Node


class FakeCharacter:
	extends Node
	var movement := FakeMovement.new()


class FakeMovement:
	extends RefCounted
	var move_input := Vector2.ZERO
