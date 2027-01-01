extends GameTest
## Performance guard for a district match with its civilians (#270): the 5v5 match of
## `perf/match_5v5_stress` (`Perf.configure_match`) with the 100 civilians Main builds on the
## district's sidewalks. Its average and p95 budgets are its own, over the standard's (below). After
## the warm-up and first contact 300 frames are measured with both civilian loads in them: calm
## walkers, and flights (the hide search under its shared budget, the runs). The fight's own
## shooting is over the house and most civilians are out of its earshot, so every `SHOT_EVERY`
## frames of the window a `shot` event is posted beside a civilian still walking, which Audio,
## Lighting and the civilians take as a real round (no NPC listens to `shot`). Some civilians
## walking in every frame and some running in the window are checked. The fight fingerprint records
## the civilians after the combatants.
## Headless measures CPU only; rendering is not in these numbers.
## Where main-thread instructions are counted the frames are judged on them, and on the ms
## only in a quiet run (`perf-instructions.md`).
## The district's parking lots are straight (`worldgen.lot_angles` off, `docs/parking.md` P23).
## With angled lots and curbside parking together two of this match's defenders freeze on the way
## to their ambush post (ORDER ambush the doorway from the bedroom, #328), the rest end up waiting
## for a shot and none is fired, so no window opens. No guard measures 100 civilians in an angled
## district.
## The window plays the same every run. How early the shooting starts sets how many are still
## walking in it, and so much of what a frame costs: each civilian is a whole character, though NPC
## sight skips civilians and they pose every second frame and sweep no hand or leg
## (`character/body.md`).
## Budgets: average `AVG_MS` (18.0 ms; the standard's is 16.7), p95 `P95_MS` (23.5 ms; the
## standard's is 20.0), worst frame the standard's 33.4. 18.0 ms a frame is under 60 frames a second
## (about 55.6). The p95 was 21.5 from #297, for a window that covers a fight's opening frames
## (`docs/parking.md` P22). Both were raised on #344, by Anthony's decision (the average from 16.7,
## the p95 from 21.5): with checkpoints on, this seed plays another fight (first contact at 8.3 s
## against 7.2 before them), at about 163 M main-thread instructions a frame against 139 M. In 5
## `--quiet` plays a side after #345 the medians were 16.90 ms avg and 22.46 p95, against 15.28 and
## 20.65 without checkpoints. What is and is not known of why: `domain-testing`
## (`perf-district.md`). The figures of this paragraph were taken on the roads of before #343 (200 /
## 300 px). At 340 px, 6 `--quiet` plays with checkpoints: avg 14.65 to 15.16 ms, p95 20.01 to
## 21.17, worst frame 24.47 to 25.64; contact at 8.2 s, about 153 M instructions a frame; not
## measured without checkpoints.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const PER_SIDE := 5
const CIVILIANS := 100
const MEASURE_FRAMES := 300
## The average and p95 budgets (ms) of the window; see the header for the numbers.
const AVG_MS := 18.0
const P95_MS := 23.5
## A posted shot every this many frames of the window, from its first.
const SHOT_EVERY := 100
## It is posted this far (px) beside the walker it is meant for.
const SHOT_OFF := 200.0
## Calm walking is over the ground faster than this (px/s), upright and not running.
const WALKING := 10.0
## Of the civilians, this many are running at once at the least somewhere in the window.
const RUNNING_AT_ONCE := 15


func describe() -> Dictionary:
	return {
		"name": "A 5v5 match with 100 civilians stays within its frame budgets",
		"description": "Five defenders and five invaders fight over a house in a downtown "
			+ "district with 100 civilians on its streets, some walking and some fleeing; the "
			+ "average frame stays under 18.0 ms (under 60 frames a second), p95 under 23.5 and "
			+ "no frame over 33.4.",
		"tags": ["match", "ai", "civilian", "flight", "scripted", "crowd"],
		"timeout": 50.0,
		"allowed_logs": Perf.MATCH_LOGS,
	}


func configure(s: TestSetup) -> void:
	Perf.configure_match(s, PER_SIDE, CIVILIANS)
	s.switch(&"worldgen.lot_angles", false)


func run(t: TestContext) -> void:
	Perf.warm_sounds()
	var combatants: Array = t.world.match_handle.combatants
	var civilians: Array = t.world.match_handle.crowd.civilians
	if not t.require(
			combatants.size() == PER_SIDE * 2 and civilians.size() == CIVILIANS,
			"ten combatants and a hundred civilians spawned (%d, %d)"
				% [combatants.size(), civilians.size()],
	):
		return
	Perf.record_fight(t, self, combatants + civilians)
	if not await Perf.warm_until_contact(t, "civilian match", combatants):
		return
	var walking: Array[int] = []
	var running: Array[int] = []
	var posted := [0]
	var each := func(frame: int) -> void:
		var walkers := civilians.filter(_walks)
		walking.append(walkers.size())
		running.append(civilians.filter(_runs).size())
		if frame % SHOT_EVERY == 0 and not walkers.is_empty():
			_shoot_beside(walkers[0])
			posted[0] += 1
	var stats := await Perf.frame_stats(t, MEASURE_FRAMES, each)
	var fled := running.filter(func(n: int) -> bool: return n > 0).size()
	GameLog.say(
		"PERF civilian match window: walking %d to %d, running up to %d (%d frames with one), "
			% [walking.min(), walking.max(), running.max(), fled]
			+ "%d shots posted" % posted[0],
	)
	_within_budgets(t, stats)
	t.check(walking.min() > 0, "civilians walk in every measured frame")
	t.check(
		running.max() >= RUNNING_AT_ONCE,
		"civilians flee in the window (%d running at once at the most)" % running.max(),
	)
	t.check(
		not DecisionStub.requests.is_empty(),
		"the NPCs asked for decisions (%d asks)" % DecisionStub.requests.size(),
	)


## What `Perf.within_frames` does, with this guard's own average beside its p95 (that one holds the
## average at the standard's).
static func _within_budgets(t: TestContext, stats: Dictionary) -> void:
	const LABEL := "civilian match"
	Perf.log_late_bakes(LABEL)
	Perf.report_worst(LABEL, stats)
	Perf.within_frame(t, LABEL, "avg", stats, AVG_MS)
	Perf.within_frame(t, LABEL, "p95", stats, P95_MS)
	Perf.within_frame(t, LABEL, "max", stats, Perf.SMOOTH_MAX_MS)
	Perf.report_uncounted(t, LABEL, stats)


## Whether `civ` is walking calmly now.
static func _walks(civ: Node2D) -> bool:
	return (not civ.health.is_dead
			and not civ.movement.is_running()
			and civ.posture.stance() == &"stand"
			and civ.movement.velocity.length() > WALKING)


## Whether `civ` is running now, which a civilian does only in flight.
static func _runs(civ: Node2D) -> bool:
	return not civ.health.is_dead and civ.movement.is_running()


## A pistol's `shot` event (interface 10) beside `civ`.
static func _shoot_beside(civ: Node2D) -> void:
	EventBus.post(&"shot", {
		"position": civ.global_position + Vector2(SHOT_OFF, 0.0),
		"gun": &"pistol",
		"attacker": null,
		"power": 1.0,
	})
