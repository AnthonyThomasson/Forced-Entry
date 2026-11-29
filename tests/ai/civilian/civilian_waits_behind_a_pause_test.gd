extends GameTest
## #270, docs/civilians.md: a civilian held up behind one that has stopped for a while does not take
## the way for blocked: it waits, longer than it waits for one that just stands, and does not turn
## back, until it has been held as long as anything may hold it.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
## The pause (s) the one ahead takes: longer than the follower's patience could be.
const PAUSE := 40.0
## How long (s) the follower is watched waiting.
const WATCH := 13.0


func describe() -> Dictionary:
	return {
		"name": "A civilian waits behind one that pauses",
		"description": "One civilian pauses at a node of a way with no room to pass; the one "
			+ "behind waits for it, and turns back only once held too long.",
		"tags": ["ai", "civilian", "district", "walkway", "steering"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.actor(&"ahead", &"civilian", Vector2(0, 200))
	s.actor(&"behind", &"civilian", Vector2(0, 260))


func run(t: TestContext) -> void:
	var at := Ground.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: an open road"):
		return
	var ground := Ground.of(
		at,
		[Vector2(-130, 0), Vector2(30, 0), Vector2(130, 0)],
		[0, 0, 0],
		[[0, 1], [1, 2]],
	)
	# Room for one body only, right of the line.
	ground["solids"] = [at * Rect2(-140, -60, 280, 62), at * Rect2(-140, 32, 280, 40)]
	var was := [CivilianTuning.pause_chance, CivilianTuning.pause_min, CivilianTuning.pause_max]
	CivilianTuning.pause_chance = 1.0
	CivilianTuning.pause_min = PAUSE
	CivilianTuning.pause_max = PAUSE
	await _queue(t, at, ground)
	CivilianTuning.pause_chance = was[0]
	CivilianTuning.pause_min = was[1]
	CivilianTuning.pause_max = was[2]


func _queue(t: TestContext, at: Transform2D, ground: Dictionary) -> void:
	var ahead := Ground.put(t, &"ahead", ground, at * Vector2(-10, 17), 3)
	t.controller(&"ahead", &"head_for").head_for(0, 1)
	var behind := Ground.put(t, &"behind", ground, at * Vector2(-100, 17), 4)
	t.controller(&"behind", &"head_for").head_for(0, 1)
	var far := { "x": -INF, "back": 0.0 }
	var waited := func() -> bool:
		var x := Ground.local(at, behind).x
		far["x"] = maxf(far["x"], x)
		far["back"] = maxf(far["back"], far["x"] - x)
		return false
	await t.until(waited, WATCH)
	var stopped := Ground.local(at, ahead).x
	t.check(
		absf(stopped - 30.0) < 8.0,
		"premise: the one ahead paused at the node (%.0f)" % stopped,
	)
	t.check(far["x"] < stopped - 28.0, "premise: the other stopped short (%.0f)" % far["x"])
	t.check(far["back"] < 8.0, "it did not turn back (%.0f px)" % far["back"])
	var turned := func() -> bool: return far["x"] - Ground.local(at, behind).x > 30.0
	t.check(await t.until(turned, CivilianTuning.hold_cap), "held too long, it turns back")
