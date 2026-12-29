extends UnitSuite
## Native unit suite (source text): which files the doorway code loads. The stack code depends on
## the doorway geometry and views, never the other way, so no file of `perception/stack/` is loaded
## by a doorway file, directly or through another file; and the walking constants' leaf
## (`walk_model.gd`) loads neither side. A file loads what it preloads, loads or extends by path or
## `uid://`, and the script of every `class_name` it names; comments and strings name nothing.
## The house's `Doorways` load no NPC's walk (`agent_door_views.gd`, which reads them). Neither the
## doorway files nor the code that reads them (the stack, the house's rooms, the walking leaf, the
## perception's views, the snapshot, the team) keeps a static store: what is laid of a house dies
## with its `Doorways`.

const PERCEPTION := "res://scenes/ai/perception/"
const STACK_DIR := PERCEPTION + "stack/"
const PARTS_DIR := PERCEPTION + "entry/"
const DOORWAYS := PERCEPTION + "doorways.gd"
const CONFIG := PERCEPTION + "doorway_config.gd"
const VIEWS := PERCEPTION + "agent_door_views.gd"
## What the geometry is: the typed way in and the ground its stack stands on.
const TYPES := [PERCEPTION + "doorway_geometry.gd", PERCEPTION + "stack_ground.gd"]
const WALK_MODEL := PERCEPTION + "walk_model.gd"
## What reads the doorways, beside the doorway code and the stack: scanned for static stores.
const READERS := [
	PERCEPTION + "house_rooms.gd", WALK_MODEL, PERCEPTION + "perception_views.gd",
]
const READER_DIRS := [PERCEPTION + "snapshot/", "res://scenes/ai/team/"]
## A string (group 1) or a comment (group 2) of GDScript.
const TEXT := "(\"(?:[^\"\\\\\\n]|\\\\.)*\"|'(?:[^'\\\\\\n]|\\\\.)*')|(#[^\\n]*)"
## A load by path or `uid://`: what it names in group 1.
const LOAD := "(?:\\bpreload\\(|\\bload\\(|\\bextends\\s)\\s*[\"']([^\"']+)[\"']"
## A name that may be a global class's.
const NAME := "\\b[A-Z]\\w*"
## A `static var` declaration (its name in group 1)...
const STATIC_VAR := "(?m)^\\s*static var (\\w+).*$"
## ... and one that holds a number or a switch, never a store.
const SCALAR := "static var \\w+\\s*(:\\s*(int|float|bool))?\\s*:?=\\s*(-?[\\d.]+|true|false)\\s*$"
## The older statics the scan lets stand, "file: name" -> why it keeps nothing laid of a house.
const ALLOWED := {
	"snapshot_counts.gd: built": "how often each lazy build has run, a count a perf probe reads",
}


## The doorway code: the doorways, their tunables, the geometry's types, their parts and the views.
func _doorway_files() -> Array:
	return [DOORWAYS, CONFIG, VIEWS] + TYPES + _scripts_in(PARTS_DIR)


## The files of the stack code.
func _stack_files() -> Array:
	return _scripts_in(STACK_DIR)


## The scripts of folder `dir`.
func _scripts_in(dir: String) -> Array:
	return Array(DirAccess.get_files_at(dir)).filter(
		func(file: String) -> bool: return file.ends_with(".gd")
	).map(func(file: String) -> String: return dir + file)


## Every file `roots` load, directly or through another, the roots among them: path -> the chain of
## paths from a root to it.
func _loaded_by(roots: Array) -> Dictionary:
	var classes := {}
	for c: Dictionary in ProjectSettings.get_global_class_list():
		classes[String(c["class"])] = String(c["path"])
	var chains := {}
	var queue: Array = []
	for root: String in roots:
		chains[root] = [root]
		queue.append(root)
	while not queue.is_empty():
		var path: String = queue.pop_front()
		for next: String in _loads_of(path, classes):
			if not chains.has(next):
				chains[next] = chains[path] + [next]
				queue.append(next)
	return chains


## The files the file at `path` loads itself: a script's by its source (`classes`: global class
## name -> script path), any other resource's by the engine's list.
func _loads_of(path: String, classes: Dictionary) -> Array:
	if not path.ends_with(".gd"):
		return Array(ResourceLoader.get_dependencies(path)).map(
			func(d: String) -> String: return d.get_slice("::", d.get_slice_count("::") - 1)
		)
	var source := FileAccess.get_file_as_string(path)
	assert_str(source).override_failure_message("%s can be read" % path).is_not_empty()
	var code := _without(source, false)
	var out: Array = []
	for hit in RegEx.create_from_string(LOAD).search_all(code):
		var named := hit.get_string(1)
		if named.begins_with("uid://"):
			named = _path_of(named)
		elif not named.contains("://"):
			named = path.get_base_dir().path_join(named)
		if named != "":
			out.append(named)
	for hit in RegEx.create_from_string(NAME).search_all(_without(code, true)):
		if classes.has(hit.get_string()):
			out.append(classes[hit.get_string()])
	return out


