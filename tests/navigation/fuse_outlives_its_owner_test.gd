extends GameTest
## A `NavFuse` lives until its pool task has been reaped. A fusing joined or abandoned before its
## worker began leaves that task queued, and the gather that owned it may drop it at once: the late
## task must not find its object freed (issues #358, #371). The call still returns without waiting
## for that worker. Once the late task has run, the fusing lets itself go: no `reap` is needed, and
## one that already ran leaves it nothing to do.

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
			+ "that task has run, is then freed with or without a reap, and no call waits for "
			+ "the worker.",
		"tags": ["navigation", "rebake"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 400, 300))


func run(t: TestContext) -> void:
	for reaping: bool in [true, false]:
		await _check_dropped(t, false, reaping)
		await _check_dropped(t, true, reaping)
	await _check_reaped_before_its_own_call(t, true)
	await _check_reaped_before_its_own_call(t, false)


## Hold every pool thread, start a fusing, join it (or abandon it) and drop it, then let the queued
## task run: with `reaping` the test calls `reap` while it waits, without it nothing does.
func _check_dropped(t: TestContext, abandoned: bool, reaping: bool) -> void:
	var how := "%s, %s" % [
		"abandoned" if abandoned else "joined", "reap()" if reaping else "no reap() call",
	]
	await _drain(t, null, true)  # a task an earlier fusing left queued is not this case's
	var gate := Semaphore.new()
	var sleepers := _hold_pool(gate)

	var left := _start_and_drop(t, abandoned)
	t.check(
		not sleepers.any(WorkerThreadPool.is_task_completed),
		"%s: the calls returned with the pool still busy: they waited for no worker" % how,
	)
	t.check(left.get_ref() != null, "%s: alive while its task is queued" % how)

	_free_pool(gate, sleepers)
	await _drain(t, left, reaping)
	t.check(left.get_ref() == null, "%s: freed once its task had run" % how)
	t.check(NavFuse._orphans.is_empty(), "%s: NavFuse holds nothing" % how)


## The late task asks for its own reaping, but `reap` gets there first, before that call is flushed.
## With `held` the fusing is still there when it is, and the call finds nothing to do (a second wait
## for the task would log an engine error); without, `reap` freed the fusing and the engine drops
## the call for the freed object. Any error logged fails the test.
func _check_reaped_before_its_own_call(t: TestContext, held: bool) -> void:
	var how := "reap() first, %s" % ("held" if held else "dropped")
	await _drain(t, null, true)
	var gate := Semaphore.new()
	var sleepers := _hold_pool(gate)
	var fuse := NavFuse.new()
	fuse.start(_outlines())
	fuse.join()
	var left: WeakRef = weakref(fuse)
	if not held:
		fuse = null
	_free_pool(gate, sleepers)
	# no frame between the task's end and the reap, so its deferred call cannot have run yet
	for _i in DRAIN_FRAMES:
		NavFuse.reap()
		if NavFuse._orphans.is_empty():
			break
		OS.delay_msec(DRAIN_STEP_MS)
	t.check(NavFuse._orphans.is_empty(), "%s: it reaped the late task" % how)
	t.check((left.get_ref() != null) == held, "%s: the fusing lives only while held" % how)
	await t.frames(2)  # the message queue flushes the call
	if held:
		t.check(fuse.join() == NavFuse.Found.DONE, "%s: the fusing is done" % how)


## Hold every pool thread until `gate` is posted: two waves, so a task added next is queued behind a
## whole wave that no thread has taken yet.
func _hold_pool(gate: Semaphore) -> Array[int]:
	var sleeper := func() -> void:
		var until := Time.get_ticks_msec() + HELD_MS
		while not gate.try_wait() and Time.get_ticks_msec() < until:
			OS.delay_msec(1)
	var sleepers: Array[int] = []
	for _i in OS.get_processor_count() * 2:
		sleepers.append(WorkerThreadPool.add_task(sleeper, true))
	return sleepers


## Let the sleepers of `_hold_pool` end, and wait for each.
func _free_pool(gate: Semaphore, sleepers: Array[int]) -> void:
	for _i in sleepers.size():
		gate.post()
	for task in sleepers:
		WorkerThreadPool.wait_for_task_completion(task)


func _outlines() -> Array:
	return [PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(40, 40)])]


## Start a fusing and join or abandon it. Only a weak reference leaves this call: the one strong
## reference is a local of it (so this is never a coroutine, whose locals would stay).
func _start_and_drop(t: TestContext, abandoned: bool) -> WeakRef:
	var fuse := NavFuse.new()
	fuse.start(_outlines())
	if abandoned:
		fuse.abandon()
		t.check(fuse.fusion.result().is_empty(), "abandoned: it fused nothing")
	else:
		t.check(fuse.join() == NavFuse.Found.INLINE, "joined: it was fused inline")
		# a gather dropped after its join does both again: neither may wait for the queued task
		t.check(fuse.join() == NavFuse.Found.DONE, "joined: a second join finds it done")
		fuse.abandon()
	return weakref(fuse)


## Step frames until no fusing is kept and `left` (when given) is freed, calling `reap` each frame
## only with `reaping`.
func _drain(t: TestContext, left: WeakRef, reaping: bool) -> void:
	for _i in DRAIN_FRAMES:
		if reaping:
			NavFuse.reap()
		if NavFuse._orphans.is_empty() and (left == null or left.get_ref() == null):
			return
		OS.delay_msec(DRAIN_STEP_MS)
		await t.frames(1)
