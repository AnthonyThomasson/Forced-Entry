extends GameTest
## #270: coarse bodies given sweeps back (`CharacterCadenceConfig.sweep_every` N, 0 by default)
## sweep their hands and legs every Nth physics frame, taking turns, and a hand held back by a
## wall stays back between sweeps: a coarse body's gun held out into a wall never lets a hand in.

## The group a coarse body is in (interface 7).
const COARSE := &"coarse_body"
## The inner face of the arena's west wall (half its thickness in).
const WALL_X := 6.0
const FRAMES := 40
## Every fourth one of them.
const QUARTER := 10


func describe() -> Dictionary:
	return {
		"name": "A coarse body sweeping every Nth frame keeps its hands out of a wall",
		"description": "With sweeps every fourth frame, two civilians take turns, and the hands "
			+ "of a coarse body aiming into a wall rest on it on every frame.",
		"tags": ["character", "civilian", "hands", "legs", "perf"],
		"timeout": 10.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 900, 700))
	s.switch(&"nav.rebake", false)
	s.set_static(CharacterCadenceConfig, &"sweep_every", 4)
	s.actor(&"civ_a", &"civilian", Vector2(600, 100))
	s.actor(&"civ_b", &"civilian", Vector2(600, 200))
	s.actor(&"at_wall", &"puppet", Vector2(WALL_X + 20, 500), { "start_slot": 3 })


func run(t: TestContext) -> void:
	var body: Node = t.actor(&"at_wall")
	body.add_to_group(COARSE)
	t.puppet(&"at_wall").aim_at(Vector2(-1000, 500))
	await t.seconds(1.0)
	if not t.require(body.facing.x < -0.9, "premise: it faces the wall (%s)" % body.facing):
		return
	var swept := { &"civ_a": [], &"civ_b": [] }
	var queries := {}
	for id: StringName in swept:
		queries[id] = t.actor(id).anatomy.sweep.near_queries
	var nearest := INF
	for frame in FRAMES:
		await t.frames(1)
		for id: StringName in swept:
			var now: int = t.actor(id).anatomy.sweep.near_queries
			if now > queries[id]:
				swept[id].append(frame)
			queries[id] = now
		for hand in 2:
			var x: float = body.anatomy.hands.world(hand).x - body.anatomy.hands.hand_radius
			nearest = minf(nearest, x)
	t.expect_eq(swept[&"civ_a"].size(), QUARTER, "a coarse body's sweeping frames")
	t.check(
		not swept[&"civ_a"].any(func(f: int) -> bool: return swept[&"civ_b"].has(f)),
		"two of them sweep on different frames (%s, %s)" % [swept[&"civ_a"], swept[&"civ_b"]],
	)
	t.check(nearest >= WALL_X - 0.5, "no hand goes into the wall (nearest edge x %.1f)" % nearest)
	t.check(nearest <= WALL_X + 0.5, "its hands rest on the wall (nearest %.1f)" % nearest)
