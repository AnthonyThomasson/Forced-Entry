extends GameTest
## Guard of the instruction counts (#354): what `Perf.frame_stats` samples are the main thread's
## instructions, frame by frame, between the same two points as the frame's milliseconds. A planted
## loop raises its frame's count by the loop's own size, the same loop on a worker thread does not,
## and in a run paced to the clock what runs after a frame's process-frame mark is no part of it,
## nor of its ms. No wall-clock bound and no instruction budget: the loop dwarfs an empty arena's
## frame, and the ms are held against the loop's own in the same run.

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
	if counter.broken():  # it can fail after its load-time check: named, and no number is read
		t.check(false, "the instruction counter is broken: " + counter.reason)
		return
	var ran := sum == SUM and size > TURNS
	if not t.require(ran, "premise: the loop runs, over an instruction a turn (%d)" % size):
		return
	await t.seconds(0.5)
	var plain := await _measure(t)
	if plain.is_empty():
		return
	var base := _median(plain["instructions"]["samples"])
	if await _check_main_thread(t, base, size) and await _check_worker_thread(t, base, size):
		await _check_paced(t, base, size)


## The loop on the main thread: the worst frame holds two of them, the 95th percentile (the second
## worst of forty, the rule the ms use) one, the average nine in forty. False once the counter is
## broken, as the checks below.
func _check_main_thread(t: TestContext, base: float, size: float) -> bool:
	var plant := func(i: int) -> void:
		if i % EVERY == 0:
			_work()
			if i == 0:
				_work()
	var stats := await _measure(t, plant)
	if stats.is_empty():
		return false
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
	return true


## The same loop on a worker thread, waited for: the main thread's count barely moves.
func _check_worker_thread(t: TestContext, base: float, size: float) -> bool:
	var sums: Array[int] = []
	var plant := func(i: int) -> void:
		if i % EVERY == 0:
			var thread := Thread.new()
			thread.start(_work)
			sums.append(thread.wait_to_finish())
	var stats := await _measure(t, plant)
	if stats.is_empty():
		return false
	var counts: Array = stats["instructions"]["samples"]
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
	return true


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
	var stats := await _measure(t, plant)
	unhook.call()
	if stats.is_empty():
		return
	if not t.require(idle_runs[0] >= FRAMES - 1, "premise: idle iterations (%d)" % idle_runs[0]):
		return
	var planted := _split(stats["instructions"]["samples"], true)
	var plain := _split(stats["instructions"]["samples"], false)
	# against the arena's own frame (unpaced): every paced frame is followed by an idle iteration
	var most: float = plain.max()
	t.check(
		most - base < NEAR * size,
		"what runs after a frame's mark is no part of it (%d over %d, the loop %d)"
			% [most - base, base, size],
	)
	_expect_near(t, "a paced frame's own loop", _median(planted) - base, size, NEAR * size)
	_check_paced_ms(t, stats["samples"])


## The ms end at the mark as the count does. No wall-clock bound: a planted frame is the loop's own
## ms over a plain one, and a plain one, the loop run after its mark left out, is under half of that
## (ending where the next frame begins, it would hold a whole loop). Medians, so a busy machine's
## spikes move neither.
func _check_paced_ms(t: TestContext, ms: Array) -> void:
	var plain := _median(_split(ms, false))
	var loop := _median(_split(ms, true)) - plain
	t.check(
		plain < 0.5 * loop,
		"what runs after a frame's mark is no part of its ms (%.2f, the loop %.2f)" % [plain, loop],
	)


## Of a paced run's `samples`, the planted frames' or the plain ones', frame 0 aside.
static func _split(samples: Array, planted: bool) -> Array:
	var out: Array = []
	for i in range(1, FRAMES):
		if (i % EVERY == 0) == planted:
			out.append(samples[i])
	return out


## `Perf.frame_stats` over `FRAMES` frames, `each` called at the start of each; {} once the counter
## is broken (`frame_stats` has failed the test naming why: there is no count to compare).
func _measure(t: TestContext, each := Callable()) -> Dictionary:
	var stats := await Perf.frame_stats(t, FRAMES, each)
	var working: bool = stats["instructions"]["state"] == Instructions.State.WORKING
	return stats if working else {}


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
