extends RefCounted
## AI PERCEPTION sub-domain — the option groups a snapshot builds on demand, built ahead of the walk
## in steps: a run of `GroupBuild`s, each begun when its turn comes and handed to the snapshot as it
## ends (its job's `keep`), so the planner finds the group built. The decision job drives it,
## within `PrepareSteps` (`decision-job.md`), a priced step at a time: `next_kind()` says what the
## next step is (`GroupBuild.Kind`: a unit of work, a build's free finish, or the end), `step()`
## runs it. Each step holds the walked-route memo while it runs (`open`), as any lazy read does.

const GroupBuild := preload("res://scenes/ai/perception/snapshot/group_build.gd")
## The kinds of step, as `GroupBuild` says them.
const Kind := GroupBuild.Kind

## Opens the walked-route memo for a step.
var _open: Callable
## The groups still to build, in order, the one in hand and its build (null between groups).
var _jobs: Array[Job] = []
var _job: Job
var _build: RefCounted


## Begin building the groups of `jobs`, each step holding what `open` returns.
func begin(open: Callable, jobs: Array[Job]) -> RefCounted:
	_open = open
	_jobs = jobs
	return self


## What the next step is (`Kind`): works through what needs no price first (the next group's begin,
## a group the snapshot holds already, or came to hold while it was in hand), a few reads at most.
func next_kind() -> int:
	var _walks: RefCounted = _open.call()
	if _build != null and _job.held.call():
		_build = null  # Built whole meanwhile (a reader of everything): its steps are not wanted.
	while _build == null and not _jobs.is_empty():
		_job = _jobs.pop_front()
		if _job.held.call():
			continue
		_build = _job.begin.call()
		if _build.done():
			_end()
	if _build == null:
		return Kind.DONE
	return _build.next_kind()


## Whether every group is built.
func done() -> bool:
	return _build == null and _jobs.is_empty()


## Run the next step: a unit of the group in hand, or its finish.
func step() -> void:
	if next_kind() == Kind.DONE:
		return
	var _walks: RefCounted = _open.call()
	_build.step()
	if _build.done():
		_end()


## The group in hand is built: to the snapshot.
func _end() -> void:
	_job.keep.call(_build.result)
	_build = null


## One group of a run, as its snapshot hands it out.
class Job:
	extends RefCounted
	## Says whether the snapshot holds the group.
	var held: Callable
	## Begins the group's build and returns it (a `GroupBuild`).
	var begin: Callable
	## Hands the snapshot the built group.
	var keep: Callable

	func _init(held_: Callable, begin_: Callable, keep_: Callable) -> void:
		held = held_
		begin = begin_
		keep = keep_
