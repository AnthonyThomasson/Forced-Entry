extends RefCounted
## AI BEHAVIOUR sub-domain — the running leaf, a data leaf the behaviour builds once and holds as
## `task` (an entry detour swaps in a copy of it and back, `entry_run.gd`): the primitive it runs
## and that leaf's params, path and labels, when it was adopted, where it goes and whether it has
## got there, its commitment and tactic clocks, and whether it is resolved (the controller's cue to
## re-decide, `take_resolved`). It holds the primitive's module (`module`), built by the primitive's
## name. `Behavior` and its stages read and write it; it decides nothing itself.

## The base of the primitive modules.
const Primitive := preload("res://scenes/ai/behavior/primitives/primitive.gd")
## Where the primitive modules live, one script per primitive, by its name.
const FOLDER := "res://scenes/ai/behavior/primitives"
## A primitive's module in `FOLDER`, by its name.
const MODULES := FOLDER + "/%s.gd"

## Whether this process has loaded the modules (`warm`).
static var _warmed := false

## The running primitive's name. Writing it drops the module: the next question builds a new one.
var primitive: StringName = &"hold":
	set(value):
		primitive = value
		_module = null
## Its params (from the leaf).
var params := {}
## The decision path ids (e.g. ["combat", "t_12", "flank", "side_left"]).
var path: Array = []
## The decision path as labels (e.g. ["COMBAT", "Intruder", "FLANK", "their left side (kitchen)"]).
var labels: Array = []
## When the running leaf was adopted (game msec, `GameClock.msec()`).
var leaf_ms := 0
## The leaf's destination, snapped onto the navmesh.
var point := Vector2.ZERO
## Whether the destination has been reached.
var arrived := false
## Seconds left on the current move/approach commitment (safety cap).
var commit_timer := 0.0
## Seconds left before a fight re-asks which tactic to use.
var tactic_timer := 0.0
## A task just finished (arrived / interaction ended / target lost) → re-decide.
var resolved := false
## Why the task is resolved, read before `take_resolved()`: "way blocked" when a body seals the only
## way of its walk and stays, "after the bang" when the bang's thrower has thrown with a decision
## held off ("" = it finished).
var resolve_reason := ""
## The primitive's module (`module`), null until it is first asked for.
var _module: Primitive


## A move that completes on ENTERING this room ("" = on reaching `point`); ignored while looking
## around.
func arrive_room() -> String:
	return str(params.get("arrive_room", ""))


## Whether a committed task just finished (arrived / interaction ended / target lost while
## deciding), or its walk is blocked (`resolve_reason`). Clears the flag and its reason; the
## controller forces a re-decision when it returns true.
func take_resolved() -> bool:
	var r := resolved
	resolved = false
	resolve_reason = ""
	return r


## Load every module script, found by listing `FOLDER`, with no registry, so none compiles
## mid-game at its first adoption. The engine keeps a loaded script, so once a process is enough.
static func warm() -> void:
	if _warmed:
		return
	_warmed = true
	for file in scripts_in(DirAccess.get_files_at(FOLDER)):
		load(FOLDER.path_join(file))


## The `.gd` scripts a folder's listing `files` names: an exported build lists a script as its
## `.gd.remap` beside its compiled `.gdc`.
static func scripts_in(files: PackedStringArray) -> PackedStringArray:
	var scripts := PackedStringArray()
	for file in files:
		var script := file.trim_suffix(".remap")
		if script.ends_with(".gdc"):
			script = script.trim_suffix("c")
		if script.ends_with(".gd") and not scripts.has(script):
			scripts.append(script)
	return scripts


## A new module of the primitive named `primitive_name` for `behavior`: the script of that name in
## `MODULES`, by convention, with no registry; `hold`'s for a name that has none.
static func named(primitive_name: StringName, behavior: Node) -> Primitive:
	var script_path := MODULES % primitive_name
	if not ResourceLoader.exists(script_path):
		script_path = MODULES % &"hold"
	return (load(script_path) as GDScript).new(behavior)


## This leaf's primitive module, which the behaviour's shared rules ask: built for `behavior` at the
## first question after `primitive` is written, so each adopted leaf has one of its own, and a leaf
## an entry detour pauses keeps its own (`entry_run.gd`).
func module(behavior: Node) -> Primitive:
	if _module == null:
		_module = named(primitive, behavior)
	return _module


## Give the primitive up for a hold, in place: the leaf's params, path and labels stay.
func drop_to_hold() -> void:
	primitive = &"hold"
