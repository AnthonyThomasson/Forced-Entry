extends UnitSuite
## Native unit suite (pure logic): how a running leaf (`behavior/running_leaf.gd`) gets its
## primitive's module, over a stand-in behaviour and no world: by the primitive's name, with `hold`
## for a name that has none; one per leaf until its primitive is written. A module stepped alone
## reaches only what the stand-in gives it.

const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
const DecisionTree := preload("res://scenes/ai/decision/decision_tree.gd")
## Where the modules are, a file per primitive of its name.
const MODULES := "res://scenes/ai/behavior/primitives/"
## A primitive written as a name in a script: a leaf's or an option's `"primitive"`, or a running
## leaf's, set.
const WRITTEN := "(?:\"primitive\"\\s*:|\\bprimitive\\s*=)\\s*&\"(\\w+)\""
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


## The primitives the scripts under `dir` write by name.
func _written_under(dir: String, pattern: RegEx) -> Array:
	var names: Array = []
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			var source := FileAccess.get_file_as_string(dir.path_join(file))
			names.append_array(pattern.search_all(source).map(
				func(found: RegExMatch) -> String: return found.get_string(1)))
	for sub in DirAccess.get_directories_at(dir):
		names.append_array(_written_under(dir.path_join(sub), pattern))
	return names


## The loader gives `hold` for a name with no module, so a misspelt or missing one would only stand
## there: every name the decision tree, the order options and the rest of the AI write has its file.
func test_every_primitive_the_ai_writes_has_a_module_of_its_name() -> void:
	var named: Array = DecisionTree.NODES.values().filter(
		func(node: Dictionary) -> bool: return node.has("primitive"),
	).map(func(node: Dictionary) -> String: return String(node["primitive"]))
	var written := _written_under("res://scenes/ai", RegEx.create_from_string(WRITTEN))
	# The premise: the scan reaches the order options, which alone write these two.
	assert_array(written).contains(["defend", "ambush"])
	var missing := (named + written).filter(
		func(leaf: String) -> bool: return not ResourceLoader.exists(MODULES + leaf + ".gd"),
	)
	assert_array(missing).is_empty()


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
