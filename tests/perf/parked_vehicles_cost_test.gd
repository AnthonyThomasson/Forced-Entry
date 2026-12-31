extends GameTest
## Performance guard for parked vehicles at rest (issue #346 rule 10, `docs/vehicles.md`): what 20
## of them add to a frame, as a difference. One district, no fight, drawn by Main's 3D view
## (headless: the CPU side, so the meshes carried and mirrored but nothing rendered) with the
## re-baker ticking. Two cases, in one world: the district as it is, then with the 100 calm
## civilians Main builds, each of whom asks for the stopped vehicles every frame. In each the
## district's frames are measured in blocks of `BLOCK_FRAMES`, with the 20 parked in one block and
## gone in the next, in the order with, without, without, with, so a steady drift of the machine
## falls on both. A round's cost is its two blocks with them minus its two without; the result is
## the median of the rounds, held to `BUDGET_MS`, among civilians to `CIVILIANS_BUDGET_MS`: on a
## quiet Mac three runs read 0.15, 0.20 and 0.20 ms there (without civilians 0.13, 0.10, 0.11),
## while main-thread instructions put the real cost at about 0.16 ms: 0.2 failed on wobble alone.
## Every block of the civilians' case plays the same walk: the same 100 are spawned afresh with no
## car about (a spawn keeps off them), the 20 parked or not, and as many frames waited. A walking
## civilian's body is posed only where the camera sees it and the walkers never come back to where
## they were, so blocks one after another would not compare. Their 20 stand only in bays whose
## vehicle bends no walkway lane (a few bays' cars do, and a civilian would walk round them), so
## the case does not measure the cost of going round a car, nor of the frame in which a car stops or
## leaves: the parked ones are there and at rest before a block is measured. How far apart the
## walks end with and without is logged, and held to `SAME_WALK`.
## The number is CPU time only: it holds no GPU cost.
## Beside the ms, the main-thread instructions the 20 add a frame are reported where they are
## counted (`perf-instructions.md`), with what they come to in ms at this run's own ms per
## instruction: a rough figure, with no verdict.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const ViewScript := preload("res://scenes/main_view3d.gd")
const Lanes := preload("res://scenes/ai/civilian/civilian_lanes.gd")
const Lane := preload("res://scenes/ai/civilian/civilian_lane.gd")
const SEED := 7
const COUNT := 20
const CIVILIANS := 100
## More vehicles than a district has bays: all of them are filled.
const EVERY_BAY := 10_000
## Calm walking is over the ground faster than this (px/s), not running.
const WALKING := 10.0
## How many physics frames after their spawn a block of the civilians' case starts: their first
## steps taken, and the parked ones' holes baked. Frames, not seconds: a wait on the clock is a
## frame longer now and then, and every walker is then a step on.
const CIVILIANS_WARMUP_FRAMES := 180
## A walker ends a block no further (px) from where it ends it with no car about: a car by its
## lane adds points to its way, on the same line.
const SAME_WALK := 0.5
## The most 20 parked vehicles may add to the average frame (ms): the ticket's, and among civilians
## (the header says why).
const BUDGET_MS := 0.2
const CIVILIANS_BUDGET_MS := 0.3
const BLOCKS := [true, false, false, true]
const BLOCK_FRAMES := 90
const ROUNDS := 6
## How long (sim s) the re-baker has to take a change in: two ticks and a gather.
const SETTLE_S := 2.5

var _parked := false
var _view: CanvasLayer
## Where the civilians' case parks: the 20 bays' spots, none of whose vehicle bends a lane. Empty
## in the first case, which parks as a match does.
var _spots: Array[Vector2] = []


