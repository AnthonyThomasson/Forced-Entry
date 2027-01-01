class_name NavFuse extends RefCounted
## Navigation domain: one fusing of footprints (`NavUnion`) run on a worker thread, with a way out
## when the thread never starts. The pool has no cancel, so a task still queued when its result is
## wanted (every thread busy) would hold the frame until a thread frees. The fusing is claimed by
## whoever gets to it first: the worker (the task finds it claimed no more) or `join`, which then
## runs it on the calling thread, so a frame never waits for a thread that has not begun. Either
## way the result is the one a single `NavUnion.fuse` makes. A task holds no reference to its
## fusing, so one left queued is held by the class (`_orphans`) until it is waited for.

## How `join` found the fusing.
enum Found {
	DONE,
	WAITED,
	INLINE,
}

## The fusings a `join` or an `abandon` took from a task still queued: held here so the task runs on
## a live object, until that task is waited for (the pool wants every task waited for): by the call
## the task makes for as it runs (`_reap_late`), or by a `reap` before it.
static var _orphans: Array[NavFuse] = []

## The fusion the outlines were fed to; read its `result()` after `join`.
var fusion := NavUnion.new()
## The fusion as the source takes it (`NavSource.prepared_holes`), made with it; read after `join`.
var prepared: Array = []
var _outlines: Array = []
var _origin := Vector2.ZERO
var _task := -1
## The task of a fusing in `_orphans`, -1 otherwise: apart from `_task`, so a later `join` or
## `abandon` never waits for it.
var _late := -1
var _mutex := Mutex.new()
var _claimed := false


## Start fusing `outlines` (closed polygons, `origin` taken off each point first: the footprints of
## the world in the frame of the bake, `NavSource.local_outlines`) on a high-priority worker (so it
## does not queue behind the bakes in flight), and preparing the fusion for the source
## (`prepared`). With `on_worker` false none is queued: the test seam of a thread that never starts.
func start(outlines: Array, on_worker := true, origin := Vector2.ZERO) -> void:
	_outlines = outlines
	_origin = origin
	if on_worker:
		_task = WorkerThreadPool.add_task(_run, true, "nav gather fuse")


## Have the fusing done: `Found.DONE` when the worker had finished, `WAITED` when it was running
## and the call waited for it, `INLINE` when it had not started and this call fused on its own
## thread.
func join() -> Found:
	var found := Found.DONE
	if _take():
		_fuse()
		found = Found.INLINE
		_orphan()
	elif _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			found = Found.WAITED
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	return found


## Drop the fusing before it is wanted: none runs that has not begun, and a running one is waited
## for.
func abandon() -> void:
	if _take():
		_orphan()
	elif _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Wait for the queued tasks `join` and `abandon` left that are done now, and let their fusings go.
static func reap() -> void:
	for fuse in _orphans.duplicate():
		if WorkerThreadPool.is_task_completed(fuse._late):
			fuse._reap_late()


## The worker's task: fuse, unless a `join` or an `abandon` has claimed it; then ask the main thread
## to reap this task, which nothing else waits for.
func _run() -> void:
	if _take():
		_fuse()
	else:
		_reap_late.call_deferred()


## On the main thread: wait for this fusing's late task, which has run and is returning, and let the
## fusing go. Nothing to do when `reap` has.
func _reap_late() -> void:
	if _late < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_late)
	_late = -1
	_orphans.erase(self)


## Fuse the outlines and prepare the result: the work of whoever claimed it.
func _fuse() -> void:
	fusion.add_all(NavSource.local_outlines(_origin, _outlines))
	prepared = NavSource.prepared_holes(fusion.result())


## Claim the fusing; false when the worker (or a call) has it.
func _take() -> bool:
	_mutex.lock()
	var mine := not _claimed
	_claimed = true
	_mutex.unlock()
	return mine


## The task is queued still and a no-op when it runs: this fusing is held until it is waited for.
func _orphan() -> void:
	if _task >= 0:
		_late = _task
		_task = -1
		_orphans.append(self)
