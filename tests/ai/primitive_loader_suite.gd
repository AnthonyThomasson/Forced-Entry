extends UnitSuite
## Native unit suite (pure logic): how a running leaf (`behavior/running_leaf.gd`) gets its
## primitive's module, over a stand-in behaviour and no world: by the primitive's name, with `hold`
## for a name that has none; one per leaf until its primitive is written. Setting up a behaviour
## loads every module beforehand.

const BehaviorHost := preload("res://scenes/ai/behavior/behavior_host.gd")
const RunningLeaf := preload("res://scenes/ai/behavior/running_leaf.gd")
const Behavior := preload("res://scenes/ai/behavior/behavior.gd")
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


## First in the suite: a script once loaded stays so, and the cases below load every module. Alone
## (`--id=ai/primitive_loader_suite::<this>`) it runs in a process that has loaded few of them.
func test_setting_up_a_behaviour_leaves_no_module_to_compile_mid_game() -> void:
	var behavior: Node = auto_free(Behavior.new())
	behavior.setup(auto_free(FakePerception.new()), null, auto_free(NpcTuning.defaults()))
	var scripts := Array(DirAccess.get_files_at(MODULES)).filter(
		func(file: String) -> bool: return file.ends_with(".gd"),
	)
	assert_array(scripts).contains(PRIMITIVES.map(
		func(primitive: StringName) -> String: return "%s.gd" % primitive))
	var unloaded := scripts.filter(
		func(file: String) -> bool: return not ResourceLoader.has_cached(MODULES + file),
	)
	assert_array(unloaded).is_empty()


## An exported build lists a script as its `.gd.remap` beside its compiled `.gdc`.
func test_an_exported_builds_listing_names_the_same_scripts() -> void:
	var listed := PackedStringArray(
		["move.gd.remap", "move.gdc", "hold.gd", "hold.gd.uid", "throw.gdc"])
	assert_array(RunningLeaf.scripts_in(listed)).contains_exactly(
		["move.gd", "hold.gd", "throw.gd"])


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


## The behaviour's side of a module: what its `_init` reads.
class FakeBehavior:
	extends Node
	var host := BehaviorHost.new()
	var task := RunningLeaf.new()


## What `Behavior.setup` reads of its perception.
class FakePerception:
	extends Node
	var views: RefCounted
	var house: RefCounted
