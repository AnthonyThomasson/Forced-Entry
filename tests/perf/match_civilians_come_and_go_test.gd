extends GameTest
## Performance guard for civilians joining and leaving a match (#345, `docs/civilians.md` CV17,
## CV18): in the match of `perf/match_civilians_stress` (the 5v5 of `Perf.configure_match` with 100
## civilians, the parking lots straight for its reason, #328), after first contact, a civilian
## leaves or joins every `EVERY` frames: joins on a drawn spot and exactly where a calm one left,
## leaves of calm, fleeing and hiding ones. The worst frame among every join's own and the two
## after it is held to two 60 fps frames (33.4 ms, `Perf.SMOOTH_MAX_MS`), and so is the worst among
## the leaves', judged as `Perf.within_frame` says: on main-thread instructions where they are
## counted, on the ms in a quiet run or where they are not. The plain frames between are the
## fight's own, which other guards hold: they are reported beside, not checked. A shot posted beside
## a walker now and then, from the start on, keeps civilians fleeing and hiding.
## Headless measures CPU only; `perf/civilian_join_drawn` holds the drawn frames.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const Churn := preload("res://tests/_perf/churn_probe.gd")
const State := preload("res://scenes/ai/civilian/civilian_flight.gd").State
const PER_SIDE := 5
const CIVILIANS := 100
const MEASURE_FRAMES := 720
## A join or a leave every this many frames, from the frame `FIRST`.
const EVERY := 15
const FIRST := 7
## What happens, over and over: a leave and a join by turns, so the crowd stays 99 or 100.
const ROUND := [
	["leave", "calm"],
	["join", "on a drawn spot"],
	["leave", "fleeing"],
	["join", "at a point"],
	["leave", "hiding"],
	["join", "on a drawn spot"],
	["leave", "calm"],
	["join", "at a point"],
]
## The flight states a leaving civilian is picked by.
const STATES := {
	"calm": [State.CALM],
	"fleeing": [State.SEARCHING, State.RUNNING, State.STRAIGHT],
	"hiding": [State.HIDING],
}
## The least of each kind of join and leave the window must have held.
const LEAST := 4
## A shot is posted beside a walker every this many frames, warm-up and window.
const SHOT_EVERY := 90
## It is posted this far (px) beside the walker it is meant for.
const SHOT_OFF := 200.0

var _churn := Churn.new()
## Where the last calm civilian to leave stood: a sidewalk spot, free again.
var _freed := Vector2.INF
## Those who left, as instance ids.
var _gone: Array[int] = []


func describe() -> Dictionary:
	return {
		"name": "Civilians join and leave a 5v5 without a slow frame",
		"description": "Five defenders and five invaders fight in a district with 100 civilians "
			+ "while civilians join and leave, calm, fleeing and hidden; no frame a join or leave "
			+ "touches takes over two 60 fps frames.",
		"tags": ["match", "civilian", "spawn", "flight", "crowd"],
		"timeout": 60.0,
		"allowed_logs": Perf.MATCH_LOGS,
	}


func configure(s: TestSetup) -> void:
	Perf.configure_match(s, PER_SIDE, CIVILIANS)
	s.switch(&"worldgen.lot_angles", false)


func run(t: TestContext) -> void:
	Perf.warm_sounds()
	var handle: MatchHandle = t.world.match_handle
	var crowd := handle.crowd
	if not t.require(
			handle.combatants.size() == PER_SIDE * 2 and crowd.civilians.size() == CIVILIANS,
			"ten combatants and a hundred civilians stand (%d, %d)"
				% [handle.combatants.size(), crowd.civilians.size()],
	):
		return
	for civilian: Node2D in crowd.civilians.slice(0, CIVILIANS, 10):
		_shoot_beside(civilian)
	if not await Perf.warm_until_contact(t, "come and go", handle.combatants):
		return
	var each := func(frame: int) -> void:
		if frame % SHOT_EVERY == 0:
			var walkers := _in_state(crowd, "calm")
			if not walkers.is_empty():
				_shoot_beside(walkers.back())
		if frame % EVERY == FIRST and frame + Churn.AFTER < MEASURE_FRAMES:
			_happen(t, crowd, frame, ROUND[int(frame / float(EVERY)) % ROUND.size()])
	var stats := await Perf.frame_stats(t, MEASURE_FRAMES, each)
	_check_happened(t, crowd)
	_churn.judge(t, "come and go", stats)


## The join or leave `step` (`ROUND`) in the measured frame `frame`. A leave with no civilian in
## its state now is let pass (`_check_happened` holds how many there were of each).
func _happen(t: TestContext, crowd: MatchCivilians, frame: int, step: Array) -> void:
	var what: String = step[0]
	var how: String = step[1]
	if what == "join":
		var at := Vector2.INF
		if how == "at a point":
			if not t.require(_freed != Vector2.INF, "premise: a calm one left a point to join at"):
				return
			at = _freed
		var joiner := _churn.join(crowd, frame, how, at)
		t.require(joiner != null and crowd.civilians.has(joiner), "one joins %s" % how)
		return
	var found := _in_state(crowd, how)
	if found.is_empty():
		return
	var leaver: Node2D = found.front()
	if how == "calm":
		_freed = leaver.global_position
	_gone.append(leaver.get_instance_id())
	_churn.leave(crowd, frame, how, leaver)


## Every kind of join and leave happened, and the crowd shows it.
func _check_happened(t: TestContext, crowd: MatchCivilians) -> void:
	var joins := 0
	var leaves := 0
	for how: String in ["on a drawn spot", "at a point"]:
		var n := _churn.count("join", how)
		joins += n
		t.check(n >= LEAST, "premise: joins %s (%d)" % [how, n])
	for how: String in STATES:
		var n := _churn.count("leave", how)
		leaves += n
		t.check(n >= LEAST, "premise: leaves while %s (%d)" % [how, n])
	t.expect_eq(crowd.civilians.size(), CIVILIANS + joins - leaves, "premise: the crowd's count")
	t.check(
		_gone.all(func(id: int) -> bool: return not is_instance_id_valid(id)),
		"premise: those who left are freed",
	)


## The living civilians of `crowd` whose flight is in one of the states of the kind `how`.
static func _in_state(crowd: MatchCivilians, how: String) -> Array:
	var states: Array = STATES[how]
	return crowd.civilians.filter(
		func(c: Node2D) -> bool:
			return (not c.health.is_dead
					and states.has(c.get_node(^"CivilianController")._flight.state)),
	)


## A pistol's `shot` event (interface 10) beside `civilian`.
static func _shoot_beside(civilian: Node2D) -> void:
	EventBus.post(&"shot", {
		"position": civilian.global_position + Vector2(SHOT_OFF, 0.0),
		"gun": &"pistol",
		"attacker": null,
		"power": 1.0,
	})
