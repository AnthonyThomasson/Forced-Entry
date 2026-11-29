extends GameTest
## #270: a coarse body (every civilian) works its limbs out less often than other characters: it
## poses every second physics frame, two of them taking turns, and never sweeps its hands and legs
## against what is near; a plain body does both every frame. Its motion's clock still runs at the
## world's pace, and a coarse walker steps as often as a plain one.

## The group a coarse body is in (interface 7).
const COARSE := &"coarse_body"
const FRAMES := 40
## Every second one of them.
const HALF := 20
## The bodies whose cadence is watched.
const WATCHED: Array[StringName] = [&"civ_a", &"civ_b", &"plain"]


func describe() -> Dictionary:
	return {
		"name": "A coarse body works its limbs out less often",
		"description": "A civilian poses every second frame, two taking turns, and sweeps no hand "
			+ "or leg; a plain body does both every frame. A coarse walker steps as a plain one.",
		"tags": ["character", "civilian", "pose", "hands", "legs", "perf"],
		"timeout": 20.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1400, 700))
	s.switch(&"nav.rebake", false)
	s.switch(&"physics.blood", false)
	s.actor(&"civ_a", &"civilian", Vector2(1100, 100))
	s.actor(&"civ_b", &"civilian", Vector2(1100, 200))
	s.actor(&"plain", &"puppet", Vector2(1100, 300))
	s.actor(&"walker", &"puppet", Vector2(200, 400))
	s.actor(&"coarse_walker", &"puppet", Vector2(200, 500))


func run(t: TestContext) -> void:
	t.check(t.actor(&"civ_a").is_in_group(COARSE), "a civilian is a coarse body")
	t.check(not t.actor(&"plain").is_in_group(COARSE), "another character is not")
	t.actor(&"coarse_walker").add_to_group(COARSE)
	await t.seconds(1.0)
	await _check_cadence(t)
	await _check_walk(t)


## Over `FRAMES`, who swept and who posed on which frames.
func _check_cadence(t: TestContext) -> void:
	var queries := {}
	var clock := {}
	var began := {}
	var swept := {}
	var posed := {}
	var casts: int = t.actor(&"civ_a").anatomy.sweep.casts
	for id in WATCHED:
		queries[id] = t.actor(id).anatomy.sweep.near_queries
		clock[id] = t.actor(id).anatomy.pose.gait.time
		began[id] = clock[id]
		swept[id] = 0
		posed[id] = []
	for frame in FRAMES:
		await t.frames(1)
		for id in WATCHED:
			var now: int = t.actor(id).anatomy.sweep.near_queries
			swept[id] += now - queries[id]
			queries[id] = now
			var time: float = t.actor(id).anatomy.pose.gait.time
			if time > clock[id]:
				posed[id].append(frame)
			clock[id] = time
	t.expect_eq(swept[&"plain"], FRAMES, "a plain body's sweeping frames")
	t.expect_eq(posed[&"plain"].size(), FRAMES, "a plain body's posing frames")
	t.expect_eq(swept[&"civ_a"], 0, "a coarse body's sweeping frames")
	t.expect_eq(t.actor(&"civ_a").anatomy.sweep.casts - casts, 0, "a coarse body's hand casts")
	t.expect_eq(posed[&"civ_a"].size(), HALF, "a coarse body's posing frames")
	t.check(
		not posed[&"civ_a"].any(func(f: int) -> bool: return posed[&"civ_b"].has(f)),
		"two coarse bodies pose on different frames (%s, %s)"
			% [posed[&"civ_a"], posed[&"civ_b"]],
	)
	var plain_run: float = clock[&"plain"] - began[&"plain"]
	var coarse_run: float = clock[&"civ_a"] - began[&"civ_a"]
	t.check(
		absf(coarse_run - plain_run) < 0.02,
		"its motion's clock runs at the world's pace (%.3f s, plain %.3f s)"
			% [coarse_run, plain_run],
	)


## A coarse walker and a plain one, side by side over the same ground.
func _check_walk(t: TestContext) -> void:
	var from := t.events.size()
	var start := {}
	for id in [&"walker", &"coarse_walker"]:
		start[id] = t.actor(id).global_position
		t.puppet(id).walk(Vector2.RIGHT)
	await t.seconds(4.0)
	var steps := {}
	for id in [&"walker", &"coarse_walker"]:
		steps[id] = t.events.slice(from).filter(
			func(e: Dictionary) -> bool:
				return e["topic"] == &"footfall" and e["data"].get("character") == t.actor(id)
		).size()
		t.require(t.actor(id).global_position.x > start[id].x + 200.0, "premise: %s walked" % id)
	if not t.require(steps[&"walker"] >= 8, "premise: it stepped (%d)" % steps[&"walker"]):
		return
	t.check(
		absi(steps[&"coarse_walker"] - steps[&"walker"]) <= 1,
		"the coarse walker steps as often (%d, plain %d)"
			% [steps[&"coarse_walker"], steps[&"walker"]],
	)
