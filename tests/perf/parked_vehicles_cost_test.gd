extends GameTest
## Performance guard for parked vehicles at rest (issue #346 rule 10, `docs/vehicles.md`): what 20
## of them add to a frame, as a difference. One district, no fight, drawn by Main's 3D view
## (headless: the CPU side, so the meshes carried and mirrored but nothing rendered) with the
## re-baker ticking. The district's frames are measured in blocks of `BLOCK_FRAMES`, with the 20
## parked in one block and gone in the next, in the order with, without, without, with, so a steady
## drift of the machine falls on both; after each change the re-baker is left to finish. A round's
## cost is its two blocks with them minus its two without; the result is the median of the rounds,
## held to `BUDGET_MS`. The number is CPU time only: it holds no GPU cost.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const ViewScript := preload("res://scenes/main_view3d.gd")
const SEED := 7
const COUNT := 20
## The most 20 parked vehicles may add to the average frame (ms): the ticket's.
const BUDGET_MS := 0.2
const BLOCKS := [true, false, false, true]
const BLOCK_FRAMES := 90
const ROUNDS := 6
## How long (sim s) the re-baker has to take a change in: two ticks and a gather.
const SETTLE_S := 2.5

var _parked := false
var _view: CanvasLayer


func describe() -> Dictionary:
	return {
		"name": "20 parked vehicles add little to a frame",
		"description": "The same district with and without 20 parked vehicles, alternating, no "
			+ "fight: the median difference of the average frame stays within 0.2 ms.",
		"tags": ["perf", "vehicle", "parking", "district", "match"],
		"timeout": 200.0,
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
	var costs: Array[float] = []
	var with_them: Array[float] = []
	var without: Array[float] = []
	for round_index in ROUNDS:
		var cost := 0.0
		for on: bool in BLOCKS:
			if not await _switch(t, on):
				return
			var stats := await Perf.frame_stats(t, BLOCK_FRAMES)
			var ms: float = stats["avg_ms"]
			(with_them if on else without).append(ms)
			cost += ms / 2.0 if on else -ms / 2.0
		costs.append(snappedf(cost, 0.001))
	var sorted := costs.duplicate()
	sorted.sort()
	# The middle two of an even number of rounds.
	var middle := floori(ROUNDS / 2.0)
	var median: float = (sorted[middle - 1] + sorted[middle]) / 2.0
	GameLog.say(
		"PERF parked vehicles: with %.3f ms, without %.3f ms, median of the rounds %.3f, rounds %s"
		% [_mean(with_them), _mean(without), median, costs],
	)
	Perf.within(t, "20 parked vehicles, ms added a frame", median, BUDGET_MS)


func _mean(values: Array[float]) -> float:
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
		MatchVehicles.populate(t.world, handle.district, COUNT, SEED)
	else:
		for v: Node in handle.vehicles():
			v.queue_free()
	await t.seconds(SETTLE_S)
	await t.until(func() -> bool: return not handle.nav.updater.busy(), 10.0)
	if not on:
		return t.require(handle.vehicles().is_empty(), "premise: none is left")
	var vehicles := handle.vehicles()
	return t.require(
		vehicles.size() == COUNT
			and vehicles.all(func(v: Node) -> bool: return not v.is_physics_processing())
			and vehicles.all(func(v: Node) -> bool: return _view.carrier.mesh_of(v) != null)
			and handle.nav.stopped_vehicles()["outlines"].size() == COUNT,
		"premise: %d vehicles stand at rest, mirrored in the view (%d)" % [COUNT, vehicles.size()],
	)
