extends GameTest
## Performance guard for a district match with its civilians (#270): the 5v5 match of
## `perf/match_5v5_stress` (`Perf.configure_match`) with the 100 civilians Main builds on the
## district's sidewalks, held to the same standard. After the warm-up and first contact 300 frames
## are measured with both civilian loads in them: calm walkers, and flights (the hide search under
## its shared budget, the runs). The fight's own shooting is over the house and most civilians are
## out of its earshot, so every `SHOT_EVERY` frames of the window a `shot` event is posted beside a
## civilian still walking, which Audio, Lighting and the civilians take as a real round (no NPC
## listens to `shot`). Some civilians walking in every frame and some running in the window are
## checked. The fight fingerprint records the civilians after the combatants.
## Headless measures CPU only; rendering is not in these numbers.
## The window plays the same every run (walking 8 to 35, running up to 25 and in all 300 of the
## frames, 3 shots posted).
## RED since the default went from 20 to 100 (#270): each civilian is a whole character, about
## 0.19 ms a frame headless. Three `--quiet` runs (load 3.6 to 4.4): avg 24.8 to 26.3, p95 28.8 to
## 30.9, max 33.4 to 36.5 ms against 16.7, 20 and 33.4; `perf/match_5v5_stress`, the same match with
## no civilians, beside them: avg 7.0 to 7.5, p95 10.5 to 11.0, max 14.2 to 16.4 ms. Most of it is
## the character body: the pose, and the hands' and legs' sweeps, which run for nearly every
## civilian because the near-solid gate (88 px) takes in the others. The budget is not loosened.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const PER_SIDE := 5
const CIVILIANS := 100
const MEASURE_FRAMES := 300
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
		"name": "A 5v5 match with 100 civilians runs without frame loss",
		"description": "Five defenders and five invaders fight over a house in a downtown "
			+ "district with 100 civilians on its streets, some walking and some fleeing; the "
			+ "average frame stays under 16.7 ms and no frame takes over two.",
		"tags": ["match", "ai", "civilian", "flight", "scripted", "crowd"],
		"timeout": 50.0,
		"allowed_logs": Perf.MATCH_LOGS,
	}


func configure(s: TestSetup) -> void:
	Perf.configure_match(s, PER_SIDE, CIVILIANS)


func run(t: TestContext) -> void:
	Perf.warm_sounds()
	var combatants: Array = t.world.match_handle.get("combatants", [])
	var civilians: Array = t.world.match_handle.get("civilians", [])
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
	Perf.within_frames(t, "civilian match", stats)
	t.check(walking.min() > 0, "civilians walk in every measured frame")
	t.check(
		running.max() >= RUNNING_AT_ONCE,
		"civilians flee in the window (%d running at once at the most)" % running.max(),
	)
	t.check(
		not DecisionStub.requests.is_empty(),
		"the NPCs asked for decisions (%d asks)" % DecisionStub.requests.size(),
	)


## Whether `civ` is walking calmly now.
static func _walks(civ: Node2D) -> bool:
	return (not civ.is_dead
			and not civ.movement.is_running()
			and civ.movement.posture() == &"stand"
			and civ.movement.velocity.length() > WALKING)


## Whether `civ` is running now, which a civilian does only in flight.
static func _runs(civ: Node2D) -> bool:
	return not civ.is_dead and civ.movement.is_running()


## A pistol's `shot` event (interface 10) beside `civ`.
static func _shoot_beside(civ: Node2D) -> void:
	EventBus.post(&"shot", {
		"position": civ.global_position + Vector2(SHOT_OFF, 0.0),
		"gun": &"pistol",
		"attacker": null,
		"power": 1.0,
	})
