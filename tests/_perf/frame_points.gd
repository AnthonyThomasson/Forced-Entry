extends RefCounted
## The points `Perf.frame_stats` samples, where each measured frame begins and ends: in wall-clock
## usec and, while the instruction counter works, in the main thread's instructions, so the two
## always span the same stretch. A frame followed by a main-loop iteration that steps no physics
## (a run paced to the clock) ends where that iteration's process frame begins (`mark`).
## Load it with `const Points := preload("res://tests/_perf/frame_points.gd")`.

const Instructions := preload("res://tests/_perf/instruction_counter.gd")

## One value a frame: its ms, and its instructions (none unless the counter works).
var ms: Array[float] = []
var instructions: Array[float] = []
var counter := Instructions.new()
var _counting := counter.state == Instructions.State.WORKING
## Main-loop iteration (`Engine.get_process_frames()`) -> the usec and the count of its process
## frame.
var _marked_usec := {}
var _marked_count := {}
var _usec := 0
var _count := 0
var _iteration := 0


## This main-loop iteration's process frame begins (connect to `SceneTree.process_frame`).
func mark() -> void:
	var iteration := Engine.get_process_frames()
	_marked_usec[iteration] = Time.get_ticks_usec()
	if _counting:
		_marked_count[iteration] = counter.read()


## The first measured frame begins here.
func begin() -> void:
	_usec = Time.get_ticks_usec()
	_count = counter.read() if _counting else 0
	_iteration = Engine.get_process_frames()


## A measured frame ended, and the next begins here.
func end_frame() -> void:
	var now := Time.get_ticks_usec()
	var now_count := counter.read() if _counting else 0
	var ended := now
	var ended_count := now_count
	if Engine.get_process_frames() > _iteration + 1:
		ended = _marked_usec.get(_iteration + 1, now)
		ended_count = _marked_count.get(_iteration + 1, now_count)
	ms.append((ended - _usec) / 1000.0)
	if _counting:
		instructions.append(float(ended_count - _count))
	_usec = now
	_count = now_count
	_iteration = Engine.get_process_frames()
