extends GameTest
## Guard of the instruction counts (#354): what `Perf.frame_stats` samples are the main thread's
## instructions, frame by frame, between the same two points as the frame's milliseconds. A planted
## loop raises its frame's count by the loop's own size, the same loop on a worker thread does not,
## and in a run paced to the clock what runs after a frame's process-frame mark is no part of it.
## No wall-clock bound and no instruction budget: the loop dwarfs an empty arena's frame.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const Instructions := preload("res://tests/_perf/instruction_counter.gd")
## Turns of the planted loop: hundreds of millions of instructions.
const TURNS := 1_000_000
const FRAMES := 40
## Frames 0, `EVERY`, 2 x `EVERY`... are planted (eight of the forty), frame 0 twice over.
const EVERY := 5
## What the loop adds up to (the integers below `TURNS`).
const SUM := 499_999_500_000
## How far (a share of the loop's size) a frame may read from what was planted in it.
const NEAR := 0.1


func describe() -> Dictionary:
	return {
		"name": "A frame's instructions are what its main thread ran",
		"description": "A planted loop raises its frame's main-thread instruction count by its "
			+ "size; the same loop on a worker thread does not.",
		"tags": ["perf", "instructions"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 400, 300))


func run(t: TestContext) -> void:
	var counter := Instructions.new()
	if counter.state == Instructions.State.NO_COUNTS:
		t.skip(counter.reason)
		return
	var working := counter.state == Instructions.State.WORKING
	if not t.require(working, "the instruction counter works (%s)" % counter.reason):
		return
	var before := counter.read()
	var sum := _work()
	var size := float(counter.read() - before)
	var ran := sum == SUM and size > TURNS
	if not t.require(ran, "premise: the loop runs, over an instruction a turn (%d)" % size):
		return
	await t.seconds(0.5)
	var base := _median(await _counts(t))
	await _check_main_thread(t, base, size)
	await _check_worker_thread(t, base, size)
	await _check_paced(t, base, size)


## The loop on the main thread: the worst frame holds two of them, the 95th percentile (the second
## worst of forty, the rule the ms use) one, the average nine in forty.
func _check_main_thread(t: TestContext, base: float, size: float) -> void:
	var plant := func(i: int) -> void:
		if i % EVERY == 0:
			_work()
			if i == 0:
				_work()
	var stats := await Perf.frame_stats(t, FRAMES, plant)
	var counted: Dictionary = stats["instructions"]
	_expect_near(t, "the worst frame's raise", counted["max"] - base, 2.0 * size, NEAR * size)
	_expect_near(t, "the 95th percentile's raise", counted["p95"] - base, size, NEAR * size)
	_expect_near(
		t,
		"the average's raise",
		counted["avg"] - base,
		9.0 / FRAMES * size,
		NEAR * size / 4,
	)


## The same loop on a worker thread, waited for: the main thread's count barely moves.
func _check_worker_thread(t: TestContext, base: float, size: float) -> void:
	var sums: Array[int] = []
	var plant := func(i: int) -> void:
		if i % EVERY == 0:
			var thread := Thread.new()
			thread.start(_work)
			sums.append(thread.wait_to_finish())
	var counts := await _counts(t, plant)
	t.check(
		sums.size() == 8 and sums.all(func(s: int) -> bool: return s == SUM),
		"premise: the worker threads ran the loop (%d)" % sums.size(),
	)
	var most: float = counts.max()
	t.check(
		most - base < NEAR * size,
		"the loop on a worker thread is not counted (the worst frame reads %d over %d, the loop %d)"
			% [most - base, base, size],
	)


## A run paced to the clock (the editor's GdUnit panel) also runs iterations that step no physics: a
## frame followed by one ends where that iteration's process frame begins. At 30 physics ticks under
## `--fixed-fps 60` every other iteration is one: the loop run there, after the mark, is in no
## frame, and the loop run in the frame itself still is.
func _check_paced(t: TestContext, base: float, size: float) -> void:
	StaticLedger.override(Engine, &"physics_ticks_per_second", 30)
	await t.frames(4)
	var tree := t.world.get_tree()
	var step := [-1]
	var idle_runs := [0]
	var after_the_mark := func() -> void:
		if Engine.get_physics_frames() == step[0]:
			idle_runs[0] += 1
			_work()
		step[0] = Engine.get_physics_frames()
	var unhook := func() -> void:
		if tree.process_frame.is_connected(after_the_mark):
			tree.process_frame.disconnect(after_the_mark)
	t.world.tree_exiting.connect(unhook)  # a test that ends mid-measurement
	var plant := func(i: int) -> void:
		if i == 0:
			# connected after `frame_stats`' own mark, so it runs after it
			tree.process_frame.connect(after_the_mark)
		elif i % EVERY == 0:
			_work()
	var counts := await _counts(t, plant)
	unhook.call()
	if not t.require(idle_runs[0] >= FRAMES - 1, "premise: idle iterations (%d)" % idle_runs[0]):
		return
	var planted: Array = []
	var plain: Array = []
	for i in range(1, FRAMES):
		(planted if i % EVERY == 0 else plain).append(counts[i])
	# against the arena's own frame (unpaced): every paced frame is followed by an idle iteration
	var most: float = plain.max()
	t.check(
		most - base < NEAR * size,
		"what runs after a frame's mark is no part of it (%d over %d, the loop %d)"
			% [most - base, base, size],
	)
	_expect_near(t, "a paced frame's own loop", _median(planted) - base, size, NEAR * size)


## The counts of `FRAMES` frames, `each` called at the start of each (as `Perf.frame_stats`).
func _counts(t: TestContext, each := Callable()) -> Array:
	var stats := await Perf.frame_stats(t, FRAMES, each)
	return stats["instructions"]["samples"]


func _expect_near(t: TestContext, what: String, got: float, want: float, within: float) -> void:
	t.check(
		absf(got - want) <= within,
		"%s is %d, planted %d (within %d)" % [what, got, want, within],
	)


static func _median(values: Array) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[sorted.size() >> 1]


static func _work() -> int:
	var total := 0
	for i in TURNS:
		total += i
	return total