func describe() -> Dictionary:
	return {
		"name": "20 parked vehicles add little to a frame",
		"description": "The same district with and without 20 parked vehicles, alternating, no "
			+ "fight, alone and then with 100 calm civilians: the median difference of the average "
			+ "frame stays within 0.2 ms alone and 0.3 ms with them.",
		"tags": ["perf", "vehicle", "parking", "civilian", "district", "match"],
		"timeout": 400.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.own_picture()
	s.von_down()
	s.switch(&"nav.rebake", true)


func run(t: TestContext) -> void:
	Perf.warm_sounds()
	_view = _open_view(t)
	await t.seconds(SETTLE_S)
	if (not await _measure(t, "parked vehicles", _switch, BUDGET_MS) or not await _switch(t, false)
			or not await _find_clear_bays(t)
			# Unmeasured: the first 100 spawned walk a step or two apart from all later ones.
			or not await _replay(t, false)):
		return
	await _measure(t, "parked vehicles among civilians", _replay, CIVILIANS_BUDGET_MS)


## The rounds of one case, each block made ready by `ready` (`(t, on)`, false when the test has
## ended), logged as `label` and held to `budget` (ms). False when the test has ended.
func _measure(t: TestContext, label: String, ready: Callable, budget: float) -> bool:
	var case := Case.new()
	for round_index in ROUNDS:
		var cost := 0.0
		var count := 0.0
		for on: bool in BLOCKS:
			if not await ready.call(t, on):
				return false
			var stats := await Perf.frame_stats(t, BLOCK_FRAMES)
			var read := case.take(on, stats)
			case.stood(on, t.world.match_handle.crowd.civilians)
			cost += read.x / 2.0 if on else -read.x / 2.0
			count += read.y / 2.0 if on else -read.y / 2.0
		case.costs.append(snappedf(cost, 0.001))
		case.counts.append(count)
	var median := _median(case.costs)
	GameLog.say(
		"PERF %s: with %.3f ms, without %.3f ms, median of the rounds %.3f, rounds %s"
		% [label, _mean(case.ms[true]), _mean(case.ms[false]), median, case.costs],
	)
	_report_instructions(t, label, case)
	if not t.world.match_handle.crowd.civilians.is_empty():
		_check_walks(t, label, case)
	Perf.within(t, label + ", ms added a frame by %d" % COUNT, median, budget)
	return true


## Log how many walk at each block's end and how far apart the walks end with the parked ones and
## without; hold both to what makes the blocks comparable.
func _check_walks(t: TestContext, label: String, case: Case) -> void:
	var apart := case.apart()
	GameLog.say(
		"PERF %s: civilians walking at each block's end %s; a block ends %d walkers, the furthest "
		% [
			label,
			case.walking,
			apart.x,
		] + "%.2f px, from where it ends with no car about" % apart.y,
	)
	t.check(case.walking.min() > 0, "%s: civilians walk in every block" % label)
	t.check(apart.y <= SAME_WALK, "%s: the walks are the same with and without the cars" % label)


## Log the instructions the parked ones add a frame in `case`, and what they come to in ms at this
## run's ms per instruction, over all the case's blocks. No verdict.
func _report_instructions(t: TestContext, label: String, case: Case) -> void:
	var all_counts: Array = case.instructions[true] + case.instructions[false]
	if case.no_counts != "" or _mean(all_counts) <= 0.0:
		GameLog.say(
			"PERF %s main-thread instructions/frame: no counts (%s)" % [label, case.no_counts],
		)
		return
	var added := _median(case.counts)
	var rounds := case.counts.map(func(n: float) -> float: return snappedf(n / 1.0e6, 0.001))
	var ms_per_count := _mean(case.ms[true] + case.ms[false]) / _mean(all_counts)
	t.trace(label + " added instructions/frame", added)
	GameLog.say(
		("PERF %s: with %.3f M, without %.3f M main-thread instructions/frame; added %.3f M (no "
				+ "budget), about %.3f ms at this run's %.3f ms per M, rounds %s M")
		% [
			label,
			_mean(case.instructions[true]) / 1.0e6,
			_mean(case.instructions[false]) / 1.0e6,
			added / 1.0e6,
			added * ms_per_count,
			ms_per_count * 1.0e6,
			rounds,
		],
	)


## The middle of `values`: of an even number, the mean of the middle two.
func _median(values: Array[float]) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	var middle := floori(sorted.size() / 2.0)
	return sorted[middle] if sorted.size() % 2 == 1 else (sorted[middle - 1] + sorted[middle]) / 2.0


func _mean(values: Array) -> float:
	var total := 0.0
	for value in values:
		total += value
	return total / values.size()


## Main's 3D view of the test world, looking at the house.
func _open_view(t: TestContext) -> CanvasLayer:
	var camera := Camera2D.new()
	t.world.add_child(camera)
	var view: CanvasLayer = ViewScript.new()
	t.world.add_child(view)
	view.begin(camera)
	view.mirror_world(t.world)
	view.light_world(t.world, SEED, t.world.match_handle.site_rooms)
	return view


## Park the vehicles (`on`) or take them away, and wait for the world to take it in. False (the test
## ends) when the parked ones are not all there and at rest.
func _switch(t: TestContext, on: bool) -> bool:
	if on == _parked:
		return true
	_parked = on
	var handle: MatchHandle = t.world.match_handle
	if on:
		_park(t)
	else:
		for v: Node in handle.vehicles():
			v.queue_free()
	await t.seconds(SETTLE_S)
	await t.until(func() -> bool: return not handle.nav.updater.busy(), 10.0)
	if not on:
		return t.require(handle.vehicles().is_empty(), "premise: none is left")
	return _stand(t)


## A block of the civilians' case: no car about, the 100 spawned afresh, then the 20 parked (`on`)
## or not, and `CIVILIANS_WARMUP_FRAMES` waited either way. False when the test has ended.
func _replay(t: TestContext, on: bool) -> bool:
	var handle: MatchHandle = t.world.match_handle
	for civ: Node in handle.crowd.civilians.duplicate():
		handle.crowd.leave(civ)
	await t.frames(2)
	if not await _switch(t, false):
		return false
	MatchCivilians.populate(handle, CIVILIANS, SEED)
	_parked = on
	if on:
		_park(t)
	await t.frames(CIVILIANS_WARMUP_FRAMES)
	return (t.require(
		handle.crowd.civilians.size() == CIVILIANS,
		"a hundred civilians spawned (%d)" % handle.crowd.civilians.size(),
	) and (not on or _stand(t)))


## Whether the 20 stand parked at rest, mirrored and told as stopped, and (among civilians) bend no
## walkway lane. False ends the test.
func _stand(t: TestContext) -> bool:
	var handle: MatchHandle = t.world.match_handle
	var vehicles := handle.vehicles()
	if not t.require(
		vehicles.size() == COUNT
			and vehicles.all(func(v: Node) -> bool: return not v.is_physics_processing())
			and vehicles.all(func(v: Node) -> bool: return _view.carrier.mesh_of(v) != null)
			and handle.nav.stopped_vehicles()["outlines"].size() == COUNT,
		"premise: %d vehicles stand at rest, mirrored in the view (%d)" % [COUNT, vehicles.size()],
	):
		return false
	if handle.crowd.civilians.is_empty():
		return true
	var bent := _bent_lanes(
		_walkway(handle),
		_walkway(handle),
		handle.nav.stopped_vehicles()["outlines"],
	)
	return t.require(bent == 0, "premise: the parked ones bend no walkway lane (%d do)" % bent)


## Park the case's 20: as a match does, or, with `_spots`, those of a full district's that stand
## there (the same bays, kinds and colours each time: one seed).
func _park(t: TestContext) -> void:
	var handle: MatchHandle = t.world.match_handle
	MatchVehicles.populate(
		t.world, handle.district, COUNT if _spots.is_empty() else EVERY_BAY, SEED,
	)
	if _spots.is_empty():
		return
	# Gone at once: no walker is to see a car in a bay the case does not park in.
	for v: Node2D in handle.vehicles():
		if not _spots.has(v.global_position):
			v.free()


## Fill every bay once and keep in `_spots` the first 20 whose vehicle bends no walkway lane. False
## (the test ends) when there are not that many.
func _find_clear_bays(t: TestContext) -> bool:
	var handle: MatchHandle = t.world.match_handle
	MatchVehicles.populate(t.world, handle.district, EVERY_BAY, SEED)
	await t.seconds(SETTLE_S)
	var lanes := _walkway(handle)
	var bare := _walkway(handle)
	var every := handle.vehicles()
	for v: Node2D in every:
		if _spots.size() < COUNT and _bent_lanes(lanes, bare, [NavHoles.hull_of(v)]) == 0:
			_spots.append(v.global_position)
		v.queue_free()
	await t.seconds(SETTLE_S)
	await t.until(func() -> bool: return not handle.nav.updater.busy(), 10.0)
	return t.require(
		_spots.size() == COUNT,
		"premise: %d bays of %d bend no walkway lane" % [_spots.size(), every.size()],
	)


## The lanes over the walking ground of the match's district, with no vehicle yet.
func _walkway(handle: MatchHandle) -> RefCounted:
	var lanes := Lanes.new()
	lanes.ground = CivilianGround.of(
		handle.site(), NavBuilder.furniture_holes(handle.site()), NavBuilder.OBSTACLE_MARGIN,
	)
	return lanes


## How many walkway edges, each way, `lanes` lays another way round `outlines` than `bare` does
## with no vehicle.
func _bent_lanes(lanes: RefCounted, bare: RefCounted, outlines: Array) -> int:
	lanes.take(outlines)
	var bent := 0
	for a in lanes.ground.nodes.size():
		for b: int in lanes.ground.neighbours[a]:
			var from: Vector2 = lanes.ground.nodes[a]
			if lanes.way(Lane.new(), a, b, from) != bare.way(Lane.new(), a, b, from):
				bent += 1
	return bent


## One case's readings: each round's added ms and instructions, and each block's.
class Case:
	## Each round's ms and instructions added a frame by the parked ones.
	var costs: Array[float] = []
	var counts: Array[float] = []
	## Each block's average ms and instructions a frame, with them (true) and without.
	var ms := { true: [], false: [] }
	var instructions := { true: [], false: [] }
	## How many civilians walk at each block's end, and where they all stand then, with and without.
	var walking: Array[int] = []
	var ends := { true: [], false: [] }
	## Why nothing is counted ("" where instructions are).
	var no_counts := ""


	## Keep a block's `frame_stats`, parked (`on`) or not; its (ms, instructions) a frame.
	func take(on: bool, stats: Dictionary) -> Vector2:
		var counted: Dictionary = stats["instructions"]
		no_counts = counted["reason"]
		var read := Vector2(stats["avg_ms"], counted.get("avg", 0.0))
		ms[on].append(read.x)
		instructions[on].append(read.y)
		return read


	## Keep where `civilians` stand at a block's end, parked (`on`) or not, and how many walk.
	func stood(on: bool, civilians: Array) -> void:
		walking.append(civilians.filter(
			func(civ: Node2D) -> bool:
				return (not civ.health.is_dead
						and not civ.movement.is_running()
						and civ.movement.velocity.length() > WALKING),
		).size())
		ends[on].append(civilians.map(func(civ: Node2D) -> Vector2: return civ.global_position))


	## Over every block: the most walkers that end it elsewhere than the first block with no car
	## does (x), and the furthest of them, px (y).
	func apart() -> Vector2:
		var out := Vector2.ZERO
		for block: Array in ends[true] + ends[false]:
			var moved := 0
			for i in block.size():
				var far: float = block[i].distance_to(ends[false][0][i])
				moved += 1 if far > 0.01 else 0
				out.y = maxf(out.y, far)
			out.x = maxf(out.x, moved)
		return out
