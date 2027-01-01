extends GameTest
## A `NavFuse` lives until its pool task has been reaped. A fusing joined or abandoned before its
## worker began leaves that task queued, and the gather that owned it may drop it at once: the late
## task must not find its object freed (issues #358, #371). The call still returns without waiting
## for that worker.

## The longest a sleeper holds its thread unreleased, so a call that did wait for the queued task
## fails the test instead of hanging it.
const HELD_MS := 5000
## The frames the late task is given to run and be reaped, each at least `DRAIN_STEP_MS` long.
const DRAIN_FRAMES := 600
const DRAIN_STEP_MS := 2


func describe() -> Dictionary:
	return {
		"name": "A fusing dropped before its worker began lives until its task is reaped",
		"description": "NavFuse joined or abandoned with its task still queued stays alive until "
			+ "that task has run and been reaped, and neither call waits for the worker.",
		"tags": ["navigation", "rebake"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 400, 300))


func run(t: TestContext) -> void:
	await _check_dropped(t, false)
	await _check_dropped(t, true)


## Hold every pool thread, start a fusing, join it (or abandon it) and drop it, then let the queued
## task run.
func _check_dropped(t: TestContext, abandoned: bool) -> void:
	var how := "abandoned" if abandoned else "joined"
	await _drain(t, null)  # a task an earlier fusing left queued is not this case's
	var gate := Semaphore.new()
	var sleeper := func() -> void:
		var until := Time.get_ticks_msec() + HELD_MS
		while not gate.try_wait() and Time.get_ticks_msec() < until:
			OS.delay_msec(1)
	var sleepers: Array[int] = []
	# two waves: the fusing is queued behind a whole wave that no thread has taken yet
	for _i in OS.get_processor_count() * 2:
		sleepers.append(WorkerThreadPool.add_task(sleeper, true))

	var left := _start_and_drop(t, abandoned)
	t.check(
		not sleepers.any(WorkerThreadPool.is_task_completed),
		"%s: the call returned with the pool still busy: it waited for no worker" % how,
	)
	t.check(left.get_ref() != null, "%s: alive while its task is queued" % how)

	for _i in sleepers.size():
		gate.post()
	for task in sleepers:
		WorkerThreadPool.wait_for_task_completion(task)
	await _drain(t, left)
	t.check(left.get_ref() == null, "%s: freed once its task was reaped" % how)
	t.check(NavFuse._orphans.is_empty(), "%s: NavFuse holds nothing" % how)


## Start a fusing and join or abandon it. Only a weak reference leaves this call: the one strong
## reference is a local of it (so this is never a coroutine, whose locals would stay).
func _start_and_drop(t: TestContext, abandoned: bool) -> WeakRef:
	var fuse := NavFuse.new()
	fuse.start([PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(40, 40)])])
	if abandoned:
		fuse.abandon()
		t.check(fuse.fusion.result().is_empty(), "abandoned: it fused nothing")
	else:
		t.check(fuse.join() == NavFuse.Found.INLINE, "joined: it was fused inline")
	return weakref(fuse)


## Reap until no task is kept and `left` (when given) is freed.
func _drain(t: TestContext, left: WeakRef) -> void:
	for _i in DRAIN_FRAMES:
		NavFuse.reap()
		if NavFuse._orphans.is_empty() and (left == null or left.get_ref() == null):
			return
		OS.delay_msec(DRAIN_STEP_MS)
		await t.frames(1)
