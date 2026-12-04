extends UnitSuite
## Native unit suite (pure logic): how a running leaf (`behavior/running_leaf.gd`) gets its
## primitive's module, over a stand-in behaviour and no world: by the primitive's name, with `hold`
## for a name that has none; one per leaf until its primitive is written.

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


## The behaviour's side of a module: what its `_init` reads.
class FakeBehavior:
	extends Node
	var host := BehaviorHost.new()