## The path of the file `uid` ("uid://...") names; "", failing the test, when it names none.
func _path_of(uid: String) -> String:
	var id := ResourceUID.text_to_id(uid)
	if not ResourceUID.has_id(id):
		fail("%s names no file" % uid)
		return ""
	return ResourceUID.get_id_path(id)


## `source` without its comments, and without its strings too when `strings`.
func _without(source: String, strings: bool) -> String:
	var kept := ""
	var from := 0
	for hit in RegEx.create_from_string(TEXT).search_all(source):
		if hit.get_string(2) == "" and not strings:
			continue
		kept += source.substr(from, hit.get_start() - from)
		from = hit.get_end()
	return kept + source.substr(from)


## The chains of `chains` that end in one of `files`, each as "a.gd -> b.gd".
func _reaching(chains: Dictionary, files: Array) -> Array:
	var out: Array = []
	for file: String in files:
		if chains.has(file):
			out.append(" -> ".join(
				(chains[file] as Array).map(func(p: String) -> String: return p.get_file())
			))
	return out


func test_premise_the_walk_follows_preloads_and_class_names() -> void:
	# The stack code loads the doorway geometry, and the sight ray only by its class name.
	var chains := _loaded_by([STACK_DIR + "door_stack.gd"])
	assert_array(chains.keys()).contains([DOORWAYS, PARTS_DIR + "entry_landings.gd"])
	assert_array(chains.keys()).contains(["res://scenes/general/sight_ray.gd"])
	assert_array(_stack_files()).contains([STACK_DIR + "door_stack.gd"])


func test_the_doorway_code_loads_no_stack_file() -> void:
	var found := _reaching(_loaded_by(_doorway_files()), _stack_files())
	assert_array(found).override_failure_message(
		"the doorway code loads stack code: %s" % "; ".join(found)
	).is_empty()


func test_the_walk_model_loads_neither_side() -> void:
	var there := FileAccess.file_exists(WALK_MODEL)
	assert_bool(there).override_failure_message("the walk model is at %s" % WALK_MODEL).is_true()
	if not there:
		return
	var found := _reaching(_loaded_by([WALK_MODEL]), _doorway_files() + _stack_files())
	assert_array(found).override_failure_message(
		"the walk model loads %s" % "; ".join(found)
	).is_empty()


func test_the_doorways_load_no_npc_walk() -> void:
	var files := _doorway_files().filter(func(file: String) -> bool: return file != VIEWS)
	var found := _reaching(_loaded_by(files), [VIEWS])
	assert_array(found).override_failure_message(
		"the house's doorway code loads an NPC's walk: %s" % "; ".join(found)
	).is_empty()


## The files that may keep no static store: the doorway code and what reads it, the stack among it.
func _storeless_files() -> Array:
	var files: Array = _doorway_files() + _stack_files() + READERS
	for dir: String in READER_DIRS:
		files += _scripts_in(dir)
	return files


## Every `static var` of those files that holds more than a number or a switch, as "file: name".
func _static_stores() -> Array:
	var out: Array = []
	for file: String in _storeless_files():
		var source := FileAccess.get_file_as_string(file)
		assert_str(source).override_failure_message("%s can be read" % file).is_not_empty()
		for hit in RegEx.create_from_string(STATIC_VAR).search_all(_without(source, false)):
			if RegEx.create_from_string(SCALAR).search(hit.get_string().strip_edges()) == null:
				out.append("%s: %s" % [file.get_file(), hit.get_string(1)])
	return out


func test_premise_the_scan_reads_the_tunables_statics() -> void:
	var code := _without(FileAccess.get_file_as_string(CONFIG), false)
	assert_int(RegEx.create_from_string(STATIC_VAR).search_all(code).size()).is_greater(0)


func test_premise_the_scan_reaches_the_readers() -> void:
	# Every allowed static is still there, and found: none is a stale entry.
	assert_array(_static_stores()).contains(ALLOWED.keys())
	assert_array(_storeless_files()).contains(
		[STACK_DIR + "door_stack.gd", "res://scenes/ai/team/squads.gd"] + READERS
	)


func test_no_doorway_code_or_reader_keeps_a_static_store() -> void:
	var found := _static_stores().filter(func(store: String) -> bool: return not ALLOWED.has(store))
	assert_array(found).override_failure_message(
		"static stores in the doorway code or its readers: %s" % ", ".join(found)
	).is_empty()
