extends GameTest
## Performance guard for a district match with its civilians (#270): the 5v5 match of
## `perf/match_5v5_stress` (`Perf.configure_match`) with the 20 civilians Main builds on the
## district's sidewalks, held to the same standard. After the warm-up and first contact 300 frames
## are measured with both civilian loads in them: calm walkers, and flights (the hide search under
## its shared budget, the runs). The fight's own shooting is over the house and most civilians are
## out of its earshot, so every `SHOT_EVERY` frames of the window a `shot` event is posted beside a
## civilian still walking, which Audio, Lighting and the civilians take as a real round (no NPC
## listens to `shot`). Some civilians walking in every frame and some running in the window are
## checked, and that the combatants are the ten the match was built with, no civilian among them.
## Headless measures CPU only; rendering is not in these numbers.
## The window plays the same every run (walking 2 to 11, running up to 10 and in 278 of the frames,
## 3 shots posted). Five runs through the `--quiet` gate (#270, load 4.6 to 5.3 at the gate): avg
## 11.2 to 11.7, p95 14.4 to 15.9, max 19.9 to 24.5 ms; `perf/match_5v5_stress`, the same match
## with no civilians, beside them: avg 7.1 to 7.5, p95 10.2 to 11.2, max 13.9 to 17.0 ms. Most of
## the difference is twenty more character bodies, not the civilians' controllers (about 0.3 ms a
## frame).

const Perf := preload("res://tests/_perf/perf_probe.gd")
const PER_SIDE := 5
const CIVILIANS := 20
const MEASURE_FRAMES := 300
## A posted shot every this many frames of the window, from its first.
const SHOT_EVERY := 100
## It is posted this far (px) beside the walker it is meant for.
const SHOT_OFF := 200.0
## Calm walking is over the ground faster than this (px/s), upright and not running.
const WALKING := 10.0
## Of the 20, this many are running at once at the least somewhere in the window.
const RUNNING_AT_ONCE := 3


func describe() -> Dictionary:
	return {
		"name": "A 5v5 match with 20 civilians runs without frame loss",
		"description": "Five defenders and five invaders fight over a house in a downtown "
			+ "district with 20 civilians on its streets, some walking and some fleeing; the "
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
			"ten combatants and twenty civilians spawned (%d, %d)"
				% [combatants.size(), civilians.size()],
	):
		return
	Perf.record_fight(t, self, combatants)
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
		(t.world.match_handle["combatants"] as Array).size() == PER_SIDE * 2
				and not combatants.any(func(c: Node) -> bool: return civilians.has(c)),
		"the combatants are the ten the match was built with, no civilian among them",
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
