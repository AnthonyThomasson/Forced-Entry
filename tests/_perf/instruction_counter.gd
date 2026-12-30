extends RefCounted
## The one reader of the instruction counter (tools/frame_counter/, the Mac's native shim,
## docs/adr/0001): the instructions the main thread has retired. Load it with
## `const Instructions := preload("res://tests/_perf/instruction_counter.gd")`; `Perf.frame_stats`
## samples it. No other file under tests/ may name the shim or its variables (lint
## `frame_counter_isolation`).
##
## A new reader is in one of three states: `WORKING` (`read()` gives the count), `BROKEN` (on a Mac
## that should count and cannot: `reason` says why, and a guard fails naming it) or `NO_COUNTS`
## (nothing is counted here: `reason` says why).

enum State {
	WORKING,
	BROKEN,
	NO_COUNTS,
}

## The extension tools/run_tests.sh built for this process, or why it could not.
const EXTENSION_VAR := "FE_FRAME_COUNTER"
const FAILED_VAR := "FE_FRAME_COUNTER_FAILED"
## The class the extension registers. Named at run time only: GDScript cannot type it.
const COUNTER_CLASS := &"FeFrameCounter"

var state := State.NO_COUNTS
## Why the reader is not `WORKING` ("" while it is).
var reason := ""
var _counter: Object


func _init() -> void:
	reason = why_none()
	if reason != "":
		return
	reason = _load()
	state = State.WORKING if reason == "" else State.BROKEN


## Why this run counts nothing ("" when it has a counter to load). Loads nothing.
static func why_none() -> String:
	if OS.get_name() != "macOS":
		return "only macOS counts instructions"
	if DisplayServer.get_name() != "headless":
		return "a windowed run never loads the counter"
	if OS.get_environment(EXTENSION_VAR) == "" and OS.get_environment(FAILED_VAR) == "":
		return "this run was handed no counter: tools/run_tests.sh hands one to its perf runs"
	return ""


## The calling thread's retired instructions so far, -1 once broken. Only while `WORKING`.
func read() -> int:
	return _counter.call(&"instructions")


## Turn `BROKEN` if the counter has failed since it was opened (its first failure stays for the
## whole process). Returns whether it is broken.
func broken() -> bool:
	if state == State.WORKING:
		reason = _counter.call(&"error")
		if reason != "":
			state = State.BROKEN
	return state == State.BROKEN


## Load the extension and its class; returns why the counter is broken, "" if it is not. A library
## the engine cannot open also logs the engine's own errors, which fail the test.
func _load() -> String:
	var failed := OS.get_environment(FAILED_VAR)
	if failed != "":
		return "it could not be built: " + failed
	var path := OS.get_environment(EXTENSION_VAR)
	if not FileAccess.file_exists(path):
		return "it cannot be loaded: %s is missing" % path
	var status := GDExtensionManager.load_extension(path)
	if not ClassDB.class_exists(COUNTER_CLASS):
		return "it cannot be loaded: %s (load status %d)" % [path, status]
	_counter = ClassDB.instantiate(COUNTER_CLASS)
	return _counter.call(&"error")
