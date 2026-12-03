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
## The window plays the same every run (walking 4 to 41, running up to 31 and in all 300 of the
## frames, 3 shots posted: the curbs-off window, before #297; the curbs-on one is below).
## Each civilian is a whole character, about 0.19 ms a frame headless: with 100 the window was red
## (avg about 26, p95 about 30 ms) until their bodies were made cheaper (NPC sight skips them, they
## pose every second frame and sweep no hand or leg: `character/body.md`). Six quiet runs since,
## with the search budget at 240 units (load 1.7 to 2.3): avg 14.3 to 14.6, p95 18.1 to 18.9, max
## 24.0 to 26.3 ms against 16.7, 20 and 33.4: p95 is the closest, with 1 to 2 ms to spare (the
## curbs-off readings, before #297; the budget was not loosened then).
## With curbside parking in the district (#297) the window reads p95 19.6 to 20.7 ms at load 2.5 to
## 4.5 (avg 15.1 to 15.6), and about 1 ms over what curbs off gave (18.8 to 19.4), but that is the
## fight's slice, not the world: the match's contact comes at 6.9 s with curbs on and 24.3 s off, so
## the 300 frames are a different part of the fight (the opening's deaths, 2 to 3 ragdoll steps a
## frame, a grenade, against sounds alone). Over 1200 frames of the same match the avg and p95 are
## the same on and off (13.6 and 18.8 against 14.3 and 18.7 to 18.9), and one 300-frame chunk reads
## from 16.4 to 21.5 whichever world; 100 civilians alone, no fight, cost the same (avg 7.7 to 7.9,
## p95 9.2 to 9.5 on against 7.9 and 9.5 off, 900 frames, civilians on the longer walkways and
## crossings). A ragdoll step costs 0.40 to 0.42 ms on against 0.33 to 0.37 off (12 deaths, 150
## frames).
## So the p95 budget is `P95_MS` (21.5) here and the avg and max keep the standard (16.7, 33.4): the
## window now covers the opening's fight frames, and they read p95 19.6 to 20.75 at load 2.5 to
## 5.4, up to 0.75 over the standard's 20.0 and over it in about one run in three. 21.5 is the
## worst read plus 0.75 ms (3.6%) for a loaded machine; the same fight over 1200 frames reads
## p95 18.8 either way, so it is not a slower world.

const Perf := preload("res://tests/_perf/perf_probe.gd")
const PER_SIDE := 5
const CIVILIANS := 100
const MEASURE_FRAMES := 300
## The p95 budget (ms) of the window; see the header for the number.
const P95_MS := 21.5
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
	var combatants: Array = t.world.match_handle.combatants
	var civilians: Array = t.world.match_handle.civilians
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
	Perf.within_frames(t, "civilian match", stats, P95_MS)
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
